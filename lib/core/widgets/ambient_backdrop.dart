import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import '../theme/glass_style.dart';

/// LEVEL 0 环境底色。
///
/// - 「琉璃」（[GlassStyle.liuli]）：多层立体丝绸光瀑波浪，赋予液态玻璃丰富的折射纵深。
/// - 「云雾」（[GlassStyle.yunwu]）：单一柔和斜向丝褶光影，安静克制、无多余装饰。
class AmbientBackdrop extends StatelessWidget {
  const AmbientBackdrop({super.key, required this.child, this.accentBloom = 1});

  final Widget child;
  final double accentBloom;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final style = GlassStyleScope.of(context);
    return CustomPaint(
      painter: _AmbientPainter(
        palette: palette,
        dark: dark,
        bloom: accentBloom,
        style: style,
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
    required this.style,
  });

  final AppPalette palette;
  final bool dark;
  final double bloom;
  final GlassStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final background = palette.background;
    canvas.drawRect(rect, Paint()..color = background);
    if (size.width <= 0 || size.height <= 0) return;

    if (style == GlassStyle.liuli) {
      _paintLiuliSilkWaves(canvas, size, rect, background);
    } else {
      _paintYunwuSilkFold(canvas, size, rect, background);
    }
  }

  /// 「琉璃」：Apple 风格多层立体丝绸光瀑波浪（大尺度柔焦立体渐变，无杂乱细线）。
  void _paintLiuliSilkWaves(
    Canvas canvas,
    Size size,
    Rect rect,
    Color background,
  ) {
    final w = size.width;
    final h = size.height;

    // Deep tonal base sweep
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF090E1D), Color(0xFF0B0E18), Color(0xFF070912)]
              : const [Color(0xFFEEF5FF), Color(0xFFF6F2FF), Color(0xFFFFF4EE)],
        ).createShader(rect),
    );

    // Upper sweeping sculptural silk wave
    final upperWave = Path()
      ..moveTo(-w * 0.14, h * 0.22)
      ..cubicTo(w * 0.18, h * 0.05, w * 0.54, h * 0.34, w * 1.14, h * 0.14)
      ..lineTo(w * 1.14, h * 0.48)
      ..cubicTo(w * 0.62, h * 0.60, w * 0.26, h * 0.36, -w * 0.14, h * 0.52)
      ..close();

    canvas.drawPath(
      upperWave,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 42)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  const Color(0xFF3B82F6).withValues(alpha: 0.46 * bloom),
                  const Color(0xFF6366F1).withValues(alpha: 0.32 * bloom),
                  const Color(0xFF0EA5E9).withValues(alpha: 0.12 * bloom),
                ]
              : [
                  const Color(0xFF60A5FA).withValues(alpha: 0.40 * bloom),
                  const Color(0xFFA78BFA).withValues(alpha: 0.30 * bloom),
                  const Color(0xFFF472B6).withValues(alpha: 0.18 * bloom),
                ],
        ).createShader(rect),
    );

    // Lower sweeping sculptural silk wave
    final lowerWave = Path()
      ..moveTo(-w * 0.14, h * 0.66)
      ..cubicTo(w * 0.28, h * 0.48, w * 0.64, h * 0.78, w * 1.14, h * 0.58)
      ..lineTo(w * 1.14, h * 1.08)
      ..lineTo(-w * 0.14, h * 1.08)
      ..close();

    canvas.drawPath(
      lowerWave,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 46)
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: dark
              ? [
                  const Color(0xFFA855F7).withValues(alpha: 0.36 * bloom),
                  const Color(0xFF2563EB).withValues(alpha: 0.26 * bloom),
                  const Color(0xFF14B8A6).withValues(alpha: 0.18 * bloom),
                ]
              : [
                  const Color(0xFF38BDF8).withValues(alpha: 0.28 * bloom),
                  const Color(0xFFC084FC).withValues(alpha: 0.24 * bloom),
                  const Color(0xFFFDBA74).withValues(alpha: 0.36 * bloom),
                ],
        ).createShader(rect),
    );

    // Soft top-right luminous highlight bloom
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.75, -0.72),
          radius: 0.9,
          colors: [
            (dark ? const Color(0xFF60A5FA) : Colors.white).withValues(
              alpha: (dark ? 0.18 : 0.68) * bloom,
            ),
            background.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
  }

  /// 「云雾」：清透单道斜向丝绸光褶，克制静谧。
  void _paintYunwuSilkFold(
    Canvas canvas,
    Size size,
    Rect rect,
    Color background,
  ) {
    // Top-right soft ambient haze
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.78, -0.80),
          radius: 1.2,
          colors: [
            (dark ? const Color(0xFF26407A) : const Color(0xFFC2DFFF))
                .withValues(alpha: (dark ? 0.62 : 0.54) * bloom),
            background.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    // Bottom-left gentle counter haze
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.76, 0.84),
          radius: 1.1,
          colors: [
            (dark ? const Color(0xFF103242) : const Color(0xFFFFE5D8))
                .withValues(alpha: (dark ? 0.44 : 0.48) * bloom),
            background.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    // Single diagonal soft silk light fold
    canvas.save();
    canvas.translate(size.width * 0.5, size.height * 0.44);
    canvas.rotate(-18 * math.pi / 180);
    final foldRect = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * 1.4,
      height: size.height * 0.34,
    );
    canvas.drawOval(
      foldRect,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 48)
        ..color = (dark ? const Color(0xFF94B3FF) : Colors.white).withValues(
          alpha: (dark ? 0.11 : 0.72) * bloom,
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AmbientPainter old) =>
      old.palette != palette ||
      old.dark != dark ||
      old.bloom != bloom ||
      old.style != style;
}
