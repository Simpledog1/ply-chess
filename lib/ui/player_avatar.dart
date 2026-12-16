import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/ply_theme.dart';

/// A player's saved profile picture, or a neutral silhouette when there is
/// none (local games, PGNs, players without a public picture).
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    this.image,
    this.size = 34,
    this.highlight = false,
  });

  final File? image;
  final double size;

  /// Marks the user's own side.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = PlyPalette.of(context);
    final fallback = ColoredBox(
      color: p.raised,
      child: Center(
        child: Icon(Icons.person, size: size * 0.7, color: p.muted),
      ),
    );
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return Container(
      width: size,
      height: size,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.18),
        border: Border.all(
          color: highlight ? Theme.of(context).colorScheme.primary : p.line,
          width: highlight ? 2 : 1,
        ),
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.18),
      ),
      clipBehavior: Clip.antiAlias,
      child: image == null
          ? fallback
          : Image.file(
              image!,
              fit: BoxFit.cover,
              cacheWidth: pixels,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}
