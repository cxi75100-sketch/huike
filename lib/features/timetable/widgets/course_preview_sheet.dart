import 'package:flutter/material.dart';

import '../../../core/glass/glass_button.dart';
import '../../../core/glass/glass_sheet.dart';
import '../../../core/glass/press_physics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/course_colors.dart';
import '../../../models/bell_schedule.dart';
import '../../../models/course.dart';
import '../../../services/calendar_exception_service.dart';
import '../../../services/course_time_service.dart';
import 'course_hero.dart';

/// 课程预览 Glass Sheet。
///
/// 点课程不再直接把用户带走：先看到完整信息（名称、节次、时间、地点、教师、
/// 周次、备注），再决定编辑或进入完整详情。
class CoursePreviewSheet extends StatelessWidget {
  const CoursePreviewSheet({
    super.key,
    required this.course,
    required this.schedule,
    required this.heroSource,
    required this.onEdit,
    required this.onDetails,
    required this.onClose,
  });

  final Course course;
  final BellSchedule schedule;
  final CourseHeroSourceContext heroSource;
  final VoidCallback onEdit;
  final VoidCallback onDetails;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = courseTint(course.colorKey, Theme.of(context).brightness);
    final range = const CourseTimeService().resolve(course, schedule);
    final today = heroSource == CourseHeroSourceContext.today;
    // Controls reuse the parent material; Today keeps the moving panel
    // filter-free rather than repeatedly sampling a changing backdrop.
    const buttonBlur = 0.0;

    final infoRows = <Widget>[
      _InfoLine(
        icon: Icons.calendar_today_outlined,
        text:
            '${CalendarExceptionService.weekdayName(course.weekday)} · ${_weeksLabel(course.weeks)}',
      ),
      if (course.classroom.isNotEmpty)
        _InfoLine(icon: Icons.place_outlined, text: course.classroom),
      if (course.teacher.isNotEmpty)
        _InfoLine(icon: Icons.person_outline_rounded, text: course.teacher),
      if (course.note.isNotEmpty)
        _InfoLine(icon: Icons.notes_rounded, text: course.note),
    ];

    return GlassSheetPanel(
      blurSigma: today ? 0 : 22,
      tint: tint.onChip.withValues(alpha: 0.4),
      onClose: onClose,
      closeLabel: '关闭课程预览',
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '课程预览',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: palette.inkTertiary,
                  ),
                ),
                GlassButton.icon(
                  icon: Icons.close_rounded,
                  tooltip: '关闭课程预览',
                  semanticLabel: '关闭课程预览',
                  onPressed: onClose,
                  size: 32,
                  iconSize: 18,
                  depth: 0.15,
                  // The enclosing Sheet already blurs the sampled background.
                  blurSigma: buttonBlur,
                ),
              ],
            ),
            const SizedBox(height: 6),
            CourseHero(
              tag: CourseHeroTag.forDetails(course, heroSource),
              child: CourseHeroSurface(course: course, range: range),
            ),
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surfaceAlt.withValues(alpha: dark ? 0.42 : 0.56),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.white.withValues(alpha: dark ? 0.14 : 0.78),
                  width: 0.75,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < infoRows.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 0.5,
                          indent: 36,
                          color: palette.hairline.withValues(alpha: 0.6),
                        ),
                      infoRows[i],
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    label: '完整详情',
                    semanticLabel: '${course.name} 的完整详情',
                    onPressed: onDetails,
                    shape: GlassButtonShape.square,
                    size: 46,
                    depth: 0.45,
                    blurSigma: buttonBlur,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GlassButton(
                    icon: Icons.edit_outlined,
                    label: '编辑',
                    semanticLabel: '编辑 ${course.name}',
                    onPressed: onEdit,
                    shape: GlassButtonShape.square,
                    size: 46,
                    iconSize: 17,
                    depth: 0.45,
                    blurSigma: buttonBlur,
                    tint: palette.accent.withValues(alpha: 0.16),
                    iconColor: palette.accent,
                    labelStyle: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.accent,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 同一节次的全部课程（三路以上冲突时从 `+N` 进来）。
class ConflictCoursesSheet extends StatelessWidget {
  const ConflictCoursesSheet({
    super.key,
    required this.courses,
    required this.schedule,
    required this.onSelected,
    required this.onClose,
  });

  final List<Course> courses;
  final BellSchedule schedule;
  final ValueChanged<Course> onSelected;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    return GlassSheetPanel(
      title: '同一节次的课程',
      subtitle: '共 ${courses.length} 门',
      onClose: onClose,
      closeLabel: '关闭冲突列表',
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: courses.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          thickness: 0.5,
          indent: 20,
          color: palette.hairline.withValues(alpha: 0.7),
        ),
        itemBuilder: (context, index) {
          final course = courses[index];
          final tint = courseTint(course.colorKey, brightness);
          final range = const CourseTimeService().resolve(course, schedule);
          return Semantics(
            container: true,
            button: true,
            label: '${course.name}，${sectionRangeLabel(course)}',
            onTap: () => onSelected(course),
            child: ExcludeSemantics(
              child: PressPhysics(
                onTap: () => onSelected(course),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: tint.onChip,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox(width: 10, height: 10),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.name,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${sectionRangeLabel(course)}'
                              '${range == null ? '' : ' · ${range.$1}–${range.$2}'}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: palette.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: palette.inkTertiary,
                      ),
                    ],
                  ),
                ),
                builder: (context, press, touch, child) => DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: palette.ink.withValues(
                      alpha: (dark ? 0.10 : 0.05) * press,
                    ),
                  ),
                  child: child,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: palette.surface.withValues(alpha: dark ? 0.6 : 0.9),
              borderRadius: BorderRadius.circular(7),
            ),
            child: SizedBox(
              width: 26,
              height: 26,
              child: Icon(icon, size: 15, color: palette.inkSecondary),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  color: palette.ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _weeksLabel(List<int> weeks) {
  if (weeks.isEmpty) return '周次未定';
  final sorted = {...weeks}.toList()..sort();
  final parts = <String>[];
  var start = sorted.first;
  var previous = start;
  for (final week in sorted.skip(1)) {
    if (week == previous + 1) {
      previous = week;
      continue;
    }
    parts.add(start == previous ? '$start' : '$start–$previous');
    start = previous = week;
  }
  parts.add(start == previous ? '$start' : '$start–$previous');
  return '第 ${parts.join('、')} 周';
}
