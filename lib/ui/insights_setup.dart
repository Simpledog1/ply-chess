import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../analysis/bulk_review.dart';
import '../online/online_games.dart';
import 'services.dart';
import '../theme/ply_theme.dart';

/// Starts a bulk review. Reviewed games are saved on this PC (that is what
/// feeds Insights), so local history is turned on first.
Future<void> startBulkReview(
  Services s,
  ChessSite site,
  String username,
  int games,
) async {
  final bulk = s.bulk;
  if (bulk == null) return;
  if (!s.settings.saveHistory) {
    await s.settings.update((x) => x.saveHistory = true);
  }
  await bulk.start(site, username, games);
}

const _counts = [25, 50, 100, 200];

/// The most games one typed count can ask for.
const maxInsightsGames = 2000;

/// Rough time: about 20 seconds a game at depth 14, scaled by depth.
int estimateMinutes(int games, int depth) =>
    (games * 20 * (depth / 14) / 60).ceil().clamp(1, 100000);

/// Insights with nothing to show yet: pick an account, how many games,
/// press Start. kiv downloads, reviews and saves them.
class InsightsSetupCard extends StatefulWidget {
  const InsightsSetupCard({
    super.key,
    this.onDone,
    this.title = 'Set up Insights',
  });
  final String title;

  /// Called when a run finishes (used to close "Change account").
  final VoidCallback? onDone;

  @override
  State<InsightsSetupCard> createState() => _InsightsSetupCardState();
}

class _InsightsSetupCardState extends State<InsightsSetupCard> {
  final _name = TextEditingController();
  ChessSite _site = ChessSite.chessCom;
  int _games = 100;
  final _custom = TextEditingController();
  String? _error;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final settings = Services.of(context).settings;
    _games = settings.insightsGames.clamp(1, maxInsightsGames);
    if (!_counts.contains(_games)) _custom.text = '$_games';
    final p = settings.profile ?? settings.profiles.firstOrNull;
    if (p != null) {
      _site = p.site;
      _name.text = p.username;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _custom.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final s = Services.of(context);
    final String name;
    try {
      name = checkUsername(_name.text);
    } on OnlineException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    setState(() => _error = null);
    await s.settings.useProfile(_site, name);
    await s.settings.update((x) {
      x.insightsGames = _games;
      // The player's own account: new games come in by themselves.
      x.watched[profileKey(_site, name)] = true;
    });
    await startBulkReview(s, _site, name, _games);
  }

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final bulk = s.bulk!;
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    return ListenableBuilder(
      listenable: bulk,
      builder: (context, _) {
        final others = [
          for (final pr in s.settings.profiles)
            if (pr.site != _site ||
                pr.username.toLowerCase() != _name.text.trim().toLowerCase())
              pr,
        ];
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: p.panelBox(radius: PlyCorners.of(context).panel),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                'kiv downloads your recent public games, reviews them with '
                'the engine and shows what keeps going wrong. The games and '
                'reviews are saved on this PC.',
                style: muted,
              ),
              const SizedBox(height: 14),
              if (bulk.running)
                BulkProgress(bulk: bulk)
              else ...[
                Text('1. Your account', style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SegmentedButton<ChessSite>(
                      showSelectedIcon: false,
                      segments: [
                        for (final site in ChessSite.values)
                          ButtonSegment(value: site, label: Text(site.label)),
                      ],
                      selected: {_site},
                      onSelectionChanged: (v) =>
                          setState(() => _site = v.first),
                    ),
                    SizedBox(
                      width: 240,
                      child: TextField(
                        controller: _name,
                        decoration: const InputDecoration(
                          labelText: 'Username',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => setState(() => _error = null),
                        onSubmitted: (_) => _go(),
                      ),
                    ),
                  ],
                ),
                if (others.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final pr in others)
                        ActionChip(
                          label: Text('${pr.username} · ${pr.site.label}'),
                          onPressed: () => setState(() {
                            _site = pr.site;
                            _name.text = pr.username;
                          }),
                        ),
                    ],
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _error!,
                      style: muted?.copyWith(color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 14),
                Text('2. How many games?', style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final n in _counts)
                      ChoiceChip(
                        label: Text('$n games'),
                        selected: _custom.text.isEmpty && _games == n,
                        onSelected: (_) => setState(() {
                          _custom.clear();
                          _games = n;
                        }),
                      ),
                    SizedBox(
                      width: 130,
                      child: TextField(
                        key: const ValueKey('custom-games'),
                        controller: _custom,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        decoration: const InputDecoration(
                          hintText: 'Other',
                          suffixText: 'games',
                        ),
                        onChanged: (v) => setState(() {
                          final n = int.tryParse(v);
                          _games = n == null || n == 0
                              ? 100
                              : n.clamp(1, maxInsightsGames);
                          // Show the number that will really be used.
                          if (n != null && n > maxInsightsGames) {
                            _custom.text = '$maxInsightsGames';
                          }
                        }),
                        onSubmitted: (_) => _go(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$_games games, about '
                  '${estimateMinutes(_games, s.settings.reviewDepth)} min.',
                  style: muted,
                ),
                const SizedBox(height: 14),
                Text('3. Start', style: theme.textTheme.titleSmall),
                const SizedBox(height: 6),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _go,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start'),
                    ),
                    if (bulk.phase == BulkPhase.failed) ...[
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _go,
                        child: const Text('Retry'),
                      ),
                    ],
                  ],
                ),
                if (bulk.message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      bulk.message!,
                      style: bulk.phase == BulkPhase.failed
                          ? muted?.copyWith(color: theme.colorScheme.error)
                          : muted,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  'You can also open and review a game yourself in Games.',
                  style: muted,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// "Reviewing game X of N", a bar and Stop.
class BulkProgress extends StatelessWidget {
  const BulkProgress({super.key, required this.bulk});
  final BulkReviewer bulk;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              bulk.phase == BulkPhase.downloading
                  ? 'Getting games…'
                  : 'Reviewing game ${bulk.reviewed + 1} of ${bulk.total}',
            ),
          ),
          TextButton(onPressed: bulk.stop, child: const Text('Stop')),
        ],
      ),
      LinearProgressIndicator(
        value: bulk.total == 0 ? null : bulk.reviewed / bulk.total,
      ),
    ],
  );
}

/// Above a working report: whose games it is based on, with Update and
/// Change account.
class InsightsUpdateRow extends StatefulWidget {
  const InsightsUpdateRow({
    super.key,
    required this.reviewedGames,
    this.clockNote = false,
  });
  final int reviewedGames;

  /// The games have no clock times: say what Update does about it.
  final bool clockNote;

  @override
  State<InsightsUpdateRow> createState() => _InsightsUpdateRowState();
}

class _InsightsUpdateRowState extends State<InsightsUpdateRow> {
  bool _changing = false;

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final bulk = s.bulk!;
    final profile = s.settings.profile;
    if (profile == null) return const SizedBox.shrink();
    if (_changing) {
      return InsightsSetupCard(onDone: () => setState(() => _changing = false));
    }
    final p = PlyPalette.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: p.muted);
    void update() => startBulkReview(
      s,
      profile.site,
      profile.username,
      s.settings.insightsGames,
    );
    return ListenableBuilder(
      listenable: bulk,
      builder: (context, _) {
        final failed = bulk.phase == BulkPhase.failed && bulk.message != null;
        final based = Text(
          'Based on ${profile.site.label} · ${profile.username} · '
          '${widget.reviewedGames} games',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontFeatures: tabularFigures),
        );
        final actions = Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.md,
          runSpacing: Space.xs,
          children: [
            OutlinedButton(
              style: compactButton(context),
              onPressed: update,
              child: const Text('Update'),
            ),
            TextButton(
              style: linkButton(context).copyWith(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              onPressed: () => setState(() => _changing = true),
              child: const Text('Change account'),
            ),
          ],
        );
        final below =
            MediaQuery.sizeOf(context).width <
            MediaQuery.textScalerOf(context).scale(560);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.lg,
                vertical: Space.sm,
              ),
              decoration: p.panelBox(radius: PlyCorners.of(context).panel),
              child: bulk.running
                  ? BulkProgress(bulk: bulk)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (below) ...[
                          based,
                          const SizedBox(height: Space.xs),
                          actions,
                        ] else
                          Row(
                            children: [
                              Expanded(child: based),
                              const SizedBox(width: Space.md),
                              actions,
                            ],
                          ),
                        if (bulk.message != null && !failed)
                          Text(bulk.message!, style: muted),
                        if (widget.clockNote)
                          Text(
                            'No clock times in these games. Update fetches '
                            'them, which turns on the rushing and '
                            'time-trouble checks.',
                            style: muted,
                          ),
                      ],
                    ),
            ),
            if (failed) ...[
              const SizedBox(height: Space.sm),
              _ErrorBanner(
                message: bulk.message!,
                onRetry: update,
                onDismiss: bulk.dismiss,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A failed update, in a slim line of its own until it is retried or closed.
class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.onRetry,
    required this.onDismiss,
  });
  final String message;
  final VoidCallback onRetry, onDismiss;

  @override
  Widget build(BuildContext context) {
    final red = tintOf(context, PlyPalette.of(context).red, strength: 0.12);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.only(left: Space.lg, right: Space.xs),
        decoration: BoxDecoration(
          color: red.fill,
          borderRadius: BorderRadius.circular(PlyCorners.of(context).tile),
          border: Border.all(color: red.edge.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, size: 18, color: red.ink),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: Text(message, style: TextStyle(color: red.ink)),
              ),
            ),
            const SizedBox(width: Space.sm),
            OutlinedButton(
              style: compactButton(context),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
            IconButton(
              tooltip: 'Dismiss',
              onPressed: onDismiss,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
