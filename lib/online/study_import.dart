/// Repertoires from the web: a public Lichess study, or whatever chess the
/// description of a YouTube video links to. No login, no key, no server.
library;

import 'dart:convert';

import '../training/repertoire.dart';
import 'online_games.dart';

/// PGN ready to be kept as a repertoire.
class ImportedPgn {
  const ImportedPgn(this.pgn, {required this.name, required this.source});
  final String pgn, name;

  /// The link it came from: importing that again updates it. Empty for text.
  final String source;
}

/// What an import brought: repertoires, or a message and where to look for
/// one by hand.
class ImportOutcome {
  const ImportOutcome.found(this.found) : message = null, search = null;
  const ImportOutcome.nothing(String this.message, {this.search})
    : found = const [];

  final List<ImportedPgn> found;
  final String? message;

  /// A Lichess page with studies on the subject.
  final Uri? search;
}

/// The studies [text] links to, in order, each once.
List<String> lichessStudyIds(String text) => {
  for (final m in RegExp(
    r'lichess\.org/(?:api/)?study/(?:embed/)?([A-Za-z0-9]{8})(?![A-Za-z0-9])',
  ).allMatches(text))
    m[1]!,
}.toList();

/// The video [text] is a link to; null when it is not a YouTube link.
String? youtubeVideoId(String text) => RegExp(
  r'(?:youtu\.be/|youtube(?:-nocookie)?\.com/'
  r'(?:watch\?(?:[^\s#]*&)?v=|shorts/|live/|embed/))'
  r'([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])',
).firstMatch(text)?[1];

/// Lichess studies about [title]. Hashtags say nothing about the chess.
Uri studySearch(String? title) {
  final q = (title ?? '')
      .replaceAll(RegExp(r'#\S+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return q.isEmpty
      ? Uri.https('lichess.org', '/study')
      : Uri.https('lichess.org', '/study/search', {'q': q});
}

/// Downloads every chapter of study [id] with variations and comments. Throws
/// an [OnlineException] that says what to do.
Future<ImportedPgn> fetchLichessStudy(
  String id, {
  HttpGet get = defaultHttpGet,
}) async {
  final HttpReply r;
  try {
    r = await get(
      Uri.https('lichess.org', '/api/study/$id.pgn', {
        'clocks': 'false',
        'comments': 'true',
        'variations': 'true',
        'orientation': 'true',
      }),
      'application/x-chess-pgn',
    );
  } on Object {
    throw const OnlineException(
      'Could not reach Lichess. Check your connection and try again.',
    );
  }
  switch (r.status) {
    case 200:
      break;
    case 401 || 403 || 404:
      throw const OnlineException(
        'Lichess does not share this study: it is private, deleted, or its '
        'author turned exporting off.',
      );
    case 429:
      throw const OnlineException(
        'Lichess asks to slow down. Try again in a minute.',
      );
    default:
      throw OnlineException('Lichess answered with an error (${r.status}).');
  }
  try {
    final study = parseRepertoire(r.body).chapters.first.study;
    return ImportedPgn(
      r.body,
      name: study ?? 'Lichess study $id',
      source: 'https://lichess.org/study/$id',
    );
  } on FormatException {
    throw const OnlineException('This study has no moves to practise.');
  }
}

/// The title and description on a YouTube page; both null for a page that is
/// not the video (a consent wall, a robot check, a changed layout).
({String? title, String? description}) readYoutubePage(String html) {
  String? field(String name, [int from = 0]) {
    final m = RegExp('"$name":"((?:[^"\\\\]|\\\\.)*)"')
        .allMatches(html, from)
        .firstOrNull;
    if (m == null) return null;
    try {
      return jsonDecode('"${m[1]}"') as String;
    } on FormatException {
      return null;
    }
  }

  // The first "title" on the page can be a menu's: read the video's own.
  final at = html.indexOf('"videoDetails":{"videoId"');
  return (
    title: at < 0 ? null : field('title', at),
    description: field('shortDescription'),
  );
}

/// PGN written out in [text]: whole games with headers, or a line of moves.
/// Null unless at least six half-moves can be played.
String? embeddedPgn(String text) {
  final clean = text.replaceAll('\r\n', '\n');
  final candidates = <String>[];
  final header = RegExp(r'^\[\w+ "', multiLine: true).firstMatch(clean);
  if (header != null) candidates.add(clean.substring(header.start));
  for (final m in RegExp(
    r'(?<![\d.:])1\.\s?(?:[a-h][34]|N[a-h]3)\b[\s\S]*?(?=\n\s*\n|$(?![\s\S]))',
  ).allMatches(clean)) {
    candidates.add(m[0]!);
  }
  for (final c in candidates) {
    try {
      final chapters = parseRepertoire(c).chapters;
      if (chapters.any((x) => x.nodes(x.root.position.turn).length > 6)) {
        return c;
      }
    } on FormatException {
      // Not chess after all.
    }
  }
  return null;
}

/// Looks for a study or PGN in the description of video [id]. It never
/// throws: whatever goes wrong ends in a message and a Lichess search.
Future<ImportOutcome> importFromYoutube(
  String id, {
  HttpGet get = defaultHttpGet,
}) async {
  String? title, description;
  try {
    final r = await get(
      Uri.https('www.youtube.com', '/watch', {'v': id, 'hl': 'en'}),
      'text/html',
    );
    if (r.status == 200) {
      (:title, :description) = readYoutubePage(r.body);
    }
  } on Object {
    // Blocked, offline or unreadable: the title may still be had below.
  }
  if (title == null) {
    try {
      final r = await get(
        Uri.https('www.youtube.com', '/oembed', {
          'format': 'json',
          'url': 'https://www.youtube.com/watch?v=$id',
        }),
        'application/json',
      );
      if (r.status == 200) {
        title = (jsonDecode(r.body) as Map)['title'] as String?;
      }
    } on Object {
      // The search then starts without a title.
    }
  }

  final search = studySearch(title);
  if (description == null) {
    return ImportOutcome.nothing(
      'kiv could not read this video\'s description. Look for a matching '
      'study on Lichess and paste its link here.',
      search: search,
    );
  }
  final found = <ImportedPgn>[];
  String? problem;
  for (final study in lichessStudyIds(description).take(5)) {
    try {
      found.add(await fetchLichessStudy(study, get: get));
    } on OnlineException catch (e) {
      problem = e.message;
    }
  }
  if (found.isEmpty) {
    final pgn = embeddedPgn(description);
    if (pgn != null) {
      found.add(
        ImportedPgn(
          pgn,
          name: title ?? 'YouTube video',
          source: 'https://www.youtube.com/watch?v=$id',
        ),
      );
    }
  }
  if (found.isNotEmpty) return ImportOutcome.found(found);
  return ImportOutcome.nothing(
    problem != null
        ? 'The description links to a study, but it could not be imported. '
              '$problem'
        : 'The description has no Lichess study or PGN. Look for a matching '
              'study on Lichess and paste its link here.',
    search: search,
  );
}

/// Imports whatever [input] is: a study link, a YouTube link or PGN text.
/// Problems come back as a message, never as an error.
Future<ImportOutcome> importRepertoire(
  String input, {
  HttpGet get = defaultHttpGet,
}) async {
  final text = input.trim();
  if (text.isEmpty) {
    return const ImportOutcome.nothing('Paste a link or a PGN first.');
  }
  // A PGN can mention links in its headers, so only a bare link is one.
  final link = !text.contains(RegExp(r'\s'));
  if (link) {
    final study = lichessStudyIds(text).firstOrNull;
    if (study != null) {
      try {
        return ImportOutcome.found([await fetchLichessStudy(study, get: get)]);
      } on OnlineException catch (e) {
        return ImportOutcome.nothing(e.message);
      }
    }
    final video = youtubeVideoId(text);
    if (video != null) return importFromYoutube(video, get: get);
    if (text.contains('://') || RegExp(r'^[\w-]+\.\w+/').hasMatch(text)) {
      return const ImportOutcome.nothing(
        'This link is neither a Lichess study nor a YouTube video.',
      );
    }
  }
  return importPgn(text);
}

/// Keeps [pgn] as it is; [name] is the file's name when it has one.
ImportOutcome importPgn(String pgn, {String? name}) {
  try {
    final chapters = parseRepertoire(pgn).chapters;
    final title = name ?? chapters.first.study ?? chapters.first.name;
    return ImportOutcome.found([ImportedPgn(pgn, name: title, source: '')]);
  } on FormatException catch (e) {
    return ImportOutcome.nothing(e.message);
  }
}
