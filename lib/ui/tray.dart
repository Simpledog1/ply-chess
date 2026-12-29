import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';

import '../analysis/insights.dart';
import '../analysis/insights_controller.dart' show sharedInsightsCache;
import '../analysis/openings.dart' show OpeningBook;
import '../analysis/review.dart' show summarize;
import '../online/game_watcher.dart';
import '../storage/game_store.dart';
import '../storage/settings.dart';

/// How many recurring habits (see Insights) show up in [g], judged over all
/// the reviewed games of its profile. The UI gets a turn after each game.
Future<int> recurringHabitsIn(
  SavedGame g, {
  required GameStore store,
  required Settings settings,
  OpeningBook? book,
}) async {
  final t = settings.thresholds, options = settings.classOptions;
  final games = [
    for (final x in store.games)
      if (x.profile == g.profile &&
          x.myColor != null &&
          (x.review?.complete ?? false) &&
          x.review!.matches(x.game))
        x,
  ];
  for (final x in games) {
    sharedInsightsCache.get(x, t, options, book);
    await Future<void>.delayed(Duration.zero);
  }
  final all = Insights.compute(
    games,
    t,
    options: options,
    book: book,
    analyse: (x) => sharedInsightsCache.get(x, t, options, book),
  );
  return all.habits
      .where(
        (h) =>
            h.evidence(all.reviewedGames) == Evidence.recurring &&
            h.events.any((e) => e.$1 == g.id),
      )
      .length;
}

/// The notification for newly analysed [games] (newest first): a title and a
/// line of text. [habits] is [recurringHabitsIn] the newest.
(String, String) reviewNote(
  List<SavedGame> games, {
  required int habits,
  required double? accuracy,
}) {
  final g = games.first;
  final opponent = g.headers[g.myColor == Side.white ? 'Black' : 'White'];
  final next = switch (habits) {
    0 => 'Ready to review.',
    1 => '1 recurring habit spotted.',
    _ => '$habits recurring habits spotted.',
  };
  final acc = accuracy == null ? '' : '${accuracy.round()}% accuracy. ';
  return games.length == 1
      ? ('Game vs. ${opponent ?? 'unknown'} analysed', '$acc$next')
      : (
          '${games.length} new games analysed',
          'Latest vs. ${opponent ?? 'unknown'}: $acc$next',
        );
}

/// Keeps kiv in the Windows tray while it watches for finished games: closing
/// the window hides it, and a silent notification tells when a new game has
/// been analysed.
class TrayWatch with TrayListener {
  TrayWatch({
    required this.store,
    required this.settings,
    required this.watcher,
    required this.book,
    required this.open,
  });

  static const _window = MethodChannel('ply/window');

  final GameStore store;
  final Settings settings;
  final GameWatcher watcher;
  final OpeningBook? Function() book;
  final void Function(SavedGame game) open;

  bool _on = false;

  /// The game the latest notification is about.
  String? _noteGame;

  void start() {
    _window.setMethodCallHandler(_fromWindow);
    trayManager.addListener(this);
    // Which accounts are watched depends on both.
    Listenable.merge([settings, store]).addListener(_sync);
    _sync();
  }

  Future<void> _sync() async {
    final on = settings.trayWatch && watcher.accounts.isNotEmpty;
    if (on == _on) return;
    _on = on;
    if (!on) {
      await _window.invokeMethod<void>('closeToTray', false);
      await trayManager.destroy();
      return;
    }
    await trayManager.setIcon('assets/tray.ico');
    await trayManager.setToolTip('kiv: watching for finished games');
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(label: 'Open kiv', onClick: (_) => _show()),
          MenuItem(
            label: 'Check for new games',
            onClick: (_) => unawaited(watcher.check()),
          ),
          MenuItem.separator(),
          MenuItem(
            label: 'Quit',
            onClick: (_) => _window.invokeMethod<void>('quit'),
          ),
        ],
      ),
    );
    // Last: with no icon, a hidden window could not be brought back.
    if (_on) await _window.invokeMethod<void>('closeToTray', true);
  }

  Future<void> _show() => _window.invokeMethod<void>('show');

  Future<void> _notify(String title, String body) =>
      _window.invokeMethod<void>('notify', [title, body]);

  Future<void> _fromWindow(MethodCall call) async {
    switch (call.method) {
      case 'hidden' when !settings.trayNoteShown:
        _noteGame = null;
        await _notify(
          'kiv is still running',
          'It watches for your finished games from here. Right-click the icon '
              'to quit, or turn this off in Settings.',
        );
        await settings.update((s) => s.trayNoteShown = true);
      case 'notificationClicked':
        final id = _noteGame;
        final game = id == null ? null : store.byId(id);
        if (game != null) open(game);
    }
  }

  /// Tells the player about newly analysed [games], unless kiv is in front.
  Future<void> reviewed(List<SavedGame> games) async {
    final g = games.first;
    if (!_on || !watcher.background) return;
    final habits = await recurringHabitsIn(
      g,
      store: store,
      settings: settings,
      book: book(),
    );
    final reviews = sharedInsightsCache
        .get(g, settings.thresholds, settings.classOptions, book())
        .reviews;
    final (title, body) = reviewNote(
      games,
      habits: habits,
      accuracy: g.myColor == null
          ? null
          : summarize(reviews, g.myColor!).accuracy,
    );
    _noteGame = g.id;
    await _notify(title, body);
  }

  @override
  void onTrayIconMouseDown() => _show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu(
    // Without it Windows leaves the menu open when clicking elsewhere.
    // ignore: deprecated_member_use
    bringAppToFront: true,
  );
}
