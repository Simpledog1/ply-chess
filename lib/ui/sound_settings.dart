import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../audio/sounds.dart';
import 'services.dart';
import '../theme/ply_theme.dart';

/// Settings → Sound: on/off, volumes, theme with previews, categories.
class SoundSettings extends StatelessWidget {
  const SoundSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final s = Services.of(context);
    final st = s.settings;
    final p = PlyPalette.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final on = st.soundOn;
        Widget slider(String label, double value, void Function(double) set) =>
            ListTile(
              title: Text(label),
              subtitle: Row(
                children: [
                  Expanded(
                    child: Slider(
                      padding: const EdgeInsets.symmetric(vertical: Space.sm),
                      value: value,
                      divisions: 20,
                      label: '${(value * 100).round()}%',
                      onChanged: on ? set : null,
                      // Let the player hear the new level.
                      onChangeEnd: on
                          ? (_) => s.sound?.preview(st.soundTheme, Sfx.move)
                          : null,
                    ),
                  ),
                  SizedBox(
                    width: math.max(
                      56,
                      MediaQuery.textScalerOf(context).scale(36),
                    ),
                    child: Text(
                      '${(value * 100).round()}%',
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              title: const Text('Sounds'),
              subtitle: const Text(
                'Move, check and puzzle sounds. Everything is also shown on '
                'screen.',
              ),
              value: on,
              onChanged: (v) => st.update((x) => x.soundOn = v),
            ),
            slider(
              'Master volume',
              st.soundVolume,
              (v) => st.update((x) => x.soundVolume = v),
            ),
            slider(
              'Game and puzzle sounds',
              st.effectVolume,
              (v) => st.update((x) => x.effectVolume = v),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Text('Sound theme', style: theme.textTheme.titleSmall),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final t in SoundTheme.values)
                    Container(
                      width: 264,
                      decoration: p.cardBox().copyWith(
                        border: st.soundTheme == t
                            ? Border.all(color: theme.colorScheme.primary)
                            : null,
                      ),
                      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t.label,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                              // As tall as Use, so the cards line up.
                              st.soundTheme == t
                                  ? SizedBox.square(
                                      dimension: 40,
                                      child: Icon(
                                        Icons.check_circle,
                                        size: 20,
                                        color: theme.colorScheme.primary,
                                        semanticLabel: 'In use',
                                      ),
                                    )
                                  : TextButton(
                                      onPressed: () =>
                                          st.update((x) => x.soundTheme = t),
                                      child: const Text('Use'),
                                    ),
                            ],
                          ),
                          Text(
                            t.description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: p.muted,
                            ),
                          ),
                          Wrap(
                            children: [
                              for (final (label, sfx) in const [
                                ('Move', Sfx.move),
                                ('Capture', Sfx.capture),
                                ('Check', Sfx.check),
                                ('Solved', Sfx.solved),
                              ])
                                TextButton(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: Space.sm,
                                    ),
                                  ),
                                  onPressed: on
                                      ? () => s.sound?.preview(t, sfx)
                                      : null,
                                  child: Text(label),
                                ),
                              MenuAnchor(
                                menuChildren: [
                                  for (final (label, sfx) in const [
                                    ('Castling', Sfx.castle),
                                    ('Promotion', Sfx.promote),
                                    ('Checkmate', Sfx.mate),
                                    ('Draw', Sfx.draw),
                                    ('Right move', Sfx.correct),
                                    ('Wrong move', Sfx.wrong),
                                    ('Hint', Sfx.hint),
                                    ('Cycle complete', Sfx.cycle),
                                  ])
                                    MenuItemButton(
                                      // Stays open, to compare several.
                                      closeOnActivate: false,
                                      onPressed: on
                                          ? () => s.sound?.preview(t, sfx)
                                          : null,
                                      child: Text(label),
                                    ),
                                ],
                                builder: (context, menu, _) => TextButton(
                                  key: Key('more-sounds-${t.name}'),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: Space.sm,
                                    ),
                                  ),
                                  onPressed: on
                                      ? () => menu.isOpen
                                            ? menu.close()
                                            : menu.open()
                                      : null,
                                  child: const Text('More'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            for (final c in SoundCategory.values)
              SwitchListTile(
                title: Text(c.label),
                subtitle: Text(c.description),
                value: !st.mutedSounds.contains(c),
                onChanged: on
                    ? (v) => st.update((x) {
                        v ? x.mutedSounds.remove(c) : x.mutedSounds.add(c);
                      })
                    : null,
              ),
          ],
        );
      },
    );
  }
}
