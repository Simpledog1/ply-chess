import 'package:flutter/material.dart';

/// A player's picture, or their initials on a colour derived from the name.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.name,
    this.url,
    this.size = 34,
    this.highlight = false,
  });

  final String name;
  final String? url;
  final double size;

  /// Marks the user's own side.
  final bool highlight;

  static const _colors = [
    Color(0xFF3563CF),
    Color(0xFF2F7D6D),
    Color(0xFF8A5A2B),
    Color(0xFF6B4E9B),
    Color(0xFF9B3F52),
    Color(0xFF55606E),
  ];

  @override
  Widget build(BuildContext context) {
    final words = name
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((w) => w.isNotEmpty);
    final initials = words.isEmpty
        ? '?'
        : words.take(2).map((w) => w[0].toUpperCase()).join();
    final color =
        _colors[name.codeUnits.fold(0, (a, b) => a + b) % _colors.length];
    final fallback = Container(
      color: color,
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.38,
        ),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.22),
        border: highlight
            ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null
          ? fallback
          : Image.network(
              url!,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => fallback,
              loadingBuilder: (_, child, p) => p == null ? child : fallback,
            ),
    );
  }
}
