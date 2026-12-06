import 'package:flutter/material.dart';

import '../../../core/glass/glass_button.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/semester.dart';
import 'week_navigation.dart';
import 'week_swipe.dart';

/// 顶部控制区（LEVEL 4，单行 iOS 浮动毛玻璃岛）。
///
/// 左侧为胶囊形周导航，右侧为导入与设置毛玻璃圆钮，
/// 合并成同一行以消除顶部留白并保持视觉重心平衡。
class TimetableHeader extends StatelessWidget {
  const TimetableHeader({
    super.key,
    required this.semester,
    required this.week,
    required this.currentWeek,
    required this.onPrevious,
    required this.onNext,
    required this.onCurrent,
    required this.onImport,
    required this.onSettings,
    required this.onSemesterProgress,
    this.swipe,
  });

  final Semester semester;
  final int week;
  final int currentWeek;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onCurrent;
  final VoidCallback onImport;
  final VoidCallback onSettings;
  final VoidCallback onSemesterProgress;
  final WeekSwipeState? swipe;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final compact = MediaQuery.sizeOf(context).width < 600;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 16,
        6,
        compact ? 10 : 16,
        6,
      ),
      child: Row(
        children: [
          Expanded(
            child: WeekNavigation(
              semester: semester,
              week: week,
              currentWeek: currentWeek,
              onPrevious: onPrevious,
              onNext: onNext,
              onCurrent: onCurrent,
              onSemesterProgress: onSemesterProgress,
              swipe: swipe,
            ),
          ),
          const SizedBox(width: 8),
          GlassButton.icon(
            icon: Icons.download_outlined,
            tooltip: '导入教务课表',
            onPressed: onImport,
            size: 42,
            iconSize: 19,
            tapTarget: 44,
            depth: 0.9,
            iconColor: palette.ink,
          ),
          const SizedBox(width: 6),
          GlassButton.icon(
            icon: Icons.settings_outlined,
            tooltip: '设置',
            onPressed: onSettings,
            size: 42,
            iconSize: 19,
            tapTarget: 44,
            depth: 0.9,
            iconColor: palette.ink,
          ),
        ],
      ),
    );
  }
}
