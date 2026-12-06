import 'package:flutter/material.dart';

import '../../../core/glass/glass_surface.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/course_colors.dart';
import '../../../models/bell_schedule.dart';
import '../../../models/course.dart';
import '../../../services/course_time_service.dart';
import 'course_hero.dart';

/// Content-sized Liquid Glass editorial course nodes on a soft fading time rail.
/// Minutes determine order, status and gap category, never card height or a
/// precise Y coordinate.
class TodayTimeline extends StatelessWidget {
  const TodayTimeline({
    super.key,
    required this.courses,
    required this.schedule,
    required this.now,
    required this.onCourseTap,
    this.showCurrentTime = true,
  });

  final List<Course> courses;
  final BellSchedule schedule;
  final DateTime now;
  final ValueChanged<Course> onCourseTap;
  final bool showCurrentTime;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final items = [for (final course in courses) _TimedCourse(course, schedule)]
      ..sort((a, b) {
        final time = (a.start ?? 1440).compareTo(b.start ?? 1440);
        if (time != 0) return time;
        final section = a.course.startSection.compareTo(b.course.startSection);
        return section != 0 ? section : a.course.id.compareTo(b.course.id);
      });
    final minute = now.hour * 60 + now.minute;
    final active = items.indexWhere((item) => item.contains(minute));
    // A single marker: prefer an ongoing course, otherwise the next known
    // start. Unknown times cannot be assigned a fabricated clock position.
    final next = items.indexWhere(
      (item) => item.start != null && minute < item.start!,
    );
    final known = items
        .where((item) => item.start != null && item.end != null)
        .toList();
    final hasMarker = showCurrentTime && known.isNotEmpty;
    final before = hasMarker && active < 0 && next == 0;
    final after =
        hasMarker && known.length == items.length && active < 0 && next < 0;

    if (items.isEmpty) {
      return Center(
        child: Text('今天没有课程', style: TextStyle(color: palette.inkSecondary)),
      );
    }
    return SingleChildScrollView(
      key: const ValueKey('today-timeline-scroll'),
      padding: const EdgeInsets.fromLTRB(10, 4, 14, 24),
      child: Stack(
        children: [
          Positioned(
            left: 55.25,
            top: 0,
            bottom: 0,
            width: 1.2,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    (dark ? Colors.white : palette.hairline).withValues(
                      alpha: 0,
                    ),
                    (dark ? Colors.white : palette.hairlineStrong).withValues(
                      alpha: dark ? 0.14 : 0.60,
                    ),
                    (dark ? Colors.white : palette.hairline).withValues(
                      alpha: 0,
                    ),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),
          Column(
            children: [
              if (before)
                _StatusNote(
                  label: '下一节还有${_duration(items[next].start! - minute)}',
                  location: 'before',
                ),
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  _Gap(
                    previous: items.take(i).fold<int?>(null, (end, item) {
                      if (item.end == null) return end;
                      return end == null || item.end! > end ? item.end : end;
                    }),
                    next: items[i].start,
                    remaining: hasMarker && active < 0 && next == i
                        ? items[i].start! - minute
                        : null,
                  ),
                _CourseNode(
                  item: items[i],
                  nowMinute: minute,
                  highlighted: hasMarker && active == i,
                  onTap: () => onCourseTap(items[i].course),
                ),
              ],
              if (after)
                const _StatusNote(
                  label: '今日课程已结束',
                  location: 'after',
                  completed: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

int? _minute(String value) {
  final parts = value.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null ||
      minute == null ||
      hour < 0 ||
      hour > 23 ||
      minute < 0 ||
      minute > 59) {
    return null;
  }
  return hour * 60 + minute;
}

class _TimedCourse {
  _TimedCourse(this.course, BellSchedule schedule) {
    range = const CourseTimeService().resolve(course, schedule);
    start = range == null ? null : _minute(range!.$1);
    end = range == null ? null : _minute(range!.$2);
    if (start == null || end == null || end! <= start!) {
      start = null;
      end = null;
    }
  }
  final Course course;
  late final (String, String)? range;
  int? start;
  int? end;
  bool contains(int minute) =>
      start != null && end != null && minute >= start! && minute < end!;
  bool isEnded(int minute) => end != null && minute >= end!;
  String status(int minute) => start == null
      ? '时间未定'
      : contains(minute)
      ? '进行中'
      : minute < start!
      ? '尚未开始'
      : '已结束';
}

class _Gap extends StatelessWidget {
  const _Gap({
    required this.previous,
    required this.next,
    required this.remaining,
  });
  final int? previous;
  final int? next;
  final int? remaining;

  @override
  Widget build(BuildContext context) {
    if (remaining != null) {
      return _StatusNote(
        label: '下一节还有${_duration(remaining!)}',
        location: 'between',
      );
    }
    final gap = previous == null || next == null ? 0 : next! - previous!;
    final height = gap <= 10
        ? 16.0
        : gap <= 60
        ? 24.0
        : 40.0;
    return SizedBox(height: height);
  }
}

String _duration(int minutes) => minutes < 60
    ? '$minutes分钟'
    : '${minutes ~/ 60}小时${minutes % 60 == 0 ? '' : '${minutes % 60}分钟'}';

class _StatusNote extends StatelessWidget {
  const _StatusNote({
    required this.label,
    required this.location,
    this.completed = false,
  });
  final String label;
  final String location;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      key: ValueKey('today-now-$location'),
      padding: const EdgeInsets.fromLTRB(66, 8, 0, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: completed
                ? palette.surface.withValues(alpha: dark ? 0.42 : 0.72)
                : palette.accentSoft.withValues(alpha: dark ? 0.78 : 0.86),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: completed
                  ? Colors.white.withValues(alpha: dark ? 0.14 : 0.75)
                  : palette.accent.withValues(alpha: dark ? 0.34 : 0.24),
              width: 0.75,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (completed)
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 14,
                    color: palette.inkSecondary,
                  )
                else
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.accent,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: palette.accent.withValues(alpha: 0.5),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: const SizedBox(width: 6, height: 6),
                  ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.3,
                    fontWeight: completed ? FontWeight.w500 : FontWeight.w600,
                    color: completed ? palette.inkSecondary : palette.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CourseNode extends StatelessWidget {
  const _CourseNode({
    required this.item,
    required this.nowMinute,
    required this.highlighted,
    required this.onTap,
  });
  final _TimedCourse item;
  final int nowMinute;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final course = item.course;
    final tint = courseTint(course.colorKey, brightness);
    final ended = !highlighted && item.isEnded(nowMinute);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 66,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 48,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        item.start == null ? '待定' : item.range!.$1,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: highlighted
                              ? palette.accent
                              : ended
                              ? palette.inkSecondary
                              : palette.ink,
                        ),
                      ),
                      if (item.end != null)
                        Text(
                          item.range!.$2,
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.2,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: palette.inkTertiary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 1),
                SizedBox(
                  width: 14,
                  height: 14,
                  child: Center(
                    child: _TimelineNodeDot(
                      highlighted: highlighted,
                      ended: ended,
                      accent: palette.accent,
                      ringColor: tint.onCard,
                      surface: palette.surface,
                      muted: palette.inkTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ConstrainedBox(
            key: ValueKey('today-course-${course.id}'),
            constraints: const BoxConstraints(minHeight: 134 * 0.75),
            child: CourseHero(
              tag: CourseHeroTag.forDetails(
                course,
                CourseHeroSourceContext.today,
              ),
              child: GlassSurface(
                interactive: true,
                onTap: onTap,
                semanticLabel: [
                  course.name,
                  if (item.range != null) '${item.range!.$1}至${item.range!.$2}',
                  sectionRangeLabel(course),
                  item.status(nowMinute),
                  course.classroom,
                  course.teacher,
                  '第 ${course.weeks.join('、')} 周',
                  course.note,
                ].where((value) => value.isNotEmpty).join('，'),
                intensity: highlighted
                    ? GlassIntensity.prominent
                    : GlassIntensity.regular,
                blurSigma: 0,
                tint: dark ? tint.onCard : tint.card,
                radius: 22,
                depth: highlighted ? 1.35 : 0.85,
                padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Signature Ins / iOS vertical glowing jewel pill
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                tint.onCard.withValues(
                                  alpha: dark ? 0.95 : 0.85,
                                ),
                                tint.onCard.withValues(
                                  alpha: dark ? 0.45 : 0.35,
                                ),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: tint.onCard.withValues(
                                  alpha: dark ? 0.42 : 0.22,
                                ),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: const SizedBox(width: 3.5),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    course.name,
                                    style: TextStyle(
                                      fontSize: 16,
                                      height: 1.2,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                      color: palette.ink,
                                    ),
                                  ),
                                  if (highlighted)
                                    DecoratedBox(
                                      key: ValueKey(
                                        'today-now-course-${course.id}',
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color.lerp(
                                              palette.accent,
                                              Colors.white,
                                              0.14,
                                            )!,
                                            palette.accent,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.32,
                                          ),
                                          width: 0.6,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: palette.accent.withValues(
                                              alpha: 0.36,
                                            ),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8.5,
                                          vertical: 3,
                                        ),
                                        child: Text(
                                          '进行中 · ${item.range!.$2}结束',
                                          style: TextStyle(
                                            fontSize: 11,
                                            height: 1.2,
                                            color: palette.onAccent,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 3),
                            Wrap(
                              spacing: 8,
                              runSpacing: 2,
                              children: [
                                Text(
                                  item.range == null
                                      ? '时间未定'
                                      : '${item.range!.$1} - ${item.range!.$2}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.25,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: tint.onCard,
                                  ),
                                ),
                                _Info(
                                  sectionRangeLabel(course),
                                  color: palette.inkSecondary,
                                ),
                                if (!highlighted)
                                  _Info(
                                    item.status(nowMinute),
                                    color: palette.inkTertiary,
                                  ),
                              ],
                            ),
                            if (course.classroom.isNotEmpty ||
                                course.teacher.isNotEmpty)
                              Wrap(
                                spacing: 10,
                                runSpacing: 2,
                                children: [
                                  if (course.classroom.isNotEmpty)
                                    _IconInfo(
                                      icon: Icons.place_outlined,
                                      text: course.classroom,
                                      color: palette.inkSecondary,
                                    ),
                                  if (course.teacher.isNotEmpty)
                                    _IconInfo(
                                      icon: Icons.person_outline_rounded,
                                      text: course.teacher,
                                      color: palette.inkSecondary,
                                    ),
                                ],
                              ),
                            _Info(
                              '第 ${course.weeks.join('、')} 周',
                              color: palette.inkTertiary,
                            ),
                            if (course.note.isNotEmpty)
                              _Info(course.note, color: palette.inkTertiary),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimelineNodeDot extends StatelessWidget {
  const _TimelineNodeDot({
    required this.highlighted,
    required this.ended,
    required this.accent,
    required this.ringColor,
    required this.surface,
    required this.muted,
  });

  final bool highlighted;
  final bool ended;
  final Color accent;
  final Color ringColor;
  final Color surface;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    if (highlighted) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.24),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 8),
          ],
        ),
        child: SizedBox(
          width: 14,
          height: 14,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              child: const SizedBox(width: 7, height: 7),
            ),
          ),
        ),
      );
    }
    if (ended) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: muted.withValues(alpha: 0.42),
          shape: BoxShape.circle,
        ),
        child: const SizedBox(width: 6, height: 6),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        shape: BoxShape.circle,
        border: Border.all(color: ringColor, width: 1.6),
        boxShadow: [
          BoxShadow(color: ringColor.withValues(alpha: 0.28), blurRadius: 5),
        ],
      ),
      child: const SizedBox(width: 8.5, height: 8.5),
    );
  }
}

class _IconInfo extends StatelessWidget {
  const _IconInfo({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: color),
        const SizedBox(width: 3),
        Flexible(child: _Info(text, color: color)),
      ],
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.text, {required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: 12, height: 1.25, color: color));
}
