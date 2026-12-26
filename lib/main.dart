import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'analysis/bulk_review.dart';
import 'analysis/openings.dart';
import 'audio/sound_service.dart';
import 'engine/engine_service.dart';
import 'online/game_watcher.dart';
import 'online/games_browser.dart';
import 'online/profiles.dart';
import 'storage/game_store.dart';
import 'storage/settings.dart';
import 'ui/board_drills_screen.dart';
import 'ui/analysis_controller.dart';
import 'ui/analyze_screen.dart';
import 'ui/board/chess_board.dart';
import 'ui/library/library_screen.dart';
import 'ui/nav_rail.dart';
import 'ui/games_screen.dart';
import 'ui/insights_screen.dart';
import 'ui/services.dart';
import 'ui/settings_screen.dart';
import 'ui/tray.dart';
import 'theme/ply_theme.dart';
import 'ui/training/training_screen.dart';
import 'training/blunder_store.dart';
import 'training/endgame_progress.dart';
import 'training/focus_store.dart';
import 'training/puzzle_catalogue.dart';
import 'training/training_controller.dart';
import 'training/training_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Windows: %APPDATA%\Simpledog1\Ply (never the install folder).
  // Android keeps the documents folder used by earlier versions.
  final dir = Platform.isAndroid
      ? await getApplicationDocumentsDirectory()
      : await getApplicationSupportDirectory();
  final settings = Settings(dir);
  await settings.load();
  final store = GameStore(dir);
  await store.load();
  // Puzzle training: progress loads now; the puzzle library (starter pack
  // plus downloads) parses in the background.
  final trainingStore = TrainingStore(dir);
  await trainingStore.load();
  final endgames = EndgameProgress(dir);
  await endgames.load();
  final focus = FocusStore(dir);
  final catalogue = PuzzleCatalogue(dir);
  unawaited(catalogue.load());
  final engine = EngineService(
    threads: settings.threads,
    hashMb: settings.hashMb,
  );
  final sound = SoundService(settings, SoloudBackend());
  unawaited(sound.preload());
  final profiles = ProfileStore(dir);
  await profiles.load();
  final blunders = BlunderStore(dir);
  final analysis = AnalysisController(
    blunders: blunders,
    engine: engine,
    store: store,
    settings: settings,
    sound: sound,
  );
  final bulk = BulkReviewer(
    store: store,
    engine: () => engine.engine,
    depth: () => settings.reviewDepth,
    busy: () => analysis.reviewing,
    onReviewed: blunderCollector(
      blunders: blunders,
      settings: settings,
      analysis: analysis,
    ),
  );
  // New games are reviewed on an engine of their own, with one thread, so an
  // analysis on screen goes on and other programs stay fast.
  final quietEngine = EngineService(threads: 1, hashMb: 32);
  final quietReviewer = BulkReviewer(
    store: store,
    engine: () => quietEngine.engine,
    depth: () => settings.reviewDepth,
    onReviewed: blunderCollector(
      blunders: blunders,
      settings: settings,
      analysis: analysis,
    ),
  );
  TrayWatch? tray;
  final watcher = GameWatcher(
    store: store,
    settings: settings,
    reviewer: quietReviewer,
    busy: () => bulk.running,
    onReviewed: (games) async => tray?.reviewed(games),
    afterCheck: quietEngine.shutdown,
  )..start();
  // A review the player starts goes first.
  bulk.addListener(() {
    if (bulk.running && quietReviewer.running) quietReviewer.stop();
  });
  LicenseRegistry.addLicense(bundledLicenses);
  unawaited(precachePieces());
  // Opening names / theory detection load in a background isolate.
  unawaited(
    OpeningBook.load().then((book) {
      analysis.setBook(book);
      // With the book, so book moves are judged as Insights judges them.
      return backfillBlunders(
        store: store,
        blunders: blunders,
        settings: settings,
        analysis: analysis,
      );
    }),
  );
  final navigator = GlobalKey<NavigatorState>();
  late final Services services;
  if (Platform.isWindows) {
    tray = TrayWatch(
      store: store,
      settings: settings,
      watcher: watcher,
      book: () => analysis.book,
      open: (game) {
        // Close dialogs and pages that would cover the board.
        navigator.currentState?.popUntil((r) => r.isFirst);
        services.open(game);
      },
    )..start();
  }
  runApp(
    services = Services(
      store: store,
      settings: settings,
      engine: engine,
      analysis: analysis,
      browser: GamesBrowser(settings: settings),
      training: TrainingController(
        blunders: blunders,
        catalogue: catalogue,
        store: trainingStore,
        sound: sound,
        refute: refutationSearch(
          engine: engine,
          analysis: analysis,
          bulk: bulk,
        ),
        cancelSearch: engine.stop,
        demonstrate: () => settings.demonstrateWrong,
      ),
      sound: sound,
      profiles: profiles,
      bulk: bulk,
      watcher: watcher,
      endgames: endgames,
      focus: focus,
      tab: ValueNotifier(0),
      child: PlyApp(navigator: navigator),
    ),
  );
}

/// Licenses for components that are not Dart packages (those are collected
/// automatically by Flutter).
Stream<LicenseEntry> bundledLicenses() async* {
  final gpl3 = await rootBundle.loadString('assets/licenses/GPL-3.0.txt');
  final gpl2 = await rootBundle.loadString('assets/licenses/GPL-2.0.txt');
  yield LicenseEntryWithLineBreaks(
    ['Stockfish 19'],
    '''
Stockfish 19, a UCI chess engine. Copyright (C) 2004-2026 The Stockfish developers (see AUTHORS file).
Ply bundles the unmodified official binary "stockfish-android-arm64-universal" from
https://github.com/official-stockfish/Stockfish/releases/tag/sf_19 . The complete corresponding
source code is available at that release (tag sf_19) and is included in the release archive.
Stockfish is free software under the GNU General Public License version 3.

$gpl3''',
  );
  yield LicenseEntryWithLineBreaks(
    ['Cburnett chess pieces'],
    '''
Chess piece artwork by Colin M. L. Burnett (Cburnett), unmodified SVG files from the Lichess
repository (lichess-org/lila, public/piece/cburnett), distributed under the GNU General Public
License version 2 or later. The originals on Wikimedia Commons are also available under
GFDL 1.2+, CC BY-SA 3.0 and BSD licenses.

$gpl2''',
  );
  yield const LicenseEntryWithLineBreaks(
    ['Lichess chess-openings'],
    '''
Opening names from https://github.com/lichess-org/chess-openings (commit a6189a30),
dedicated to the public domain under CC0 1.0 Universal.''',
  );
}

class PlyApp extends StatelessWidget {
  const PlyApp({super.key, this.navigator});
  final GlobalKey<NavigatorState>? navigator;

  @override
  Widget build(BuildContext context) {
    final settings = Services.of(context).settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'Ply',
        navigatorKey: navigator,
        debugShowCheckedModeBanner: false,
        theme: plyTheme(
          Brightness.light,
          BoardTheme(settings.boardStyle.light, settings.boardStyle.dark),
        ),
        darkTheme: plyTheme(
          Brightness.dark,
          BoardTheme(settings.boardStyle.light, settings.boardStyle.dark),
        ),
        themeMode: settings.themeMode,
        home: const HomeShell(),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  static const _pages = [
    AnalyzeScreen(),
    TrainingScreen(),
    GamesScreen(),
    InsightsScreen(),
    SettingsScreen(),
    LibraryScreen(),
    BoardDrillsScreen(),
  ];

  /// The order sections are listed in (the numbers are tab indices).
  static const _order = [0, 1, 6, 5, 2, 3, 4];
  static const _dest = [
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Analyze'),
    (Icons.extension_outlined, Icons.extension, 'Training'),
    (Icons.history, Icons.history, 'History'),
    (Icons.insights_outlined, Icons.insights, 'Insights'),
    (Icons.tune_outlined, Icons.tune, 'Settings'),
    (Icons.menu_book_outlined, Icons.menu_book, 'Library'),
    (Icons.school_outlined, Icons.school, 'Board'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(Services.of(context).watcher?.check());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Desktop never reports `paused`: leaving the window gives `inactive`
    // (behind another app) or `hidden` (minimised). Don't compete with a
    // game for the CPU while live analysis is not being looked at.
    final s = Services.of(context);
    final a = s.analysis;
    s.watcher?.background = state != AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      a.resumeLive();
      unawaited(s.watcher?.check());
    } else {
      a.pauseLive();
    }
  }

  /// Narrow windows have no hover menu: the Training pages slide up instead.
  void _chooseTraining(BuildContext context) {
    final services = Services.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final page in TrainingPage.values)
              ListTile(
                title: Text(page.label),
                onTap: () {
                  Navigator.pop(sheet);
                  services.openTraining(page);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final tab = services.tab;
    return ListenableBuilder(
      listenable: Listenable.merge([
        tab,
        services.analysing,
        services.puzzleBoard,
      ]),
      builder: (context, _) {
        final i = tab.value;
        final over = services.analysing.value;
        final desktop = MediaQuery.sizeOf(context).width >= desktopWidth;
        // Analysis opened from a section covers it without leaving it.
        final puzzle = services.puzzleBoard.value;
        final body = Stack(
          children: [
            IndexedStack(index: over ? 0 : i, children: _pages),
            // A finished puzzle's analysis covers the section it came from.
            if (puzzle != null)
              Positioned.fill(
                child: services.withAnalysis(
                  puzzle,
                  PuzzleAnalysisScreen(onBack: services.closePuzzleAnalysis),
                ),
              ),
          ],
        );
        return PopScope(
          canPop: i == 0 && !over && puzzle == null,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (puzzle != null) {
              services.closePuzzleAnalysis();
            } else {
              over ? services.analysing.value = false : tab.value = 0;
            }
          },
          child: Scaffold(
            body: desktop
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NavRail(
                        items: [
                          for (final n in _order.take(_order.length - 1))
                            (n, _dest[n].$1, _dest[n].$2, _dest[n].$3),
                        ],
                        footer: [
                          (
                            _order.last,
                            _dest[_order.last].$1,
                            _dest[_order.last].$2,
                            _dest[_order.last].$3,
                          ),
                        ],
                      ),
                      Expanded(child: body),
                    ],
                  )
                : body,
            bottomNavigationBar: desktop
                ? null
                : NavigationBar(
                    selectedIndex: _order.indexOf(i),
                    height: 64,
                    onDestinationSelected: (v) => _order[v] == trainingTab
                        ? _chooseTraining(context)
                        : services.go(_order[v]),
                    destinations: [
                      for (final n in _order)
                        NavigationDestination(
                          icon: Icon(_dest[n].$1),
                          selectedIcon: Icon(_dest[n].$2),
                          label: _dest[n].$3,
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
