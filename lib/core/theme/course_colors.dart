import 'package:flutter/material.dart';

/// Curated iOS pastel glass course hues covering all 8 hue sectors in light & dark modes.
/// Tuple: (lightCard, lightInk, darkCard, darkInk)
class CourseTint {
  const CourseTint({
    required this.chip,
    required this.onChip,
    required this.card,
    required this.onCard,
  });

  /// 小签底色。
  final Color chip;

  /// 小签上的文字色。
  final Color onChip;
  final Color card;
  final Color onCard;
}

const List<(int, int, int, int)> _courseColors = [
  (0xFFFFE5E5, 0xFF962426, 0xFF3B1E22, 0xFFFFB8BC), // 0: coral red
  (0xFFFFEBDC, 0xFF8C3B0C, 0xFF3A2417, 0xFFFFC599), // 1: tangerine peach
  (0xFFFFF4D2, 0xFF7D5300, 0xFF372F14, 0xFFFFDF8A), // 2: warm amber
  (0xFFF1F7D4, 0xFF47630C, 0xFF2B3316, 0xFFD9F08E), // 3: citrus olive
  (0xFFE4F6DC, 0xFF286016, 0xFF1E3319, 0xFFB0E69A), // 4: leaf sage
  (0xFFDDF6E2, 0xFF14632B, 0xFF17331E, 0xFF92E8A9), // 5: meadow green
  (0xFFDCF6EC, 0xFF0E6449, 0xFF14332A, 0xFF8AE8CA), // 6: emerald mint
  (0xFFDAF4F3, 0xFF0B605F, 0xFF133131, 0xFF84E4E2), // 7: aqua teal
  (0xFFDDF1FA, 0xFF0E5575, 0xFF142D3B, 0xFF8FD6F5), // 8: ice cyan
  (0xFFDFEEFF, 0xFF114B94, 0xFF162842, 0xFF9AC8FF), // 9: iOS sky
  (0xFFE4EAFF, 0xFF223E99, 0xFF1A2245, 0xFFAAB8FF), // 10: cobalt blue
  (0xFFEDE8FF, 0xFF462B99, 0xFF241D45, 0xFFC2B2FF), // 11: periwinkle indigo
  (0xFFF4E6FF, 0xFF642294, 0xFF311C42, 0xFFDAB0FF), // 12: soft violet
  (0xFFFAE5FC, 0xFF821C87, 0xFF391B3D, 0xFFEFACF5), // 13: orchid lilac
  (0xFFFEE5F2, 0xFF961554, 0xFF3B1A2C, 0xFFFFA8D4), // 14: flamingo pink
  (0xFFFFE4EC, 0xFF961B3F, 0xFF3C1A24, 0xFFFFAEC4), // 15: berry rose
];

CourseTint courseTint(int colorKey, Brightness brightness) {
  final (lightCard, lightInk, darkCard, darkInk) =
      _courseColors[colorKey.abs() % _courseColors.length];
  if (brightness == Brightness.dark) {
    return CourseTint(
      chip: Color(darkCard).withValues(alpha: 0.92),
      onChip: Color(darkInk),
      card: Color(darkCard),
      onCard: Color(darkInk),
    );
  }
  return CourseTint(
    chip: Color(lightCard).withValues(alpha: 0.72),
    onChip: Color(lightInk),
    card: Color(lightCard),
    onCard: Color(lightInk),
  );
}

int colorKeyForName(String name) {
  var hash = 0x811c9dc5;
  for (final code in name.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0x7FFFFFFF;
  }
  return hash;
}
