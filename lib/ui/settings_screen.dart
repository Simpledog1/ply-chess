import 'dart:io';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Chess, Side;
import 'package:flutter/material.dart';

import '../analysis/habit_copy.dart' show plural;
import '../analysis/review.dart';
import '../chess/move_speed.dart';
import '../online/game_watcher.dart';
import '../storage/settings.dart';
import 'analysis_panels.dart' show showAnalysisSettings;
import 'games_screen.dart' show HistoryStatus, profileLabel;
import 'import_export.dart' show snack;
import 'services.dart';
import 'shortcuts.dart';
import 'sound_settings.dart';

const appVersion = '1.10.0';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _maxWidth = 860.0;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final st = s.settings;
    return ListenableBuilder(
      listenable: Listenable.merge([st, s.engine]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final t = st.thresholds;
        final cores = Platform.numberOfProcessors;
        Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(text, style: theme.textTheme.titleMedium),
        );
        return Scaffold(
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, c) => ListView(
                // Padding, not a narrower list: the wheel works beside it too.
                padding: EdgeInsets.symmetric(
                  horizontal: math.max(0, (c.maxWidth - _maxWidth) / 2),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Text(
                      'Settings',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  header('Appearance'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('System'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('Light'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('Dark'),
                        ),
                      ],
                      selected: {st.themeMode},
                      onSelectionChanged: (v) =>
                          st.update((x) => x.themeMode = v.first),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final b in BoardStyle.values)
                          _BoardSwatch(
                            b,
                            selected: st.boardStyle == b,
                            onTap: () => st.update((x) => x.boardStyle = b),
                          ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Board coordinates'),
                    value: st.showCoordinates,
                    onChanged: (v) => st.update((x) => x.showCoordinates = v),
                  ),
                  SwitchListTile(
                    title: const Text('Say why a piece can\'t move'),
                    subtitle: const Text(
                      'Shown when it is the other side\'s turn.',
                    ),
                    value: st.moveHints,
                    onChanged: (v) => st.update((x) => x.moveHints = v),
                  ),
                  SwitchListTile(
                    title: const Text('Demonstrate why wrong moves fail'),
                    subtitle: const Text(
                      'In every trainer, play out on the board how a wrong move '
                      'is punished. When off, a Why? button does it on request.',
                    ),
                    value: st.demonstrateWrong,
                    onChanged: (v) => st.update((x) => x.demonstrateWrong = v),
                  ),
                  const ListTile(
                    title: Text('Move speed'),
                    subtitle: Text(
                      'How fast replays, demonstrations and replies move the '
                      'pieces.',
                    ),
                  ),
                  // Below the text, not beside it: it needs the width on a phone.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SegmentedButton<MoveSpeed>(
                      segments: [
                        for (final v in MoveSpeed.values)
                          ButtonSegment(value: v, label: Text(v.label)),
                      ],
                      selected: {st.moveSpeed},
                      onSelectionChanged: (v) =>
                          st.update((x) => x.moveSpeed = v.first),
                    ),
                  ),
                  header('Sound'),
                  const SoundSettings(),
                  header('Profiles & privacy'),
                  const HistoryStatus(),
                  SwitchListTile(
                    title: const Text('Show history banner on Games'),
                    value: st.showHistoryNotice,
                    onChanged: (v) => st.update((x) => x.showHistoryNotice = v),
                  ),
                  if (s.watcher case final watcher?) _WatchSection(watcher),
                  ListTile(
                    title: const Text('Your usernames'),
                    subtitle: Text(
                      st.usernames.isEmpty
                          ? 'Other names you play under, so kiv knows your side in '
                                'pasted games'
                          : st.usernames.join(', '),
                    ),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () => _editUsernames(context),
                  ),
                  const _ProfilesSection(),
                  header('Engine'),
                  _Stepper(
                    title: 'Threads',
                    value: st.threads,
                    min: 1,
                    max: cores.clamp(1, 8),
                    onChanged: (v) async {
                      await st.update((x) => x.threads = v);
                      await s.engine.configure(threads: v, hashMb: st.hashMb);
                    },
                  ),
                  ListTile(
                    title: const Text('Hash memory'),
                    trailing: DropdownButton<int>(
                      value: st.hashMb,
                      items: [
                        for (final m in const [16, 32, 64, 128, 256])
                          DropdownMenuItem(value: m, child: Text('$m MB')),
                      ],
                      onChanged: (v) async {
                        if (v == null) return;
                        await st.update((x) => x.hashMb = v);
                        await s.engine.configure(
                          threads: st.threads,
                          hashMb: v,
                        );
                      },
                    ),
                  ),
                  ListTile(
                    title: const Text('Depth, lines, time limit and arrows'),
                    subtitle: const Text('Also behind the gear in Analyze'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showAnalysisSettings(context),
                  ),
                  const _EngineCheck(),
                  header('Move classification'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'How far a move must drop the winning chances to count. The '
                      'defaults and the formula are the ones Lichess uses.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  _ThresholdSlider(
                    'Inaccuracy from',
                    t.inaccuracy,
                    2,
                    15,
                    (v) => st.update(
                      (x) => x.thresholds = Thresholds(
                        inaccuracy: v,
                        mistake: t.mistake < v ? v : t.mistake,
                        blunder: t.blunder < v ? v : t.blunder,
                      ),
                    ),
                  ),
                  _ThresholdSlider(
                    'Mistake from',
                    t.mistake,
                    5,
                    25,
                    (v) => st.update(
                      (x) => x.thresholds = Thresholds(
                        inaccuracy: t.inaccuracy > v ? v : t.inaccuracy,
                        mistake: v,
                        blunder: t.blunder < v ? v : t.blunder,
                      ),
                    ),
                  ),
                  _ThresholdSlider(
                    'Blunder from',
                    t.blunder,
                    8,
                    40,
                    (v) => st.update(
                      (x) => x.thresholds = Thresholds(
                        inaccuracy: t.inaccuracy > v ? v : t.inaccuracy,
                        mistake: t.mistake > v ? v : t.mistake,
                        blunder: v,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: TextButton(
                        onPressed: () =>
                            st.update((x) => x.thresholds = const Thresholds()),
                        child: const Text('Reset to defaults (5 / 10 / 15)'),
                      ),
                    ),
                  ),
                  header('About'),
                  ListTile(
                    title: const Text('Keyboard shortcuts'),
                    subtitle: const Text('Press ? anywhere to see them.'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showShortcuts(context),
                  ),
                  ListTile(
                    title: const Text('kiv $appVersion'),
                    subtitle: const Text(
                      'Works offline. Your games stay on this PC.',
                    ),
                  ),
                  ListTile(
                    title: const Text('Licenses and credits'),
                    subtitle: const Text(
                      'Stockfish (GPLv3), Cburnett pieces (GPLv2+), dartchess (GPLv3) and others',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'kiv',
                      applicationVersion: appVersion,
                      applicationLegalese:
                          'Copyright (c) 2026 Simpledog1. kiv is free software under the GNU General '
                          'Public License version 3 or later and comes with no warranty. It also bundles '
                          'Stockfish, dartchess and the Cburnett pieces under their own GPL licenses. '
                          'Source: github.com/Simpledog1/ply-chess',
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _editUsernames(BuildContext context) async {
    final st = Services.of(context).settings;
    final c = TextEditingController(text: st.usernames.join(', '));
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your usernames'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. myname, myname_blitz',
            helperText: 'Comma separated',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (v == null) return;
    await st.update(
      (x) => x.usernames = v
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });
  final String title;
  final int value, min, max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(width: 28, child: Text('$value', textAlign: TextAlign.center)),
        IconButton(
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add),
        ),
      ],
    ),
  );
}

class _ThresholdSlider extends StatelessWidget {
  const _ThresholdSlider(
    this.label,
    this.value,
    this.min,
    this.max,
    this.onChanged,
  );
  final String label;
  final double value, min, max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        SizedBox(width: 120, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: (max - min).round(),
            label: '${value.round()}',
            onChanged: (v) => onChanged(v.roundToDouble()),
          ),
        ),
        SizedBox(width: 36, child: Text('${value.round()}%')),
      ],
    ),
  );
}

/// Starts the bundled engine and runs a short search, so it can be verified
/// on a real device.
class _EngineCheck extends StatefulWidget {
  const _EngineCheck();

  @override
  State<_EngineCheck> createState() => _EngineCheckState();
}

class _EngineCheckState extends State<_EngineCheck> {
  String? _result;
  bool _running = false;

  Future<void> _run() async {
    final s = Services.of(context);
    setState(() {
      _running = true;
      _result = null;
    });
    final sw = Stopwatch()..start();
    try {
      final e = await s.engine.engine;
      final r = await e.search(
        fen: Chess.initial.fen,
        turn: Side.white,
        depth: 18,
      );
      final b = r.best!;
      _result =
          '${e.name} OK · depth ${b.depth} · ${b.eval.label} · best ${r.bestMove}'
          '${b.nps != null ? ' · ${(b.nps! / 1000).round()} kN/s' : ''} · ${sw.elapsedMilliseconds} ms';
    } catch (err) {
      _result = 'Engine check failed: ${s.engine.error ?? err}';
    }
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) => ListTile(
    title: const Text('Check engine'),
    subtitle: Text(
      _result ?? 'Runs a short Stockfish search and shows its speed',
    ),
    trailing: _running
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.play_circle_outline),
    onTap: _running ? null : _run,
  );
}

/// A small preview of a board style.
class _BoardSwatch extends StatelessWidget {
  const _BoardSwatch(this.style, {required this.selected, required this.onTap});
  final BoardStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget cell(bool light) => Container(
      width: 28,
      height: 28,
      color: light ? style.light : style.dark,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: '${style.label} board',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outline,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [cell(true), cell(false)],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [cell(false), cell(true)],
              ),
              const SizedBox(height: 4),
              Text(style.label, style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Importing finished games: which accounts, and whether kiv stays in the tray
/// for it.
class _WatchSection extends StatelessWidget {
  const _WatchSection(this.watcher);
  final GameWatcher watcher;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final st = s.settings;
    return ListenableBuilder(
      listenable: Listenable.merge([watcher, s.store]),
      builder: (context, _) {
        final watching = watcher.accounts.isNotEmpty;
        final at = watcher.lastCheck?.toLocal().toString().substring(11, 16);
        return Column(
          children: [
            for (final p in st.profiles)
              SwitchListTile(
                title: Text('Import new games of ${profileLabel(p.key)}'),
                subtitle: const Text(
                  'Saves and analyses finished games whenever you open or '
                  'return to kiv',
                ),
                value: watcher.watches(p),
                onChanged: (v) async {
                  await st.update((x) {
                    x.watched[p.key] = v;
                    if (v) x.saveHistory = true;
                  });
                  if (v) await watcher.check();
                },
              ),
            if (Platform.isWindows)
              SwitchListTile(
                title: const Text('Minimize to tray and watch for games'),
                subtitle: Text(
                  !watching
                      ? 'Turn on an account above first'
                      : 'Closing the window keeps kiv running by the clock. It '
                            'checks about once a minute and tells you when a '
                            'game is analysed.'
                            '${watcher.problem != null
                                ? '\nLast check: ${watcher.problem}'
                                : at != null
                                ? '\nLast check: $at'
                                : ''}',
                ),
                value: watching && st.trayWatch,
                onChanged: watching
                    ? (v) => st.update((x) => x.trayWatch = v)
                    : null,
              ),
          ],
        );
      },
    );
  }
}

/// Remembered profiles with their saved data, and delete buttons.
class _ProfilesSection extends StatelessWidget {
  const _ProfilesSection();

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final st = s.settings;
    return ListenableBuilder(
      listenable: Listenable.merge([s.store, s.training]),
      builder: (context, _) {
        final counts = s.store.countsByProfile();
        final theme = Theme.of(context);
        final muted = theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in st.profiles)
              ListTile(
                leading: Icon(
                  p.key == st.currentProfile
                      ? Icons.person
                      : Icons.person_outline,
                ),
                title: Text(profileLabel(p.key)),
                subtitle: Text(
                  '${plural(counts[p.key] ?? 0, 'saved game')} · last used '
                  '${p.lastUsed.toLocal().toString().substring(0, 16)}',
                ),
                trailing: IconButton(
                  tooltip: 'Forget profile and delete its data',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (!await _confirm(
                      context,
                      'Delete ${profileLabel(p.key)}?',
                      'Forgets this username and deletes its '
                          '${plural(counts[p.key] ?? 0, 'saved game')} and '
                          'analysis from this PC. Nothing on ${p.site.label} changes.',
                    )) {
                      return;
                    }
                    await s.store.deleteProfile(p.key);
                    await st.forgetProfile(p.key);
                    s.browser.forget(p.key);
                    if (context.mounted) snack(context, 'Profile deleted');
                  },
                ),
              ),
            ListTile(
              title: const Text('Games per page'),
              subtitle: const Text('How many recent games to load at a time'),
              trailing: DropdownButton<int>(
                value: st.pageSize,
                items: [
                  for (final n in const [10, 20, 30, 50])
                    DropdownMenuItem(value: n, child: Text('$n')),
                ],
                onChanged: (v) {
                  if (v != null) st.update((x) => x.pageSize = v);
                },
              ),
            ),
            ListTile(
              title: const Text('Delete all local history'),
              subtitle: Text(
                '${plural(s.store.games.length, 'saved game')}, '
                '${plural(s.store.positions.length, 'pinned position')}',
              ),
              trailing: const Icon(Icons.delete_forever_outlined),
              enabled: s.store.games.isNotEmpty || s.store.positions.isNotEmpty,
              onTap: () async {
                if (!await _confirm(
                  context,
                  'Delete all local history?',
                  'Removes every saved game, analysis and pinned position '
                      'from this PC. Profiles and settings are kept.',
                )) {
                  return;
                }
                await s.store.deleteAll();
                if (context.mounted) snack(context, 'Local history deleted');
              },
            ),
            if (s.profiles case final profiles?)
              ListenableBuilder(
                listenable: profiles,
                builder: (context, _) => ListTile(
                  title: const Text('Delete cached player pictures'),
                  subtitle: Text(
                    '${plural(profiles.size, 'player')} from games you opened, '
                    'kept so they show offline',
                  ),
                  trailing: const Icon(Icons.delete_forever_outlined),
                  enabled: profiles.size > 0,
                  onTap: () async {
                    await profiles.clear();
                    if (context.mounted) {
                      snack(context, 'Player pictures deleted');
                    }
                  },
                ),
              ),
            ListTile(
              title: const Text('Delete puzzle training data'),
              subtitle: Text(
                'Your level, '
                '${plural(s.training.store.collections.length, 'collection')} '
                'and every attempt. Downloaded puzzles are kept.',
              ),
              trailing: const Icon(Icons.delete_forever_outlined),
              enabled:
                  s.training.profile != null ||
                  s.training.store.collections.isNotEmpty,
              onTap: () async {
                if (!await _confirm(
                  context,
                  'Delete puzzle training data?',
                  'Removes your training level, every collection, cycle and '
                      'puzzle attempt from this PC. This cannot be undone.',
                )) {
                  return;
                }
                s.training.closeSession();
                await s.training.store.deleteAll();
                if (context.mounted) snack(context, 'Training data deleted');
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Data folder: ${st.dir.path}\n'
                'kiv sends only usernames to Lichess or Chess.com: yours, to '
                'load public games, and those of both players in a game from '
                'that site, to show their profiles. It never asks for '
                'passwords or tokens, a username does not prove the account '
                'is yours, and kiv is not affiliated with either site.',
                style: muted,
              ),
            ),
          ],
        );
      },
    );
  }
}
