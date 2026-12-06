import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import 'press_physics.dart';
import 'glass_metrics.dart';

/// 玻璃强度：决定材质底色不透明度与默认模糊半径。
enum GlassIntensity { subtle, regular, prominent }

/// 动态液态玻璃表面：整页唯一允许使用 BackdropFilter 的载体。
class GlassSurface extends StatefulWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = GlassMetrics.controlRadius,
    this.borderRadius,
    this.intensity = GlassIntensity.regular,
    this.blurSigma,
    this.tint,
    this.auroraColor,
    this.solidColor,
    this.interactive = false,
    this.onTap,
    this.onLongPress,
    this.pressDriver,
    this.touchDriver,
    this.padding = EdgeInsets.zero,
    this.surfaceScale = GlassMetrics.pressScale,
    this.childPressScale = 1,
    this.depth = 1,
    this.showEdge = true,
    this.semanticLabel,
    this.tooltip,
  });

  final Widget child;
  final double radius;

  /// 非对称圆角（例如只让顶部两个角圆起来）；给了就优先于 [radius]。
  final BorderRadius? borderRadius;

  final GlassIntensity intensity;
  final double? blurSigma;

  /// 可选课程色 / 强调色染色，仍然保持极低不透明度。
  final Color? tint;

  /// Optional corner aurora bloom inside pure neutral crystal glass (Scheme A+C).
  final Color? auroraColor;

  /// Optional opaque card fill. Glass chrome keeps its default material.
  final Color? solidColor;

  final bool interactive;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// 外部按压进度（0 空闲 → 1 完全按下）。
  final ValueListenable<double>? pressDriver;

  /// 外部触摸高光位置。
  final ValueListenable<Alignment>? touchDriver;

  final EdgeInsets padding;

  /// 按下时表面整体压缩比例。
  final double surfaceScale;

  /// 按下时内容（图标/文字）压缩到该比例，1 表示内容不缩放。
  final double childPressScale;

  /// 投影强度倍率（浮得越高越大）。
  final double depth;

  final bool showEdge;
  final String? semanticLabel;
  final String? tooltip;

  /// 空闲时高光停在的位置：左上一点，像自然光。
  static const restHighlight = Alignment(-0.55, -0.75);

  /// 实际生效的圆角。
  BorderRadius get effectiveRadius =>
      borderRadius ?? BorderRadius.circular(radius);

  static double sigmaOf(GlassIntensity intensity) => switch (intensity) {
    GlassIntensity.subtle => GlassMetrics.subtleBlur,
    GlassIntensity.regular => GlassMetrics.regularBlur,
    GlassIntensity.prominent => GlassMetrics.prominentBlur,
  };

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface> {
  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sigma = widget.blurSigma ?? GlassSurface.sigmaOf(widget.intensity);
    final depth = widget.depth;
    final borderRadius = widget.effectiveRadius;

    Widget surface = PressPhysics(
      enabled: widget.interactive,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      pressDriver: widget.pressDriver,
      touchDriver: widget.touchDriver,
      trackTouch: true,
      restTouch: GlassSurface.restHighlight,
      child: widget.child,
      builder: (context, press, touch, child) {
        return Transform.scale(
          scale: 1 - widget.surfaceScale * (_reduceMotion ? 0 : press),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              boxShadow: depth <= 0
                  ? null
                  : [
                      // Contact shadow for crisp edge grounding
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha:
                              (dark ? 0.28 : 0.035) * depth * (1 - 0.35 * press),
                        ),
                        blurRadius: 5 * depth,
                        offset: Offset(0, 1.5 * depth),
                      ),
                      // Deep floating ambient elevation
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha:
                              (dark ? 0.44 : 0.07) * depth * (1 - 0.4 * press),
                        ),
                        blurRadius: 26 * depth * (1 - 0.28 * press),
                        spreadRadius: -4,
                        offset: Offset(0, 10 * depth * (1 - 0.35 * press)),
                      ),
                    ],
            ),
            child: ClipRRect(
              borderRadius: borderRadius,
              child: _maybeBlur(
                sigma: sigma,
                child: CustomPaint(
                  painter: _GlassSurfacePainter(
                    palette: palette,
                    dark: dark,
                    borderRadius: borderRadius,
                    intensity: widget.intensity,
                    tint: widget.tint,
                    auroraColor: widget.auroraColor,
                    solidColor: widget.solidColor,
                    press: press,
                    highlight: touch,
                    showEdge: widget.showEdge,
                  ),
                  child: Transform.scale(
                    scale:
                        1 -
                        (1 - widget.childPressScale) *
                            (_reduceMotion ? 0 : press),
                    child: RepaintBoundary(
                      child: Padding(padding: widget.padding, child: child),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    surface = RepaintBoundary(child: surface);

    final label = widget.semanticLabel;
    if (label != null) {
      surface = Semantics(
        container: true,
        label: label,
        button: widget.onTap != null,
        child: surface,
      );
    }
    final tooltip = widget.tooltip;
    if (tooltip != null) {
      surface = Tooltip(message: tooltip, child: surface);
    }
    return surface;
  }

  /// 模糊为 0 时干脆不建滤镜层：模糊只花在真正需要折射的地方。
  Widget _maybeBlur({required double sigma, required Widget child}) {
    if (sigma <= 0) return child;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
      child: child,
    );
  }
}

class _GlassSurfacePainter extends CustomPainter {
  const _GlassSurfacePainter({
    required this.palette,
    required this.dark,
    required this.borderRadius,
    required this.intensity,
    required this.tint,
    required this.auroraColor,
    required this.solidColor,
    required this.press,
    required this.highlight,
    required this.showEdge,
  });

  final AppPalette palette;
  final bool dark;
  final BorderRadius borderRadius;
  final GlassIntensity intensity;
  final Color? tint;
  final Color? auroraColor;
  final Color? solidColor;
  final double press;
  final Alignment highlight;
  final bool showEdge;

  double get _fillAlpha => switch (intensity) {
    GlassIntensity.subtle => dark ? 0.34 : 0.56,
    GlassIntensity.regular => dark ? 0.44 : 0.68,
    GlassIntensity.prominent => dark ? 0.60 : 0.80,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndCorners(
      rect,
      topLeft: borderRadius.topLeft,
      topRight: borderRadius.topRight,
      bottomLeft: borderRadius.bottomLeft,
      bottomRight: borderRadius.bottomRight,
    );
    if (solidColor != null) {
      canvas.drawRRect(rrect, Paint()..color = solidColor!);
      if (showEdge) {
        canvas.drawRRect(
          rrect.deflate(0.4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [
                      Colors.white.withValues(alpha: 0.22 + 0.08 * press),
                      Colors.white.withValues(alpha: 0.06),
                      Colors.white.withValues(alpha: 0.12),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.85),
                      Colors.white.withValues(alpha: 0.28),
                      Colors.black.withValues(alpha: 0.05),
                    ],
              stops: const [0.0, 0.52, 1.0],
            ).createShader(rect),
        );
      }
      return;
    }

    final base = (tint == null || auroraColor != null)
        ? palette.surface
        : Color.alphaBlend(
            tint!.withValues(alpha: dark ? 0.20 : 0.10),
            palette.surface,
          );

    canvas.save();
    canvas.clipRRect(rrect);

    // 1. Pure neutral crystal / smoked obsidian translucent body
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            base.withValues(
              alpha: (_fillAlpha + (dark ? 0.06 : 0.10)).clamp(0.0, 1.0),
            ),
            base.withValues(
              alpha: (_fillAlpha - (dark ? 0.06 : 0.08)).clamp(0.0, 1.0),
            ),
            base.withValues(
              alpha: (_fillAlpha + (dark ? 0.02 : 0.02)).clamp(0.0, 1.0),
            ),
          ],
          stops: const [0.0, 0.56, 1.0],
        ).createShader(rect),
    );

    // 1b. Optional soft internal top-left aurora glow (Scheme A+C)
    if (auroraColor != null) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.82, -0.82),
            radius: 1.05,
            colors: [
              auroraColor!.withValues(
                alpha: (dark ? 0.24 : 0.20) + 0.06 * press,
              ),
              auroraColor!.withValues(alpha: dark ? 0.07 : 0.05),
              auroraColor!.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.48, 1.0],
          ).createShader(rect),
      );
    }

    // 2. Diagonal liquid specular sheen from top-left catchlight
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.85, -1.0),
          end: const Alignment(0.35, 0.55),
          colors: dark
              ? [
                  Colors.white.withValues(alpha: 0.12 + 0.06 * press),
                  Colors.white.withValues(alpha: 0.03 + 0.02 * press),
                  Colors.white.withValues(alpha: 0),
                ]
              : [
                  Colors.white.withValues(alpha: 0.52 + 0.14 * press),
                  Colors.white.withValues(alpha: 0.12 + 0.04 * press),
                  Colors.white.withValues(alpha: 0),
                ],
          stops: const [0.0, 0.36, 1.0],
        ).createShader(rect),
    );

    // 3. Interactive caustic touch glow following finger position
    if (press > 0.002) {
      final center = Alignment(
        highlight.x.clamp(-1.0, 1.0),
        highlight.y.clamp(-1.0, 1.0),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: center,
            radius: 0.92,
            colors: dark
                ? [
                    Colors.white.withValues(alpha: 0.16 * press),
                    Colors.white.withValues(alpha: 0.04 * press),
                    Colors.white.withValues(alpha: 0),
                  ]
                : [
                    palette.accent.withValues(alpha: 0.10 * press),
                    Colors.white.withValues(alpha: 0.14 * press),
                    palette.accent.withValues(alpha: 0),
                  ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(rect),
      );
    }

    canvas.restore();

    if (!showEdge) return;

    // 4. Outer dual-corner specular rim (top-left bright catchlight + bottom-right caustic bounce)
    canvas.drawRRect(
      rrect.deflate(0.45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = GlassMetrics.edgeWidth
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  Colors.white.withValues(alpha: 0.36 + 0.14 * press),
                  Colors.white.withValues(alpha: 0.10 + 0.04 * press),
                  Colors.white.withValues(alpha: 0.03),
                  Colors.white.withValues(alpha: 0.15 + 0.06 * press),
                ]
              : [
                  Colors.white.withValues(alpha: 0.98),
                  palette.hairline.withValues(alpha: 0.42),
                  Colors.black.withValues(alpha: 0.04),
                  Colors.white.withValues(alpha: 0.65),
                ],
          stops: const [0.0, 0.38, 0.72, 1.0],
        ).createShader(rect),
    );

    // 5. Inner top-left glass bevel for physical crystal thickness
    canvas.drawRRect(
      rrect.deflate(1.25),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.13 + 0.05 * press : 0.68),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.42],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _GlassSurfacePainter old) =>
      old.palette != palette ||
      old.dark != dark ||
      old.borderRadius != borderRadius ||
      old.intensity != intensity ||
      old.tint != tint ||
      old.auroraColor != auroraColor ||
      old.solidColor != solidColor ||
      old.press != press ||
      old.highlight != highlight ||
      old.showEdge != showEdge;
}
