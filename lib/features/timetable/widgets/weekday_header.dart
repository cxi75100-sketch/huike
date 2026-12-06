import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/glass/glass_motion.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/theme/app_theme.dart';
import '../models/timetable_layout.dart';
import '../services/week_agenda.dart';

/// 星期栏（sticky）。
///
/// iOS 毛玻璃浮层：贴顶全宽、底部圆角，今天用纯正 iOS accent 实心胶囊标出日期数字。
class WeekdayHeader extends StatefulWidget {
  const WeekdayHeader({
    super.key,
    required this.agenda,
    required this.metrics,
    this.pulse,
  });

  final WeekAgenda agenda;
  final TimetableLayoutMetrics metrics;
  final Listenable? pulse;

  @override
  State<WeekdayHeader> createState() => _WeekdayHeaderState();
}

class _WeekdayHeaderState extends State<WeekdayHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: GlassMotion.todayPulse,
  );

  @override
  void initState() {
    super.initState();
    widget.pulse?.addListener(_playPulse);
  }

  @override
  void didUpdateWidget(covariant WeekdayHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pulse != widget.pulse) {
      oldWidget.pulse?.removeListener(_playPulse);
      widget.pulse?.addListener(_playPulse);
    }
  }

  @override
  void dispose() {
    widget.pulse?.removeListener(_playPulse);
    _pulse.dispose();
    super.dispose();
  }

  void _playPulse() {
    if (!mounted || _pulse.isAnimating) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (widget.agenda.anchorIndex == null) return;
    _pulse.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final metrics = widget.metrics;
    final compact = metrics.isCompact;
    final month = widget.agenda.days.first.date.month;

    return GlassSurface(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
      intensity: GlassIntensity.subtle,
      blurSigma: 16,
      depth: 0.55,
      child: SizedBox(
        key: const ValueKey('weekday-header'),
        height: metrics.dayHeaderHeight,
        child: Row(
          children: [
            SizedBox(
              width: metrics.axisWidth,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$month月',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: palette.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            for (final day in widget.agenda.days)
              Expanded(
                child: Semantics(
                  header: true,
                  label:
                      '${day.weekdayLabel}，${day.date.month}月${day.date.day}日'
                      '${day.isToday ? '，今天' : ''}'
                      '${day.suspended ? '，停课' : ''}'
                      '${day.isMakeup ? '，${day.makeupLabel}' : ''}',
                  child: ExcludeSemantics(
                    child: Container(
                      key: ValueKey('weekday-${day.weekday}'),
                      margin: EdgeInsets.symmetric(
                        horizontal: compact ? 0.5 : 3,
                        vertical: 4,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            compact
                                ? day.weekdayLabel.substring(1)
                                : day.weekdayLabel,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: compact ? 10 : 11.5,
                              height: 1.1,
                              fontWeight: day.isToday
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: day.isToday
                                  ? palette.accent
                                  : palette.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          _DayNumber(day: day, compact: compact, pulse: _pulse),
                          if (day.suspended || day.isMakeup)
                            Text(
                              day.suspended
                                  ? (compact ? '休' : '停课')
                                  : (compact ? '调' : '调休'),
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 9.5,
                                height: 1.05,
                                fontWeight: FontWeight.w600,
                                color: palette.accent,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 日期数字：今天落在苹果日历风格的实心胶囊里。
class _DayNumber extends StatelessWidget {
  const _DayNumber({
    required this.day,
    required this.compact,
    required this.pulse,
  });

  final WeekAgendaDay day;
  final bool compact;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final number = Text(
      '${day.date.day}',
      style: TextStyle(
        fontSize: compact ? 12 : 14,
        height: 1,
        fontFeatures: const [FontFeature.tabularFigures()],
        fontWeight: day.isToday ? FontWeight.w700 : FontWeight.w600,
        color: day.isToday ? palette.onAccent : palette.ink,
      ),
    );

    if (!day.isToday) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: number,
      );
    }

    return AnimatedBuilder(
      animation: pulse,
      builder: (context, child) {
        final swell = 1 + 0.11 * math.sin(math.pi * pulse.value);
        return Transform.scale(scale: swell, child: child);
      },
      child: Container(
        key: const ValueKey('today-selector'),
        width: compact ? 22 : 26,
        height: compact ? 22 : 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(palette.accent, Colors.white, 0.16)!,
              palette.accent,
            ],
          ),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.36),
            width: 0.75,
          ),
          boxShadow: [
            BoxShadow(
              color: palette.accent.withValues(alpha: 0.38),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: number,
      ),
    );
  }
}

/// 一次性的「回本周」脉冲：只在需要时触发，不做常驻动画。
class TodayPulse extends ChangeNotifier {
  void fire() => notifyListeners();
}
