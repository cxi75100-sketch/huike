import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/glass/glass_button.dart';
import '../../../core/glass/glass_dialog.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/course_colors.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../../../models/bell_schedule.dart';
import '../../../models/course.dart';
import '../../../services/course_time_service.dart';
import '../../../services/section_count_resolver.dart';
import '../../import/services/course_repository.dart';
import '../providers/timetable_providers.dart';
import '../widgets/course_hero.dart';

class CourseDetailPage extends ConsumerWidget {
  const CourseDetailPage({
    super.key,
    required this.courseId,
    this.heroSource = CourseHeroSourceContext.weeklyTimetable,
    this.revealMetadata = true,
  });

  final String courseId;
  final CourseHeroSourceContext heroSource;
  final bool revealMetadata;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final courseAsync = ref.watch(courseByIdProvider(courseId));
    final course = courseAsync.value;
    final bell = ref.watch(bellForActiveSchoolProvider);
    // Detail cards sit over a smooth ambient backdrop; skipping per-card
    // BackdropFilter eliminates GPU blur-stacking jank during the Hero flight
    // from Weekly Preview -> CourseDetailPage while keeping full glass optics.
    const blur = 0.0;

    if (courseAsync.isLoading && !courseAsync.hasValue) {
      return const AmbientBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (courseAsync.hasError) {
      return AmbientBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(),
          body: const Center(child: Text('课程加载失败，请稍后重试')),
        ),
      );
    }

    if (course == null) {
      return AmbientBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(),
          body: const Center(child: Text('课程不存在或已删除')),
        ),
      );
    }

    final tint = courseTint(course.colorKey, Theme.of(context).brightness);
    final range = const CourseTimeService().resolve(
      course,
      bell ?? BellSchedule.fallback(),
    );

    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: 64,
          leading: Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Center(
              child: GlassButton.icon(
                blurSigma: blur,
                icon: Icons.arrow_back_ios_new_rounded,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                semanticLabel: '返回',
                iconSize: 17,
                iconColor: palette.ink,
                onPressed: () => Navigator.of(context).maybePop(),
                size: 38,
              ),
            ),
          ),
          actions: [
            GlassButton.icon(
              blurSigma: blur,
              icon: Icons.edit_outlined,
              tooltip: '编辑',
              semanticLabel: '编辑课程',
              iconColor: palette.accent,
              onPressed: () => context.push('/course/${course.id}/edit'),
              size: 38,
            ),
            const SizedBox(width: 6),
            GlassButton.icon(
              blurSigma: blur,
              icon: Icons.delete_outline,
              tooltip: '删除',
              semanticLabel: '删除课程',
              iconColor: palette.danger,
              tint: palette.danger.withValues(alpha: 0.1),
              onPressed: () => _confirmDelete(context, ref, course),
              size: 38,
            ),
            const SizedBox(width: 14),
          ],
        ),
        body: Builder(
          builder: (bodyContext) => ListView(
            padding: EdgeInsets.fromLTRB(
              18,
              MediaQuery.paddingOf(bodyContext).top + 10,
              18,
              32,
            ),
            children: [
              CourseHero(
                tag: CourseHeroTag.forDetails(course, heroSource),
                child: CourseHeroSurface(course: course, range: range),
              ),
              const SizedBox(height: 14),
              // Minimalist segmented glass section timeline
              _revealBody(
                context,
                GlassSurface(
                  radius: 22,
                  blurSigma: blur,
                  depth: 0.8,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '今日节次分布',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: palette.inkTertiary,
                            ),
                          ),
                          Text(
                            sectionRangeLabel(course),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: tint.onCard,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _SectionRoute(
                        startSection: course.startSection,
                        endSection: course.endSection,
                        sectionCount: SectionCountResolver.resolve(
                          bell,
                          courses: [course],
                        ),
                        activeColor: tint.onCard,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // iOS Bento 2-column Liquid Glass grid
              _revealBody(
                context,
                Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _BentoTile(
                            blurSigma: blur,
                            icon: Icons.calendar_today_rounded,
                            accent: tint.onCard,
                            label: '星期',
                            value: '周${'一二三四五六日'[course.weekday - 1]}',
                            dark: dark,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _BentoTile(
                            blurSigma: blur,
                            icon: Icons.date_range_rounded,
                            accent: tint.onCard,
                            label: '周次',
                            value: _weeksText(course.weeks),
                            dark: dark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _BentoTile(
                            blurSigma: blur,
                            icon: Icons.person_outline_rounded,
                            accent: tint.onCard,
                            label: '教师',
                            value: course.teacher.isEmpty
                                ? '未填'
                                : course.teacher,
                            dark: dark,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _BentoTile(
                            blurSigma: blur,
                            icon: course.source == CourseSource.imported
                                ? Icons.cloud_done_outlined
                                : Icons.edit_note_rounded,
                            accent: tint.onCard,
                            label: '来源',
                            value: course.source == CourseSource.imported
                                ? '教务导入'
                                : '手动录入',
                            dark: dark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _BentoTile(
                      blurSigma: blur,
                      icon: Icons.place_outlined,
                      accent: tint.onCard,
                      label: '教室',
                      value: course.classroom.isEmpty ? '未填' : course.classroom,
                      dark: dark,
                      fullWidth: true,
                    ),
                    if (course.note.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _BentoTile(
                        blurSigma: blur,
                        icon: Icons.notes_rounded,
                        accent: tint.onCard,
                        label: '备注',
                        value: course.note,
                        dark: dark,
                        fullWidth: true,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _revealBody(BuildContext context, Widget child) {
    if (!revealMetadata) return child;
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final routeAnimation = ModalRoute.of(context)?.animation;
    if (routeAnimation == null) return child;
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: routeAnimation,
        curve: const Interval(0.25, 1, curve: Curves.easeOut),
      ),
      child: child,
    );
  }

  String _weeksText(List<int> weeks) {
    if (weeks.isEmpty) return '未设置周次';
    final sorted = [...weeks]..sort();
    final parts = <String>[];
    var start = sorted.first;
    var previous = start;
    for (final week in sorted.skip(1)) {
      if (week == previous + 1) {
        previous = week;
        continue;
      }
      parts.add(start == previous ? '$start' : '$start-$previous');
      start = previous = week;
    }
    parts.add(start == previous ? '$start' : '$start-$previous');
    return '第 ${parts.join(',')} 周';
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Course course,
  ) async {
    final ok = await showGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => GlassDialog(
        title: const Text('删除课程'),
        content: Text('「${course.name}」将被删除，此操作不可撤销。'),
        actions: [
          GlassDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          GlassDialogAction(
            label: '删除',
            destructive: true,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(courseRepositoryProvider).deleteCourse(course.id);
    if (context.mounted) context.go('/');
  }
}

class _BentoTile extends StatelessWidget {
  const _BentoTile({
    required this.blurSigma,
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    required this.dark,
    this.fullWidth = false,
  });

  final double? blurSigma;
  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final bool dark;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return GlassSurface(
      radius: 22,
      blurSigma: blurSigma,
      depth: 0.75,
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
      child: SizedBox(
        width: fullWidth ? double.infinity : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: dark ? 0.18 : 0.11),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SizedBox(
                    width: 26,
                    height: 26,
                    child: Icon(icon, size: 14.5, color: accent),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.inkTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: TextStyle(
                fontSize: 15.5,
                height: 1.35,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: palette.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Minimalist iOS segmented pill track for course sections.
class _SectionRoute extends StatelessWidget {
  const _SectionRoute({
    required this.startSection,
    required this.endSection,
    required this.sectionCount,
    required this.activeColor,
  });

  final int startSection;
  final int endSection;
  final int sectionCount;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: '一天 $sectionCount 节，课程占用第 $startSection 至第 $endSection 节',
      child: Row(
        children: [
          for (var section = 1; section <= sectionCount; section++)
            Expanded(
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          color: section >= startSection &&
                                  section <= endSection
                              ? activeColor
                              : (dark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.black.withValues(alpha: 0.06)),
                          boxShadow: section >= startSection &&
                                  section <= endSection
                              ? [
                                  BoxShadow(
                                    color: activeColor.withValues(
                                      alpha: dark ? 0.45 : 0.28,
                                    ),
                                    blurRadius: 6,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$section',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: section >= startSection &&
                                  section <= endSection
                              ? FontWeight.w700
                              : FontWeight.w500,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: section >= startSection &&
                                  section <= endSection
                              ? activeColor
                              : palette.inkTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
