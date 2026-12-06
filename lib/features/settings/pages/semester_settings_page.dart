import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/glass/glass_button.dart';
import '../../../core/glass/glass_metrics.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/glass/press_physics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../../../models/semester.dart';
import '../../schools/providers/school_providers.dart';
import '../../schools/services/school_repository.dart';

class SemesterSettingsPage extends ConsumerWidget {
  const SemesterSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppTheme.paletteOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final school = ref.watch(activeSchoolProvider);
    final semester = school == null
        ? null
        : ref.watch(activeSemesterProvider(school.id));
    final semesters = school == null
        ? null
        : ref.watch(semestersForSchoolProvider(school.id)).value;

    if (school == null || semester == null) {
      return AmbientBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(title: const Text('学期设置')),
          body: const Center(child: Text('先创建学校')),
        ),
      );
    }

    final historical = [
      if (semesters != null)
        for (final other in semesters)
          if (other.id != semester.id) other,
    ];

    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: AppBar(title: const Text('学期设置')),
        body: Builder(
          builder: (bodyContext) => ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.paddingOf(bodyContext).top + 8,
              20,
              32,
            ),
            children: [
              GlassSurface(
                radius: GlassMetrics.groupRadius,
                blurSigma: GlassMetrics.regularBlur,
                intensity: GlassIntensity.regular,
                depth: 0.75,
                child: Column(
                  children: [
                    PressPhysics(
                      onTap: () => _editMonday(context, ref, semester),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 15,
                        ),
                        child: Row(
                          children: [
                            // 窄屏 + 大字体时让标签先省略，别把日期挤出去。
                            Expanded(
                              child: Text(
                                '开学第一周周一',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: palette.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: palette.accentSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                child: Text(
                                  DateFormat(
                                    'yyyy-MM-dd',
                                  ).format(semester.firstWeekMonday),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: palette.accent,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      builder: (context, press, touch, child) => DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.ink.withValues(
                            alpha: (dark ? 0.10 : 0.05) * press,
                          ),
                        ),
                        child: child,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Divider(
                        height: 1,
                        thickness: 0.5,
                        color: palette.hairline.withValues(alpha: 0.8),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Text(
                            '教学周数',
                            style: TextStyle(fontSize: 15, color: palette.ink),
                          ),
                          const Spacer(),
                          GlassButton.icon(
                            icon: Icons.remove,
                            tooltip: '减少教学周数',
                            semanticLabel: '减少教学周数',
                            blurSigma: 0,
                            depth: 0.15,
                            onPressed: semester.totalWeeks > 1
                                ? () => ref
                                      .read(schoolRepositoryProvider)
                                      .updateSemester(
                                        semester.id,
                                        totalWeeks: semester.totalWeeks - 1,
                                      )
                                : null,
                            size: 34,
                          ),
                          SizedBox(
                            width: 34,
                            child: Center(
                              child: Text(
                                '${semester.totalWeeks}',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: palette.ink,
                                ),
                              ),
                            ),
                          ),
                          GlassButton.icon(
                            icon: Icons.add,
                            tooltip: '增加教学周数',
                            semanticLabel: '增加教学周数',
                            blurSigma: 0,
                            depth: 0.15,
                            onPressed: semester.totalWeeks < 30
                                ? () => ref
                                      .read(schoolRepositoryProvider)
                                      .updateSemester(
                                        semester.id,
                                        totalWeeks: semester.totalWeeks + 1,
                                      )
                                : null,
                            size: 34,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '选择任意日期后会自动对齐到该日期所在周的周一。\n周次、单双周与教学周历全部以开学周一为锚点；修改后课表立即按新锚点重算。',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.55,
                    color: palette.inkTertiary,
                  ),
                ),
              ),
              if (historical.isNotEmpty) ...[
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.only(left: 10, bottom: 8),
                  child: Text(
                    '历史学期',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.inkSecondary,
                    ),
                  ),
                ),
                GlassSurface(
                  radius: GlassMetrics.groupRadius,
                  blurSigma: GlassMetrics.regularBlur,
                  intensity: GlassIntensity.regular,
                  depth: 0.75,
                  child: Column(
                    children: [
                      for (var i = 0; i < historical.length; i++) ...[
                        if (i > 0)
                          Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: Divider(
                              height: 1,
                              thickness: 0.5,
                              color: palette.hairline.withValues(alpha: 0.8),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${DateFormat('yyyy-MM-dd').format(historical[i].firstWeekMonday)} 开始 · ${historical[i].totalWeeks} 周',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: palette.ink,
                                  ),
                                ),
                              ),
                              GlassButton(
                                onPressed: () => ref
                                    .read(schoolRepositoryProvider)
                                    .setActiveSemester(
                                      school.id,
                                      historical[i].id,
                                    ),
                                label: '切换',
                                iconColor: palette.accent,
                                labelStyle: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.accent,
                                ),
                                blurSigma: 0,
                                depth: 0.15,
                                size: 34,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editMonday(
    BuildContext context,
    WidgetRef ref,
    Semester semester,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: semester.firstWeekMonday,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null) return;
    final monday = picked.subtract(Duration(days: picked.weekday - 1));
    await ref
        .read(schoolRepositoryProvider)
        .updateSemester(
          semester.id,
          firstWeekMonday: DateTime(monday.year, monday.month, monday.day),
        );
  }
}
