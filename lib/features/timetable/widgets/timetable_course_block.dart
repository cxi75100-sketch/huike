import 'package:flutter/material.dart';

import '../../../core/glass/press_physics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/course_colors.dart';
import '../../../models/bell_schedule.dart';
import '../../../models/course.dart';
import '../../../services/calendar_exception_service.dart';
import '../../../services/course_time_service.dart';
import '../models/course_block_layout.dart';
import '../models/timetable_layout.dart';
import '../services/weekly_location_formatter.dart';

/// 网格里的液态玻璃课程块（Ins / iOS 极简晶体质感）。
///
/// 采用无 BackdropFilter 的多层液态玻璃光学自绘（半透明晶体渐变 + 斜向镜面光洗
/// + 双角折射光边 + 顶部内倒角高光 + 跟随手指焦散光斑），兼顾高级透光质感与高刷流畅度。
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

  /// 同一时段还有别的课：块顶会有一条 `+N` 小签，文字让出它的高度。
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
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final tint = courseTint(widget.course.colorKey, brightness);
    final compact = widget.density == TimetableDensity.compact;
    final baseTypography = widget._conflicted
        ? widget.typography.withConflictBadge()
        : widget.typography;
    final typography = baseTypography.colored(
      ink: tint.onCard,
      secondary: tint.onCard.withValues(alpha: dark ? 0.86 : 0.82),
      tertiary: tint.onCard.withValues(alpha: dark ? 0.74 : 0.72),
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
    final radius = compact ? 12.0 : 15.0;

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
                              alpha: 0.34 * (1 - 0.35 * press),
                            )
                          : tint.onCard.withValues(
                              alpha: 0.11 * (1 - 0.35 * press),
                            ),
                      blurRadius: dark ? 12 : 10,
                      spreadRadius: -2,
                      offset: const Offset(0, 4),
                    ),
                    if (dark)
                      BoxShadow(
                        color: tint.onCard.withValues(
                          alpha: 0.08 + 0.08 * press,
                        ),
                        blurRadius: 14,
                        spreadRadius: -4,
                        offset: const Offset(0, 1),
                      ),
                  ],
                ),
                child: CustomPaint(
                  painter: _LiquidCourseCardPainter(
                    tint: tint,
                    dark: dark,
                    radius: radius,
                    press: press,
                    touch: touch,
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

/// Multi-layer translucent Liquid Glass tile painter (zero BackdropFilter cost).
class _LiquidCourseCardPainter extends CustomPainter {
  const _LiquidCourseCardPainter({
    required this.tint,
    required this.dark,
    required this.radius,
    required this.press,
    required this.touch,
  });

  final CourseTint tint;
  final bool dark;
  final double radius;
  final double press;
  final Alignment touch;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    canvas.save();
    canvas.clipRRect(rrect);

    // 1. Translucent smoked crystal (dark) / frosted pearl crystal (light) body
    final topColor = dark
        ? Color.lerp(tint.card, tint.onCard, 0.14)!
            .withValues(alpha: 0.62 + 0.08 * press)
        : Color.lerp(Colors.white, tint.card, 0.72)!
            .withValues(alpha: 0.84 + 0.06 * press);
    final midColor = dark
        ? tint.card.withValues(alpha: 0.48 + 0.08 * press)
        : tint.card.withValues(alpha: 0.72 + 0.06 * press);
    final bottomColor = dark
        ? Color.lerp(tint.card, Colors.black, 0.24)!
            .withValues(alpha: 0.56 + 0.08 * press)
        : Color.lerp(tint.card, tint.onCard, 0.06)!
            .withValues(alpha: 0.76 + 0.06 * press);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [topColor, midColor, bottomColor],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // 2. Diagonal liquid specular sheen wash from top-left light source
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.9, -1.0),
          end: const Alignment(0.45, 0.45),
          colors: dark
              ? [
                  Colors.white.withValues(alpha: 0.14 + 0.07 * press),
                  Colors.white.withValues(alpha: 0.03),
                  Colors.white.withValues(alpha: 0),
                ]
              : [
                  Colors.white.withValues(alpha: 0.62 + 0.14 * press),
                  Colors.white.withValues(alpha: 0.14),
                  Colors.white.withValues(alpha: 0),
                ],
          stops: const [0.0, 0.38, 1.0],
        ).createShader(rect),
    );

    // 3. Subtle luminous jewel aura at top edge (Ins / iOS glass signature)
    if (size.height >= 30) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, 3.0),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              tint.onCard.withValues(alpha: 0),
              tint.onCard.withValues(alpha: dark ? 0.36 : 0.24),
              tint.onCard.withValues(alpha: 0),
            ],
            stops: const [0.06, 0.5, 0.94],
          ).createShader(Rect.fromLTWH(0, 0, size.width, 3.0)),
      );
    }

    // 4. Interactive caustic touch glow following finger position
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
              Colors.white.withValues(alpha: (dark ? 0.22 : 0.45) * press),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    canvas.restore();

    // 5. Outer dual-corner specular rim (top-left bright catchlight + bottom-right caustic bounce)
    canvas.drawRRect(
      rrect.deflate(0.45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  Colors.white.withValues(alpha: 0.38 + 0.16 * press),
                  tint.onCard.withValues(alpha: 0.22 + 0.12 * press),
                  Colors.white.withValues(alpha: 0.05),
                  tint.onCard.withValues(alpha: 0.24 + 0.10 * press),
                ]
              : [
                  Colors.white.withValues(alpha: 0.96),
                  tint.onCard.withValues(alpha: 0.16 + 0.14 * press),
                  tint.onCard.withValues(alpha: 0.06),
                  Colors.white.withValues(alpha: 0.72),
                ],
          stops: const [0.0, 0.36, 0.70, 1.0],
        ).createShader(rect),
    );

    // 6. Inner top-left crystal bevel
    canvas.drawRRect(
      rrect.deflate(1.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: dark ? 0.14 + 0.06 * press : 0.65),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.42],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidCourseCardPainter old) =>
      old.tint.card != tint.card ||
      old.tint.onCard != tint.onCard ||
      old.dark != dark ||
      old.radius != radius ||
      old.press != press ||
      old.touch != touch;
}

/// Measure within the fixed block; reserve a line per field before wrapping.
class _BlockBody extends StatelessWidget {
  const _BlockBody({
    required this.content,
    required this.compact,
    this.conflictCount,
    this.onConflictTap,
  });

  final CourseBlockContent content;
  final bool compact;
  final int? conflictCount;
  final VoidCallback? onConflictTap;

  @override
  Widget build(BuildContext context) {
    final hPad = compact ? 2.0 : 8.0;
    return LayoutBuilder(
      builder: (context, bounds) {
        final scaler = MediaQuery.textScalerOf(context);
        final tight = bounds.maxHeight < 28;
        final top = conflictCount == null
            ? (tight ? 2.0 : (compact ? 5.0 : 7.0))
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
