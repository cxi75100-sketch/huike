import 'package:flutter/material.dart';

import '../../../core/glass/press_physics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/course_colors.dart';
import '../../../core/theme/glass_style.dart';
import '../../../models/bell_schedule.dart';
import '../../../models/course.dart';
import '../../../services/calendar_exception_service.dart';
import '../../../services/course_time_service.dart';
import '../models/course_block_layout.dart';
import '../models/timetable_layout.dart';
import '../services/weekly_location_formatter.dart';

/// 网格里的液态玻璃课程块：
/// - 「琉璃」（[GlassStyle.liuli]）：纯晶透玻璃 + 弧面月牙反光 + 左上极光内折射 + 发光微光条；
/// - 「云雾」（[GlassStyle.yunwu]）：纯粹微染色液态玻璃渐变 + 1px 高光边，无多余装饰。
class TimetableCourseBlock extends StatefulWidget {
  const TimetableCourseBlock({
    super.key,
    required this.course,
    required this.schedule,
    required this.typography,
    required this.density,
    required this.displayWeekday,
    required this.onTap,
    this.onSourceTap,
    this.conflictCount = 0,
    this.onConflictTap,
  });

  final Course course;
  final BellSchedule schedule;
  final CourseBlockTypography typography;
  final TimetableDensity density;
  final int displayWeekday;

  final int conflictCount;
  final VoidCallback? onConflictTap;

  final VoidCallback onTap;
  final void Function(Rect, GlobalKey)? onSourceTap;

  bool get _conflicted => conflictCount > 0;

  @override
  State<TimetableCourseBlock> createState() => _TimetableCourseBlockState();
}

class _TimetableCourseBlockState extends State<TimetableCourseBlock> {
  final _sourceGeometryKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final style = GlassStyleScope.of(context);
    final isLiuli = style == GlassStyle.liuli;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final tint = courseTint(widget.course.colorKey, brightness);
    final compact = widget.density == TimetableDensity.compact;
    final baseTypography = widget._conflicted
        ? widget.typography.withConflictBadge()
        : widget.typography;

    final Color titleInk;
    final Color secondaryInk;
    final Color tertiaryInk;
    if (isLiuli) {
      titleInk = palette.ink;
      secondaryInk = palette.inkSecondary;
      tertiaryInk = palette.inkSecondary.withValues(alpha: dark ? 0.82 : 0.85);
    } else {
      titleInk = dark ? palette.ink : tint.onCard;
      secondaryInk = dark
          ? palette.inkSecondary
          : tint.onCard.withValues(alpha: 0.78);
      tertiaryInk = dark
          ? palette.inkSecondary.withValues(alpha: 0.80)
          : tint.onCard.withValues(alpha: 0.68);
    }

    final typography = baseTypography.colored(
      ink: titleInk,
      secondary: secondaryInk,
      tertiary: tertiaryInk,
    );
    final range = const CourseTimeService().resolve(
      widget.course,
      widget.schedule,
    );
    final content = typography.contentOf(
      name: widget.course.name,
      classroom: compactWeeklyLocation(widget.course.classroom),
      teacher: widget.course.teacher,
      range: null,
      stackedTime: compact,
    );
    final radius = compact ? 13.0 : 16.0;

    return Semantics(
      key: _sourceGeometryKey,
      button: true,
      label: _semanticsLabel(range),
      onTap: () => _handleTap(context),
      child: ExcludeSemantics(
        child: PressPhysics(
          trackTouch: true,
          onTap: () => _handleTap(context),
          child: _BlockBody(
            content: content,
            compact: compact,
            isLiuli: isLiuli,
            conflictCount: widget._conflicted ? widget.conflictCount : null,
            onConflictTap: widget.onConflictTap,
          ),
          builder: (context, press, touch, child) {
            return Transform.scale(
              scale: 1 - 0.026 * (reduced ? 0 : press),
              child: DecoratedBox(
                key: ValueKey('course-block-${widget.course.id}'),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: [
                    BoxShadow(
                      color: dark
                          ? Colors.black.withValues(
                              alpha: (isLiuli ? 0.48 : 0.36) * (1 - 0.35 * press),
                            )
                          : Colors.black.withValues(
                              alpha: (isLiuli ? 0.08 : 0.055) * (1 - 0.35 * press),
                            ),
                      blurRadius: isLiuli ? 16 : 11,
                      spreadRadius: -3,
                      offset: Offset(0, isLiuli ? 6 : 4),
                    ),
                  ],
                ),
                child: CustomPaint(
                  painter: _CourseGlassPainter(
                    tint: tint,
                    dark: dark,
                    style: style,
                    radius: radius,
                    press: press,
                    touch: touch,
                    showAccentPill: isLiuli && !widget._conflicted,
                  ),
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _handleTap(BuildContext context) {
    final render = context.findRenderObject();
    if (render is RenderBox && render.hasSize) {
      widget.onSourceTap?.call(
        render.localToGlobal(Offset.zero) & render.size,
        _sourceGeometryKey,
      );
    }
    widget.onTap();
  }

  String _semanticsLabel((String, String)? range) {
    final course = widget.course;
    final parts = <String>[
      course.name,
      CalendarExceptionService.weekdayName(widget.displayWeekday),
      sectionRangeLabel(course),
      if (range != null) '${range.$1}至${range.$2}',
      if (course.classroom.isNotEmpty) course.classroom,
      if (course.teacher.isNotEmpty) course.teacher,
    ];
    return parts.join('，');
  }
}

class _CourseGlassPainter extends CustomPainter {
  const _CourseGlassPainter({
    required this.tint,
    required this.dark,
    required this.style,
    required this.radius,
    required this.press,
    required this.touch,
    required this.showAccentPill,
  });

  final CourseTint tint;
  final bool dark;
  final GlassStyle style;
  final double radius;
  final double press;
  final Alignment touch;
  final bool showAccentPill;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final accent = tint.onCard;

    canvas.save();
    canvas.clipRRect(rrect);

    if (style == GlassStyle.liuli) {
      _paintLiuliBody(canvas, size, rect, accent);
    } else {
      _paintYunwuBody(canvas, rect);
    }

    // Interactive caustic touch glow following finger position
    if (press > 0.002) {
      final center = Alignment(
        touch.x.clamp(-1.0, 1.0),
        touch.y.clamp(-1.0, 1.0),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: center,
            radius: 0.95,
            colors: [
              Colors.white.withValues(alpha: (dark ? 0.22 : 0.46) * press),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    canvas.restore();

    // Crisp dual-corner specular glass rim
    canvas.drawRRect(
      rrect.deflate(0.45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = style == GlassStyle.liuli ? 0.95 : 0.85
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  Colors.white.withValues(
                    alpha: (style == GlassStyle.liuli ? 0.40 : 0.30) +
                        0.16 * press,
                  ),
                  (style == GlassStyle.liuli ? Colors.white : accent)
                      .withValues(alpha: 0.14 + 0.06 * press),
                  Colors.white.withValues(alpha: 0.04),
                  Colors.white.withValues(alpha: 0.18 + 0.08 * press),
                ]
              : [
                  Colors.white.withValues(alpha: 0.98),
                  Colors.white.withValues(alpha: 0.62),
                  Colors.black.withValues(alpha: 0.045),
                  Colors.white.withValues(alpha: 0.84),
                ],
          stops: const [0.0, 0.36, 0.70, 1.0],
        ).createShader(rect),
    );

    // Inner top-left crystal bevel
    canvas.drawRRect(
      rrect.deflate(1.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(
              alpha: dark
                  ? (style == GlassStyle.liuli ? 0.18 : 0.12) + 0.06 * press
                  : 0.76,
            ),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.42],
        ).createShader(rect),
    );
  }

  /// 「琉璃」：厚切弧面水晶 + 顶部月牙反光 + 左上极光内折射 + 发光宝石微条
  void _paintLiuliBody(Canvas canvas, Size size, Rect rect, Color accent) {
    // 1. Neutral thick crystal glass base
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.7, -1.0),
          end: const Alignment(0.7, 1.0),
          colors: dark
              ? [
                  const Color(0xFF232B3E)
                      .withValues(alpha: 0.66 + 0.08 * press),
                  const Color(0xFF141824)
                      .withValues(alpha: 0.46 + 0.08 * press),
                  const Color(0xFF1A2030)
                      .withValues(alpha: 0.58 + 0.08 * press),
                ]
              : [
                  Colors.white.withValues(alpha: 0.88 + 0.05 * press),
                  Colors.white.withValues(alpha: 0.56 + 0.06 * press),
                  Colors.white.withValues(alpha: 0.74 + 0.05 * press),
                ],
          stops: const [0.0, 0.50, 1.0],
        ).createShader(rect),
    );

    // 2. Rich internal top-left course-hue aurora bloom
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.82, -0.82),
          radius: 1.18,
          colors: [
            accent.withValues(alpha: (dark ? 0.40 : 0.28) + 0.08 * press),
            accent.withValues(alpha: dark ? 0.12 : 0.07),
            accent.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    // 3. Curved glass crescent top specular highlight
    final crescentRect = Rect.fromLTWH(
      -size.width * 0.15,
      -size.height * 0.24,
      size.width * 1.30,
      size.height * 0.54,
    );
    canvas.drawOval(
      crescentRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: (dark ? 0.18 : 0.76) + 0.06 * press),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(crescentRect),
    );

    // 4. Minimalist glowing jewel bar at top-left
    if (showAccentPill && size.height >= 36) {
      final pillRect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(6.5, 6.5, 14.0, 3.2),
        const Radius.circular(2.0),
      );
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = accent.withValues(alpha: dark ? 0.48 : 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawRRect(
        pillRect,
        Paint()..color = accent.withValues(alpha: dark ? 0.96 : 0.92),
      );
    }
  }

  /// 「云雾」：纯粹清透微染色液态玻璃（无多余圆点/光条/月牙）
  void _paintYunwuBody(Canvas canvas, Rect rect) {
    final topColor = dark
        ? Color.lerp(tint.onCard, const Color(0xFF141822), 0.72)!
            .withValues(alpha: 0.62 + 0.08 * press)
        : Colors.white.withValues(alpha: 0.88 + 0.05 * press);
    final bottomColor = dark
        ? Color.lerp(tint.card, const Color(0xFF11151E), 0.42)!
            .withValues(alpha: 0.48 + 0.08 * press)
        : tint.card.withValues(alpha: 0.72 + 0.06 * press);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.7, -1.0),
          end: const Alignment(0.7, 1.0),
          colors: [topColor, bottomColor],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _CourseGlassPainter old) =>
      old.tint.card != tint.card ||
      old.tint.onCard != tint.onCard ||
      old.dark != dark ||
      old.style != style ||
      old.radius != radius ||
      old.press != press ||
      old.touch != touch ||
      old.showAccentPill != showAccentPill;
}

/// Measure within the fixed block; reserve a line per field before wrapping.
class _BlockBody extends StatelessWidget {
  const _BlockBody({
    required this.content,
    required this.compact,
    required this.isLiuli,
    this.conflictCount,
    this.onConflictTap,
  });

  final CourseBlockContent content;
  final bool compact;
  final bool isLiuli;
  final int? conflictCount;
  final VoidCallback? onConflictTap;

  @override
  Widget build(BuildContext context) {
    final hPad = compact ? 2.0 : 8.0;
    return LayoutBuilder(
      builder: (context, bounds) {
        final scaler = MediaQuery.textScalerOf(context);
        final tight = bounds.maxHeight < 36;
        final top = conflictCount == null
            ? (tight
                  ? 2.0
                  : (isLiuli
                        ? (compact ? 12.5 : 14.0)
                        : (compact ? 5.5 : 7.5)))
            : 17.0;
        final bottom = tight ? 1.5 : 3.5;
        final available = (bounds.maxHeight - top - bottom).clamp(
          0.0,
          double.infinity,
        );
        final width = (bounds.maxWidth - hPad * 2).clamp(1.0, double.infinity);
        final counts = <int>[];
        final heights = <double>[];
        final desired = <int>[];
        final styles = <TextStyle>[];
        for (final line in content.lines) {
          final style = DefaultTextStyle.of(context).style.merge(line.style);
          styles.add(style);
          final painter = TextPainter(
            text: TextSpan(text: line.text, style: style),
            textDirection: Directionality.of(context),
            textScaler: scaler,
          )..layout(maxWidth: width);
          final rows = painter.computeLineMetrics();
          heights.add(
            rows.fold<double>(0, (h, row) => h > row.height ? h : row.height),
          );
          desired.add(rows.length);
          painter.dispose();
        }
        var used = 0.0;
        for (var i = 0; i < heights.length; i++) {
          final cost = heights[i] + (i == 0 ? 0 : content.gap);
          final fits =
              counts.every((count) => count > 0) && used + cost <= available;
          counts.add(fits ? 1 : 0);
          if (fits) used += cost;
        }
        for (final i in [
          if (counts.length > 1) 1,
          if (counts.length > 2) 2,
          if (counts.isNotEmpty) 0,
        ]) {
          final limit = i == 0 ? 4 : desired[i];
          while (counts[i] > 0 &&
              counts[i] < desired[i] &&
              counts[i] < limit &&
              used + heights[i] <= available) {
            counts[i]++;
            used += heights[i];
          }
        }
        return Stack(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, top, hPad, bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < counts.length; i++)
                    if (counts[i] > 0) ...[
                      if (i > 0) SizedBox(height: content.gap),
                      SizedBox(
                        height: heights[i] * counts[i],
                        child: Text(
                          content.lines[i].text,
                          style: styles[i],
                          maxLines: counts[i],
                          overflow: TextOverflow.fade,
                          softWrap: true,
                        ),
                      ),
                    ],
                ],
              ),
            ),
            if (conflictCount != null)
              Positioned(
                left: 4,
                right: 4,
                top: 2.5,
                height: 13,
                child: TimetableConflictIndicator(
                  count: conflictCount!,
                  onTap: onConflictTap ?? () {},
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 多路冲突时的 `+N` 入口：同一套按压物理，不是 InkWell。
class TimetableConflictIndicator extends StatefulWidget {
  const TimetableConflictIndicator({
    super.key,
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  State<TimetableConflictIndicator> createState() =>
      _TimetableConflictIndicatorState();
}

class _TimetableConflictIndicatorState
    extends State<TimetableConflictIndicator> {
  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: '还有 ${widget.count} 门冲突课程，点按查看',
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: PressPhysics(
          onTap: widget.onTap,
          builder: (context, press, touch, child) => Transform.scale(
            scale: 1 - 0.04 * (reduced ? 0 : press),
            child: DecoratedBox(
              key: const ValueKey('course-conflict-indicator'),
              decoration: BoxDecoration(
                color: palette.accentSoft.withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: palette.accent.withValues(alpha: 0.34 + 0.3 * press),
                ),
              ),
              child: Center(
                child: Text(
                  '+${widget.count}',
                  style: TextStyle(
                    fontSize: 9,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    color: palette.accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
