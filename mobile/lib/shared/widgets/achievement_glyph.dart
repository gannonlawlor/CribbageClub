import 'package:flutter/material.dart';

/// Renders an in-app achievement glyph from `assets/achievements/<key>.png`,
/// tinted to [color] so it adapts cleanly across bronze, silver, gold, locked,
/// dark, and light themes. Falls back to [fallbackIcon] when the glyph asset
/// is not bundled.
class AchievementGlyph extends StatelessWidget {
  static String assetPathForKey(String achievementKey) =>
      'assets/achievements/${achievementKey.toLowerCase()}.png';

  final String achievementKey;
  final double size;
  final Color color;
  final IconData fallbackIcon;

  const AchievementGlyph({
    super.key,
    required this.achievementKey,
    required this.size,
    required this.color,
    this.fallbackIcon = Icons.emoji_events,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPathForKey(achievementKey),
      width: size,
      height: size,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => Icon(fallbackIcon, size: size, color: color),
    );
  }
}
