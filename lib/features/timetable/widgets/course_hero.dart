import 'package:flutter/material.dart';

import '../../../core/glass/glass_metrics.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/course_colors.dart';
import '../../../core/theme/glass_style.dart';
import '../../../models/course.dart';
import '../../../services/course_time_service.dart';

enum CourseHeroSourceContext { weeklyTimetable, today }

enum CourseHeroDestination { fullDetails }

/// Stable structural tag: course identity + source route + destination.
@immutable
class CourseHeroTag {
  const CourseHeroTag({
    required this.courseId,
    required this.schoolId,
    required this.semesterId,
    required this.source,
    required this.destination,
  });

  factory CourseHeroTag.forDetails(
    Course course,
    CourseHeroSourceContext source,
  ) => CourseHeroTag(
    courseId: course.id,
    schoolId: course.schoolId,
    semesterId: course.semesterId,
    source: source,
    destination: CourseHeroDestination.fullDetails,
  );

  final String courseId;
  final String schoolId;
  final String semesterId;
  final CourseHeroSourceContext source;
  final CourseHeroDestination destination;

  @override
  bool operator ==(Object other) =>
      other is CourseHeroTag &&
      other.courseId == courseId &&
      other.schoolId == schoolId &&
      other.semesterId == semesterId &&
      other.source == source &&
      other.destination == destination;

  @override
  int get hashCode =>
      Object.hash(courseId, schoolId, semesterId, source, destination);
}

/// Weekly keeps native Hero flights (wrapped in transparent Material so Text
/// never gets yellow fallback underlines in the Overlay).
class CourseHero extends StatelessWidget {
  const CourseHero({super.key, required this.tag, required this.child});

  final CourseHeroTag tag;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (tag.source == CourseHeroSourceContext.today ||
        MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return Hero(
      tag: tag,
      transitionOnUserGestures: true,
      flightShuttleBuilder: (flightContext, animation, direction, from, to) =>
          Material(
            type: MaterialType.transparency,
            child: (to.widget as Hero).child,
          ),
      child: child,
    );
  }
}

/// Scheme A+C unified Liquid Glass crystal hero card used on preview and detail.
class CourseHeroSurface extends StatelessWidget {
  const CourseHeroSurface({
    super.key,
    required this.course,
    required this.range,
  });

  final Course course;
  final (String, String)? range;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final isLiuli = GlassStyleScope.of(context) == GlassStyle.liuli;
    final tint = courseTint(course.colorKey, brightness);
    return GlassSurface(
      radius: GlassMetrics.groupRadius + 2,
      intensity: GlassIntensity.regular,
      blurSigma: 0,
      tint: isLiuli ? null : (dark ? tint.onCard : tint.card),
      auroraColor: isLiuli ? tint.onCard : null,
      depth: 0.9,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          if (isLiuli)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tint.onCard.withValues(alpha: dark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: tint.onCard.withValues(alpha: dark ? 0.34 : 0.20),
                      width: 0.7,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: tint.onCard,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: tint.onCard.withValues(
                                  alpha: dark ? 0.6 : 0.35,
                                ),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: const SizedBox(width: 6, height: 6),
                        ),
                        const SizedBox(width: 6),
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
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.white.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8.5,
                      vertical: 3.5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 13.5,
                          color: palette.inkSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          range == null ? '时间未定' : '${range!.$1} – ${range!.$2}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: palette.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          else
            Text(
              '${sectionRangeLabel(course)} · '
              '${range == null ? '时间未定' : '${range!.$1} – ${range!.$2}'}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: palette.inkSecondary,
              ),
            ),
          const SizedBox(height: 10),
          Text(
            course.name,
            style: TextStyle(
              fontSize: 23,
              height: 1.2,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: palette.ink,
            ),
          ),
        ],
      ),
      ),
    );
  }
}
