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

/// 网格里的课程块。
///
/// iOS 极简马卡龙圆角卡片：克制内边距、按压响应边框与轻柔阴影。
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
      secondary: tint.onCard.withValues(alpha: 0.84),
      tertiary: tint.onCard.withValues(alpha: 0.76),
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
    final radius = compact ? 10.0 : 13.0;

    return Semantics(
      key: _sourceGeometryKey,
      button: true,
      label: _semanticsLabel(range),
      onTap: () => _handleTap(context),
      child: ExcludeSemantics(
        child: PressPhysics(
          onTap: () => _handleTap(context),
          child: _BlockBody(
            content: content,
            compact: compact,
            conflictCount: widget._conflicted ? widget.conflictCount : null,
            onConflictTap: widget.onConflictTap,
          ),
          builder: (context, press, touch, child) {
            return Transform.scale(
              scale: 1 - 0.024 * (reduced ? 0 : press),
              child: DecoratedBox(
                key: ValueKey('course-block-${widget.course.id}'),
                decoration: BoxDecoration(
                  color: tint.card,
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(
                    color: dark
                        ? tint.onCard.withValues(alpha: 0.18 + 0.12 * press)
                        : tint.onCard.withValues(alpha: 0.12 + 0.14 * press),
                    width: 0.75,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: dark
                          ? Colors.black.withValues(alpha: 0.24 * (1 - 0.35 * press))
                          : tint.onCard.withValues(alpha: 0.07 * (1 - 0.35 * press)),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: child ?? const SizedBox.shrink(),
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
    final hPad = compact ? 2.0 : 7.0;
    return LayoutBuilder(
      builder: (context, bounds) {
        final scaler = MediaQuery.textScalerOf(context);
        final tight = bounds.maxHeight < 28;
        final top = conflictCount == null
            ? (tight ? 1.5 : (compact ? 4.0 : 6.0))
            : 16.5;
        final bottom = tight ? 1.5 : 3.0;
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
                top: 2,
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
                color: palette.accentSoft.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: palette.accent.withValues(alpha: 0.32 + 0.3 * press),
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
