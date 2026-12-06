import 'package:flutter/material.dart';

/// Shared light crystal and dark obsidian palettes for the Liquid Glass system.
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.hairline,
    required this.hairlineStrong,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.danger,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color ink;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color hairline;
  final Color hairlineStrong;
  final Color accent;
  final Color onAccent;
  final Color accentSoft;
  final Color danger;

  static const light = AppPalette(
    background: Color(0xFFF5F6F9),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFE9EDF4),
    ink: Color(0xFF10131A),
    inkSecondary: Color(0xFF565D6D),
    inkTertiary: Color(0xFF878FA1),
    hairline: Color(0xFFDDE3EE),
    hairlineStrong: Color(0xFFC2CAD9),
    accent: Color(0xFF007AFF),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE3F0FF),
    danger: Color(0xFFFF3B30),
  );

  static const dark = AppPalette(
    background: Color(0xFF0B0D12),
    surface: Color(0xFF141822),
    surfaceAlt: Color(0xFF1E2330),
    ink: Color(0xFFF5F7FB),
    inkSecondary: Color(0xFFA2AAB9),
    inkTertiary: Color(0xFF6F7788),
    hairline: Color(0xFF282E3D),
    hairlineStrong: Color(0xFF3E465B),
    accent: Color(0xFF0A84FF),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFF132C4B),
    danger: Color(0xFFFF453A),
  );

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? ink,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? hairline,
    Color? hairlineStrong,
    Color? accent,
    Color? onAccent,
    Color? accentSoft,
    Color? danger,
  }) => AppPalette(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceAlt: surfaceAlt ?? this.surfaceAlt,
    ink: ink ?? this.ink,
    inkSecondary: inkSecondary ?? this.inkSecondary,
    inkTertiary: inkTertiary ?? this.inkTertiary,
    hairline: hairline ?? this.hairline,
    hairlineStrong: hairlineStrong ?? this.hairlineStrong,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    accentSoft: accentSoft ?? this.accentSoft,
    danger: danger ?? this.danger,
  );

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      inkTertiary: Color.lerp(inkTertiary, other.inkTertiary, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      hairlineStrong: Color.lerp(hairlineStrong, other.hairlineStrong, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}
