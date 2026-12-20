part of 'training_screen.dart';

/// Opens the custom collection builder. [initial] pre-fills it (used when
/// training a weakness from Insights); [onCreated] runs after the
/// collection exists, before its first puzzle opens.
Future<void> openCustomCollection(
  BuildContext context, {
  CustomCriteria? initial,
  VoidCallback? onCreated,
}) {
  final t = Services.of(context).training;
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _Scope(
        notifier: t,
        child: _CustomCollection(
          controller: t,
          initial: initial,
          onCreated: onCreated,
        ),
      ),
    ),
  );
}

/// Starts a custom collection for something the player wants to practise
/// (a weakness in Insights, a lesson's idea). [criteriaFor] gets the
/// player's puzzle rating; null means there is nothing to build. Without a
/// calibrated profile a message says why and Training opens instead; other
/// open collections carry on beside the new one. [button] names the button
/// pressed.
void trainThemes(
  BuildContext context,
  CustomCriteria? Function(double estimate) criteriaFor, {
  String button = 'Train this',
}) {
  final s = Services.of(context);
  final t = s.training;
  final prof = t.profile;
  final messenger = ScaffoldMessenger.of(context);
  if (prof == null || !prof.calibrated) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Set up Puzzle Training first, then come back and press $button.',
        ),
      ),
    );
    s.openTraining();
    return;
  }
  final criteria = criteriaFor(prof.estimate);
  if (criteria == null) return;
  openCustomCollection(context, initial: criteria, onCreated: s.openTraining);
}

/// Length tags say how long a puzzle is, not what it teaches.
const _lengthThemes = {'oneMove', 'short', 'long', 'veryLong'};

/// The themes worth offering for a collection: the ones with at least 30
/// puzzles in the library, most common first (at most 40).
List<String> offeredThemes(Iterable<Puzzle> puzzles) {
  final counts = <String, int>{};
  for (final p in puzzles) {
    for (final th in p.themes) {
      if (!_lengthThemes.contains(th)) counts[th] = (counts[th] ?? 0) + 1;
    }
  }
  final common = counts.entries.where((e) => e.value >= 30).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return [for (final e in common.take(40)) e.key];
}

/// Lets the player tick the themes they want in a collection. Returns the
/// new set, or null when the dialog is dismissed.
Future<Set<String>?> chooseThemes(
  BuildContext context, {
  required List<String> offered,
  required Set<String> chosen,
}) {
  final picked = {...chosen};
  return showDialog<Set<String>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Choose themes'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final th in {...offered, ...chosen})
                  FilterChip(
                    label: Text(themeName(th)),
                    selected: picked.contains(th),
                    onSelected: (on) => setState(() {
                      on ? picked.add(th) : picked.remove(th);
                    }),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, picked),
            child: const Text('Use these themes'),
          ),
        ],
      ),
    ),
  );
}

class _CustomCollection extends StatefulWidget {
  const _CustomCollection({
    required this.controller,
    this.initial,
    this.onCreated,
  });
  final TrainingController controller;
  final CustomCriteria? initial;
  final VoidCallback? onCreated;

  @override
  State<_CustomCollection> createState() => _CustomCollectionState();
}

class _CustomCollectionState extends State<_CustomCollection> {
  final _seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
  late final TextEditingController _size;
  late final TextEditingController _min;
  late final TextEditingController _max;
  late Set<String> _themes;
  bool _reuse = false;
  bool _busy = false;
  List<String> _offered = const [];
  Object? _plan;
  String _planKey = '';

  @override
  void initState() {
    super.initState();
    final t = widget.controller;
    final prof = t.profile!;
    int round50(double v) => ((v / 50).round() * 50).clamp(
      CustomCriteria.lowestRating,
      CustomCriteria.highestRating,
    );
    final c =
        widget.initial ??
        CustomCriteria(
          size: prof.preferredSize,
          minRating: round50(prof.estimate - 200),
          maxRating: round50(prof.estimate + 100),
        );
    _size = TextEditingController(text: '${c.size}');
    _min = TextEditingController(text: '${c.minRating}');
    _max = TextEditingController(text: '${c.maxRating}');
    _themes = {...c.themes};
    _reuse = c.allowReuse;
    _offered = offeredThemes(t.catalogue.all);
    // Themes asked for but rare must still be visible and removable.
    for (final th in _themes) {
      if (!_offered.contains(th)) _offered.add(th);
    }
  }

  @override
  void dispose() {
    _size.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  /// The criteria typed so far, or a message when a field is not a number.
  (CustomCriteria?, String?) _criteria() {
    final size = int.tryParse(_size.text.trim());
    final lo = int.tryParse(_min.text.trim());
    final hi = int.tryParse(_max.text.trim());
    if (size == null || lo == null || hi == null) {
      return (null, 'Type whole numbers in the size and rating boxes.');
    }
    final c = CustomCriteria(
      size: size,
      minRating: lo,
      maxRating: hi,
      themes: _themes,
      allowReuse: _reuse,
    );
    return (c, c.problem);
  }

  @override
  Widget build(BuildContext context) {
    final t = _watch(context);
    final theme = Theme.of(context);
    final p = PlyPalette.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: p.muted);
    final (criteria, problem) = _criteria();
    Object? plan;
    int? matches;
    if (criteria != null && problem == null) {
      matches = t.countMatching(criteria);
      final key =
          '${criteria.size} ${criteria.minRating} ${criteria.maxRating} '
          '${(_themes.toList()..sort()).join(',')} $_reuse '
          '${t.catalogue.size} ${t.store.collections.length}';
      if (key != _planKey) {
        _planKey = key;
        _plan = t.planCustom(criteria, seed: _seed);
      }
      plan = _plan;
    }
    final ready = plan is CollectionPlan ? plan : null;
    Widget number(String label, TextEditingController c, Key key) => SizedBox(
      width: 150,
      child: TextField(
        key: key,
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => setState(() {}),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Custom collection')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 940),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your puzzles', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        'Choose how many puzzles, how hard they are and which '
                        'themes. You still solve the collection three times.',
                        style: muted,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          number(
                            'Number of puzzles',
                            _size,
                            const Key('custom-size'),
                          ),
                          number(
                            'Lowest rating',
                            _min,
                            const Key('custom-min'),
                          ),
                          number(
                            'Highest rating',
                            _max,
                            const Key('custom-max'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text('Themes', style: theme.textTheme.titleSmall),
                      Text(
                        _themes.isEmpty
                            ? 'None chosen: any theme.'
                            : '${_themes.length} chosen: a puzzle needs at '
                                  'least one of them.',
                        style: muted,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final th in _offered)
                            FilterChip(
                              label: Text(themeName(th)),
                              selected: _themes.contains(th),
                              onSelected: (on) => setState(() {
                                on ? _themes.add(th) : _themes.remove(th);
                              }),
                            ),
                        ],
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Allow puzzles from earlier collections',
                        ),
                        value: _reuse,
                        onChanged: (v) => setState(() => _reuse = v),
                      ),
                    ],
                  ),
                ),
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (problem != null)
                        Text(
                          problem,
                          style: TextStyle(color: theme.colorScheme.error),
                        )
                      else
                        Text('$matches puzzles match', style: muted),
                      const SizedBox(height: 12),
                      if (plan is CollectionPlan) ...[
                        _PlanPreview(plan),
                        const SizedBox(height: 12),
                      ] else if (plan is Shortage) ...[
                        _Note(
                          icon: Icons.inventory_2_outlined,
                          title: 'Not enough suitable puzzles',
                          text: plan.message,
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: () => showPuzzleDownloads(context),
                              icon: const Icon(Icons.cloud_download_outlined),
                              label: const Text('Download puzzles'),
                            ),
                            if (!_reuse &&
                                plan.availableWithReuse >= plan.wanted)
                              OutlinedButton(
                                onPressed: () => setState(() => _reuse = true),
                                child: const Text(
                                  'Allow puzzles from earlier collections',
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      FilledButton.icon(
                        onPressed: ready != null && !_busy
                            ? () async {
                                setState(() => _busy = true);
                                await t.createCollection(
                                  ready,
                                  reason: 'Custom collection',
                                );
                                widget.onCreated?.call();
                                t.nextInCycle();
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              }
                            : null,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text(
                          'Create collection and start cycle 1',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
