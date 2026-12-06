import 'package:flutter/material.dart';

import '../../../core/glass/glass_metrics.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/theme/course_colors.dart';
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

/// Weekly keeps native Hero flights. Today uses one panel/page transition;
/// moving a second surface while the panel moves causes competing motion.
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
          (to.widget as Hero).child,
      child: child,
    );
  }
}

/// Lightweight, blur-free pastel course-tinted surface used on preview and detail.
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
    final tint = courseTint(course.colorKey, Theme.of(context).brightness);
    return GlassSurface(
      radius: GlassMetrics.groupRadius,
      blurSigma: 0,
      solidColor: tint.card,
      depth: 0.25,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: tint.onCard.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: Text(
                sectionRangeLabel(course),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: tint.onCard,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            course.name,
            style: TextStyle(
              fontSize: 22,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: tint.onCard,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 15,
                color: tint.onCard.withValues(alpha: 0.78),
              ),
              const SizedBox(width: 5),
              Text(
                range == null ? '时间未定' : '${range!.$1} – ${range!.$2}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: tint.onCard.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
