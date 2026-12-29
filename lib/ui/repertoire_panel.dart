import 'dart:async';
import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../online/online_games.dart' show HttpGet, defaultHttpGet;
import '../online/study_import.dart';
import '../theme/ply_data_viz.dart';
import '../theme/ply_theme.dart';
import '../training/repertoire_store.dart';
import 'import_export.dart' show copyText, snack;
import 'insights_parts.dart';
import 'repertoire_drill_screen.dart';
import 'services.dart';

/// Opens a web page in the player's browser; when that fails the address is
/// copied instead.
Future<void> openLink(BuildContext context, Uri link) async {
  var opened = false;
  try {
    opened = await launchUrl(link, mode: LaunchMode.externalApplication);
  } on Object {
    // Handled below.
  }
  if (!opened && context.mounted) await copyText(context, '$link', 'Link');
}

/// The imported repertoires: adding one, what is due, and drilling them.
class RepertoirePanel extends StatefulWidget {
  const RepertoirePanel({super.key, this.get = defaultHttpGet, this.open});

  final HttpGet get;

  /// Replaces the browser in tests.
  final void Function(Uri link)? open;

  @override
  State<RepertoirePanel> createState() => _RepertoirePanelState();
}

class _RepertoirePanelState extends State<RepertoirePanel> {
  final _input = TextEditingController();
  bool _busy = false;
  ImportOutcome? _problem;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _import(Future<ImportOutcome> Function() read) async {
    if (_busy) return;
    final store = Services.of(context).repertoires;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final r = await read();
    for (final p in r.found) {
      await store.add(p);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = r.found.isEmpty ? r : null;
      if (r.found.isNotEmpty) _input.clear();
    });
    if (r.found.isNotEmpty) {
      snack(
        context,
        r.found.length == 1
            ? 'Imported ${r.found.single.name}'
            : 'Imported ${r.found.length} studies',
      );
    }
  }

  Future<void> _openFile() async {
    try {
      final files = await FilePicker.pickFiles(dialogTitle: 'Open a PGN');
      if (files.isEmpty || !mounted) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) snack(context, 'File is too large (over 5 MB)');
        return;
      }
      await _import(
        () async => importPgn(
          utf8.decode(bytes, allowMalformed: true),
          name: file.name.replaceFirst(
            RegExp(r'\.pgn$', caseSensitive: false),
            '',
          ),
        ),
      );
    } on Object catch (e) {
      if (mounted) snack(context, 'Could not read file: $e');
    }
  }

  void _openSearch(Uri link) =>
      widget.open != null ? widget.open!(link) : openLink(context, link);

  Future<void> _remove(SavedRepertoire r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${r.name}?'),
        content: const Text(
          'The moves are taken off this list. What you learned is kept, in '
          'case you import it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok ?? false) {
      if (mounted) await Services.of(context).repertoires.remove(r);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = Services.of(context).repertoires;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _importCard(context),
                  if (store.loadError != null) ...[
                    const SizedBox(height: 12),
                    Text(store.loadError!),
                  ],
                  for (final r in store.items) ...[
                    const SizedBox(height: 12),
                    _card(context, store, r),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _importCard(BuildContext context) {
    final p = PlyPalette.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: p.muted);
    void go() => unawaited(
      _import(() => importRepertoire(_input.text, get: widget.get)),
    );
    final problem = _problem;
    return InsightsSection(
      title: 'Add a repertoire',
      children: [
        TextField(
          controller: _input,
          enabled: !_busy,
          minLines: 1,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Lichess study link, YouTube link or PGN',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : go,
              icon: const Icon(Icons.download, size: 18),
              label: Text(_busy ? 'Importing…' : 'Import'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _openFile,
              icon: const Icon(Icons.folder_open, size: 18),
              label: const Text('Open a PGN file'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (problem == null)
          Text(
            'For a video, Ply looks for a study or PGN in its description.',
            style: muted,
          )
        else
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: p.cardBox(accent: p.yellow),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(problem.message!),
                if (problem.search case final link?) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => _openSearch(link),
                    icon: const Icon(Icons.search, size: 18),
                    label: const Text('Search Lichess studies'),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _card(BuildContext context, RepertoireStore store, SavedRepertoire r) {
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final all = [for (final c in r.chapters) (c, r.sideOf(c))];
    final s = store.statusOf(all);
    String counts(RepertoireStatus s) => [
      if (s.due > 0) '${s.due} due',
      if (s.fresh > 0) '${s.fresh} new',
      if (s.open == 0 && s.total > 0) 'nothing due',
      '${s.mastered} of ${s.total} mastered',
    ].join(' · ');
    return InsightsSection(
      title: r.name,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(
            onPressed: s.open == 0
                ? null
                : () => openRepertoireDrill(context, r.name, all),
            child: Text(s.due > 0 ? 'Drill ${s.due} due' : 'Learn new moves'),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'More',
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () =>
                    openRepertoireDrill(context, r.name, all, everything: true),
                child: const Text('Practise every line'),
              ),
              if (r.source.isNotEmpty)
                PopupMenuItem(
                  value: () => _openSearch(Uri.parse(r.source)),
                  child: const Text('Open the source'),
                ),
              PopupMenuItem(
                value: () => _remove(r),
                child: const Text('Remove'),
              ),
            ],
          ),
        ],
      ),
      children: [
        Text(counts(s), style: muted),
        const SizedBox(height: 8),
        PlyShareBar([
          (label: 'Mastered', value: s.mastered, color: p.green),
          (label: 'Learning', value: s.learning, color: p.yellow),
          (label: 'New', value: s.fresh, color: p.line),
        ], of: 'the positions'),
        const SizedBox(height: 4),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(
            r.chapters.length == 1
                ? '1 chapter'
                : '${r.chapters.length} chapters',
            style: theme.textTheme.bodyMedium,
          ),
          children: [
            for (final (c, side) in all)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(c.name),
                subtitle: Text(counts(store.statusOf([(c, side)]))),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'The side you train; click to change it',
                      child: TextButton(
                        onPressed: () =>
                            unawaited(store.setSide(r, c, side.opposite)),
                        child: Text(side == Side.white ? 'White' : 'Black'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Practise this chapter',
                      onPressed: () => openRepertoireDrill(context, c.name, [
                        (c, side),
                      ], everything: true),
                      icon: const Icon(Icons.play_arrow),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
