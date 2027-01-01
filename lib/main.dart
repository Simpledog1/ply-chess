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
import 'storage/custom_looks.dart';
import 'storage/data_folder.dart';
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
import 'ui/shortcuts.dart';
import 'ui/settings_screen.dart';
import 'ui/tray.dart';
import 'theme/ply_theme.dart';
import 'ui/today_screen.dart';
import 'ui/training/training_screen.dart';
import 'training/blunder_store.dart';
import 'library/learning_store.dart';
import 'training/endgame_progress.dart';
import 'training/focus_store.dart';
import 'training/game_context.dart';
import 'training/puzzle_catalogue.dart';
import 'training/repertoire_store.dart';
import 'training/training_controller.dart';
import 'training/training_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Windows: %APPDATA%\Simpledog1\kiv (never the install folder).
  // Android keeps the documents folder used by earlier versions.
  final dir = Platform.isAndroid
      ? await getApplicationDocumentsDirectory()
      : await carryOverData(await getApplicationSupportDirectory());
  final settings = Settings(dir);
  await settings.load();
  final looks = CustomLooks(dir);
  await looks.load();
  final store = GameStore(dir);
  await store.load();
  // Puzzle training: progress loads now; the puzzle library (starter pack
  // plus downloads) parses in the background.
  final trainingStore = TrainingStore(dir);
  await trainingStore.load();
  final endgames = EndgameProgress(dir);
  await endgames.load();
  final learning = LearningStore(dir);
  await learning.load();
  // Lesson progress used to live in settings.json; carry it over once.
  await learning.importLegacy(settings.libraryDone);
  final repertoires = RepertoireStore(dir);
  await repertoires.load();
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
        services.review(game);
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
        contextOf: (b) => blunderContext(b, store.games, settings.thresholds),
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
      learning: learning,
      repertoires: repertoires,
      focus: focus,
      looks: looks,
      tab: ValueNotifier(todayTab),
      child: PlyApp(navigator: navigator),
    ),
  );
}

/// Licenses for components that are not Dart packages (those are collected
/// automatically by Flutter).
Stream<LicenseEntry> bundledLicenses() async* {
  final gpl3 = await rootBundle.loadString('assets/licenses/GPL-3.0.txt');
  final gpl2 = await rootBundle.loadString('assets/licenses/GPL-2.0.txt');
  final stockfish = Platform.isWindows
      ? 'stockfish-windows-x86-64-universal'
      : 'stockfish-android-arm64-universal';
  yield LicenseEntryWithLineBreaks(
    ['Stockfish 19'],
    '''
Stockfish 19, a UCI chess engine. Copyright (C) 2004-2026 The Stockfish developers (see AUTHORS file).
kiv bundles the unmodified official binary "$stockfish" from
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

class PlyApp extends StatefulWidget {
  const PlyApp({super.key, this.navigator});
  final GlobalKey<NavigatorState>? navigator;

  @override
  State<PlyApp> createState() => _PlyAppState();
}

class _PlyAppState extends State<PlyApp> {
  late final _navigator = widget.navigator ?? GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final settings = s.settings;
    ThemeData themed(Brightness b) => withBoardLook(
      plyTheme(b),
      s.looks?.board(settings.customBoard)?.theme ??
          BoardTheme(settings.boardStyle.light, settings.boardStyle.dark),
      s.looks?.pieceSet(settings.pieceSet),
      settings.pieceStyle,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([settings, ?s.looks]),
      builder: (context, _) => MaterialApp(
        title: 'kiv',
        navigatorKey: _navigator,
        // Above every page, so that `?` works on all of them.
        builder: (_, child) => Hotkeys(
          bindings: () => {
            const KeyCombo.char('?'): () =>
                showShortcuts(_navigator.currentState!.overlay!.context),
          },
          child: child!,
        ),
        debugShowCheckedModeBanner: false,
        theme: themed(Brightness.light),
        darkTheme: themed(Brightness.dark),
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
    TodayScreen(),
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

  /// Narrow windows have no hover menu: a section's pages slide up instead.
  void _choosePage(List<PageEntry> pages) => showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (label, _, open) in pages)
            ListTile(
              title: Text(label),
              onTap: () {
                Navigator.pop(sheet);
                open();
              },
            ),
        ],
      ),
    ),
  );

  /// 1 to 5 open the sections and a comma opens Settings.
  Map<KeyCombo, VoidCallback?> _sectionKeys(Services s) => {
    for (final (i, n) in navSections.indexed)
      for (final alt in const [false, true])
        KeyCombo.digit(i + 1, alt: alt): () =>
            n.tab == trainingTab ? s.openTraining() : s.go(n.tab),
    const KeyCombo.char(','): () => s.go(settingsTab),
    const KeyCombo(LogicalKeyboardKey.comma, control: true): () =>
        s.go(settingsTab),
  };

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final tab = services.tab;
    return Hotkeys(
      bindings: () => _sectionKeys(services),
      child: ListenableBuilder(
        listenable: Listenable.merge([
          tab,
          services.analysisFrom,
          services.puzzleBoard,
        ]),
        builder: (context, _) {
          final i = tab.value;
          final from = services.analysisFrom.value;
          final desktop = MediaQuery.sizeOf(context).width >= desktopWidth;
          final puzzle = services.puzzleBoard.value;
          final body = Stack(
            children: [
              HotkeysCovered(
                covered: puzzle != null,
                child: IndexedStack(index: i, children: _pages),
              ),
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
            canPop: i == todayTab && puzzle == null,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (puzzle != null) {
                services.closePuzzleAnalysis();
              } else {
                services.go(from ?? todayTab);
              }
            },
            child: Scaffold(
              body: desktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const NavRail(),
                        Expanded(child: body),
                      ],
                    )
                  : body,
              bottomNavigationBar: desktop
                  ? null
                  : NavigationBar(
                      // Everything outside the main sections is under More.
                      selectedIndex: switch (navSections.indexWhere(
                        (n) => n.tab == sectionOf(i),
                      )) {
                        -1 => navSections.length,
                        final n => n,
                      },
                      height: 64,
                      onDestinationSelected: (v) {
                        if (v == navSections.length) {
                          _choosePage([
                            ...extraPages(services),
                            (
                              'Settings',
                              i == settingsTab,
                              () => services.go(settingsTab),
                            ),
                          ]);
                        } else if (navSections[v].tab == trainingTab) {
                          _choosePage(trainingPages(services));
                        } else {
                          services.go(navSections[v].tab);
                        }
                      },
                      destinations: [
                        for (final n in [...navSections, navMore])
                          NavigationDestination(
                            icon: Icon(n.icon),
                            selectedIcon: Icon(n.selected),
                            label: n.label,
                          ),
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}
