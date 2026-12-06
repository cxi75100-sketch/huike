import 'package:huike_timetable/features/schools/models/school_endpoint_entry.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_endpoint_directory.dart';

// Synthetic only: preserve legacy picker regressions with eligible candidates.
SchoolEndpointDirectory pickerEndpoints(SchoolDirectory schools) {
  const ids = {'moe:4111010001', 'moe:4150010611'};
  final now = DateTime.now().toUtc();
  return SchoolEndpointDirectory(
    ids.map(
      (id) => SchoolEndpointEntry(
        endpointId: id,
        directoryId: id,
        url: 'https://fixture.example/login',
        displayName: '合成入口',
        sourceUrl: 'https://fixture.example/source',
        sourceType: SchoolEndpointSourceType.officialDirect,
        verifiedAt: now,
        lastCheckedAt: now,
        status: SchoolEndpointStatus.verified,
        accessNotes: const [],
        evidence: const SchoolEndpointEvidence(
          method: 'officialPageLink',
          publishedUrl: 'https://fixture.example/login',
          relation: 'synthetic',
          sourceAvailable: true,
        ),
      ),
    ),
    directoryIds: schools.entries.map((e) => e.id).toSet(),
    trustedSourceHosts: {
      for (final id in ids) id: {'fixture.example'},
    },
    now: now,
  );
}
