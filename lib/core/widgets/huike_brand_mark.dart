import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// 汇课品牌矢量标志：6 枚错落圆角玻璃课表方块，与 Android/iOS 原生图标保持同一几何。
class HuikeBrandMark extends StatelessWidget {
  const HuikeBrandMark({
    super.key,
    this.size = 116,
    this.dark = false,
    this.expand = 0,
  });

  final double size;
  final bool dark;
  final double expand;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _HuikeBrandMarkPainter(
        dark: dark,
        expand: expand.clamp(0.0, 1.0),
      ),
    );
  }
}

class _TileSpec {
  const _TileSpec({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.lightTop,
    required this.lightBottom,
    required this.lightStroke,
    required this.darkTop,
    required this.darkBottom,
    required this.darkStroke,
    this.isHero = false,
  });

  final double x;
  final double y;
  final double w;
  final double h;
  final Color lightTop;
  final Color lightBottom;
  final Color lightStroke;
  final Color darkTop;
  final Color darkBottom;
  final Color darkStroke;
  final bool isHero;
}

class _HuikeBrandMarkPainter extends CustomPainter {
  const _HuikeBrandMarkPainter({required this.dark, required this.expand});

  final bool dark;
  final double expand;

  static const _gapX = 0.085;
  static const _colW = (1.0 - 2.0 * _gapX) / 3.0;
  static const _radiusRatio = 0.105;

  static const List<_TileSpec> _tiles = [
    // 左上 · 高亮「今日」iOS 蓝主块
    _TileSpec(
      x: 0.0,
      y: 0.0,
      w: _colW,
      h: 0.565,
      lightTop: Color(0xFF2596FF),
      lightBottom: Color(0xFF0066EC),
      lightStroke: Color(0x66FFFFFF),
      darkTop: Color(0xFF38A1FF),
      darkBottom: Color(0xFF0A74F0),
      darkStroke: Color(0x7A9ED3FF),
      isHero: true,
    ),
    // 左下 · 冰白毛玻璃块
    _TileSpec(
      x: 0.0,
      y: 0.650,
      w: _colW,
      h: 0.350,
      lightTop: Color(0xFFD6E9FF),
      lightBottom: Color(0xFFC3DFFF),
      lightStroke: Color(0xB3E8F3FF),
      darkTop: Color(0xFF1E3454),
      darkBottom: Color(0xFF172A45),
      darkStroke: Color(0x595B8ED9),
    ),
    // 中上 · 冰白毛玻璃块
    _TileSpec(
      x: _colW + _gapX,
      y: 0.0,
      w: _colW,
      h: 0.315,
      lightTop: Color(0xFFE2F0FF),
      lightBottom: Color(0xFFCEE5FF),
      lightStroke: Color(0xB8EDF6FF),
      darkTop: Color(0xFF223A5C),
      darkBottom: Color(0xFF1A2E4B),
      darkStroke: Color(0x5E6396DE),
    ),
    // 中下 · 清透天蓝玻璃块
    _TileSpec(
      x: _colW + _gapX,
      y: 0.400,
      w: _colW,
      h: 0.600,
      lightTop: Color(0xFFBDDDFF),
      lightBottom: Color(0xFFA1CEFF),
      lightStroke: Color(0x99DCEEFF),
      darkTop: Color(0xFF183B61),
      darkBottom: Color(0xFF122E4D),
      darkStroke: Color(0x664DA2FF),
    ),
    // 右上 · 柔薰衣草玻璃块
    _TileSpec(
      x: 2.0 * (_colW + _gapX),
      y: 0.0,
      w: _colW,
      h: 0.440,
      lightTop: Color(0xFFDFE0FF),
      lightBottom: Color(0xFFCECEFF),
      lightStroke: Color(0xA8EBEAFF),
      darkTop: Color(0xFF292652),
      darkBottom: Color(0xFF1E1C40),
      darkStroke: Color(0x5C7B76D9),
    ),
    // 右下 · 冰薄荷玻璃块
    _TileSpec(
      x: 2.0 * (_colW + _gapX),
      y: 0.525,
      w: _colW,
      h: 0.475,
      lightTop: Color(0xFFCBEFE9),
      lightBottom: Color(0xFFB3E6DE),
      lightStroke: Color(0xA8E6FAF7),
      darkTop: Color(0xFF173B40),
      darkBottom: Color(0xFF112D32),
      darkStroke: Color(0x5950A8A3),
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final dxBase = (size.width - s) / 2.0;
    final dyBase = (size.height - s) / 2.0;
    final tileScale = 1.0 + 0.08 * expand;
    final radius = _radiusRatio * s * tileScale;
    final strokeW = lerpDouble(1.0, 1.35, (s / 116.0).clamp(0.5, 1.5))!;

    for (final tile in _tiles) {
      final centerNormX = tile.x + tile.w * 0.5;
      final centerNormY = tile.y + tile.h * 0.5;
      final radialDx = (centerNormX - 0.5) * 0.42 * s * expand;
      final radialDy = (centerNormY - 0.5) * 0.42 * s * expand;

      final cx = dxBase + centerNormX * s + radialDx;
      final cy = dyBase + centerNormY * s + radialDy;
      final tw = tile.w * s * tileScale;
      final th = tile.h * s * tileScale;

      final rect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: tw,
        height: th,
      );
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

      // 柔和微投影
      final shadowColor = dark
          ? (tile.isHero
              ? const Color(0x380054C8)
              : const Color(0x2E000000))
          : (tile.isHero
              ? const Color(0x24004CA8)
              : const Color(0x12103568));
      final shadowPaint = Paint()
        ..color = shadowColor
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.018);
      canvas.drawRRect(rrect.shift(Offset(0, s * 0.015)), shadowPaint);

      final topColor = dark ? tile.darkTop : tile.lightTop;
      final bottomColor = dark ? tile.darkBottom : tile.lightBottom;
      final strokeColor = dark ? tile.darkStroke : tile.lightStroke;

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: const Alignment(-0.1, 1.0),
          colors: [topColor, bottomColor],
        ).createShader(rect);
      canvas.drawRRect(rrect, fillPaint);

      final borderPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..color = strokeColor;
      canvas.drawRRect(rrect, borderPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _HuikeBrandMarkPainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.expand != expand;
}
