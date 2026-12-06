import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/app_theme.dart';

/// LEVEL 0 环境底色。
///
/// Sculptural Liquid Glass canvas: deep ambient orbs paired with subtle curved
/// specular light ribbons so every translucent glass surface has real light
/// contours to refract.
class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({super.key, required this.child, this.accentBloom = 1});

  final Widget child;
  final double accentBloom;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      painter: _AmbientPainter(
        palette: palette,
        dark: dark,
        bloom: accentBloom,
      ),
      child: child,
    );
  }
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter({
    required this.palette,
    required this.dark,
    required this.bloom,
  });

  final AppPalette palette;
  final bool dark;
  final double bloom;

  static const _azureLight = Color(0xFFC7E0FF);
  static const _lavenderLight = Color(0xFFDFD6FF);
  static const _seafoamLight = Color(0xFFD2F1EE);
  static const _peachLight = Color(0xFFFFE5DB);
  static const _ribbonLight = Color(0xFF9AC2FF);

  static const _sapphireDark = Color(0xFF152D57);
  static const _indigoDark = Color(0xFF2B2258);
  static const _oceanDark = Color(0xFF10313D);
  static const _plumDark = Color(0xFF1C2645);
  static const _ribbonDark = Color(0xFF7FA6FF);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final background = palette.background;

    canvas.drawRect(rect, Paint()..color = background);

    // Top-left cool sapphire / azure orb
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.88, -0.84),
          radius: 1.22,
          colors: [
            (dark ? _sapphireDark : _azureLight).withValues(
              alpha: dark ? 0.88 : 0.66,
            ),
            background.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    // Top-right violet-indigo + accent bloom
    final accent = palette.accent;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.92, -0.68),
          radius: 1.12,
          colors: [
            (dark ? _indigoDark : _lavenderLight).withValues(
              alpha: (dark ? 0.72 : 0.60) * bloom,
            ),
            accent.withValues(alpha: (dark ? 0.11 : 0.05) * bloom),
            background.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    // Mid-left seafoam / deep ocean orb
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.96, 0.30),
          radius: 0.96,
          colors: [
            (dark ? _oceanDark : _seafoamLight).withValues(
              alpha: dark ? 0.48 : 0.38,
            ),
            background.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    // Bottom-right twilight plum / pearl glow
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.84, 0.86),
          radius: 1.16,
          colors: [
            (dark ? _plumDark : _peachLight).withValues(
              alpha: dark ? 0.66 : 0.56,
            ),
            background.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    // Sculptural refractive light ribbons behind the glass plane.
    _paintRefractiveRibbons(canvas, size, rect);
  }

  void _paintRefractiveRibbons(Canvas canvas, Size size, Rect rect) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final ribbonTint = dark ? _ribbonDark : _ribbonLight;

    // 1. Upper-left sweeping glass halo arc
    final arcPath = Path()
      ..moveTo(-w * 0.12, h * 0.08)
      ..cubicTo(w * 0.24, h * 0.14, w * 0.28, h * 0.36, -w * 0.08, h * 0.44);

    canvas.drawPath(
      arcPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 28
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24)
        ..color = ribbonTint.withValues(alpha: (dark ? 0.16 : 0.18) * bloom),
    );
    canvas.drawPath(
      arcPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomLeft,
          colors: [
            Colors.white.withValues(alpha: 0),
            (dark ? Colors.white : ribbonTint).withValues(
              alpha: (dark ? 0.24 : 0.32) * bloom,
            ),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    // 2. Lower diagonal liquid specular ribbon
    final lowerRibbon = Path()
      ..moveTo(-w * 0.06, h * 0.96)
      ..quadraticBezierTo(w * 0.48, h * 0.72, w * 1.08, h * 0.60);

    canvas.drawPath(
      lowerRibbon,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 34
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28)
        ..color = ribbonTint.withValues(alpha: (dark ? 0.18 : 0.16) * bloom),
    );
    canvas.drawPath(
      lowerRibbon,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.white.withValues(alpha: 0),
            (dark ? Colors.white : ribbonTint).withValues(
              alpha: (dark ? 0.22 : 0.28) * bloom,
            ),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.05, 0.55, 0.98],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _AmbientPainter old) =>
      old.palette != palette || old.dark != dark || old.bloom != bloom;
}
