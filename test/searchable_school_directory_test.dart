import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_endpoint_directory.dart';
import 'package:huike_timetable/features/schools/services/searchable_school_directory.dart';

import 'school_endpoint_directory_test.dart' as fixture;

void main() {
  final schools = SchoolDirectory.decode(
    File(schoolDirectoryAsset).readAsStringSync(),
  );
  SearchableSchoolDirectory picker(Map<String, dynamic> row, {DateTime? now}) =>
      SearchableSchoolDirectory(
        schools,
        SchoolEndpointDirectory.decode(
          jsonEncode(fixture.envelope([row])),
          directoryIds: schools.entries.map((e) => e.id).toSet(),
          trustedSourceHosts: fixture.pins,
          now: now ?? fixture.clock,
        ),
      );

  test('production eligible count is derived through exact IDs and recommendations', () {
    final asOf = DateTime.now().toUtc();
    final endpoints = SchoolEndpointDirectory.decode(
      File(schoolEndpointDirectoryAsset).readAsStringSync(),
      directoryIds: schools.entries.map((e) => e.id).toSet(),
      now: asOf,
    );
    final results = SearchableSchoolDirectory(
      schools,
      endpoints,
    ).search('', limit: schools.entries.length);
    final expected = schools.entries
        .where((e) => endpoints.recommendedFor(e.id).isNotEmpty)
        .toList();
    expect(results.map((e) => e.id).toSet(), expected.map((e) => e.id).toSet());
    final stats = {
      'asOf': asOf.toIso8601String(),
      'baseSchools': schools.entries.length,
      'searchableSchools': results.length,
      'recommendedEndpoints': results.fold<int>(
        0,
        (sum, e) => sum + endpoints.recommendedFor(e.id).length,
      ),
      'schools': results.map((e) => {'id': e.id, 'name': e.name}).toList(),
    };
    Directory('build/school-directory-refine-01').createSync(recursive: true);
    File('build/school-directory-refine-01/statistics.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(stats));
  });
  for (final query in ['北京大学', '北大', 'beijingdaxue', 'bjdx', '北京大雪', '北京 北大']) {
    test('eligible search preserves $query', () {
      expect(picker(fixture.row()).search(query).single.id, fixture.schoolA);
    });
  }
  test('filter precedes limit, empty search excludes uncovered school', () {
    final value = picker(fixture.row());
    expect(value.search('', limit: 1).single.id, fixture.schoolA);
    expect(value.search('重庆大学'), isEmpty);
    expect(value.search('北京大学').single.province, '北京市');
    expect(value.search('北京大学').single.level, '本科');
  });
  for (final status in ['unknown', 'revoked']) {
    test('$status never supplies picker candidates', () {
      expect(picker(fixture.row(status: status)).search(''), isEmpty);
    });
  }
  test('expiry at 365 days hides school', () {
    expect(
      picker(fixture.row(), now: DateTime.utc(2027, 10, 11)).search(''),
      isEmpty,
    );
    expect(
      picker(fixture.row(), now: DateTime.utc(2027, 10, 10)).search(''),
      hasLength(1),
    );
  });
  test('unavailable evidence hides school', () {
    final row = fixture.row();
    (row['evidence'] as Map<String, dynamic>)['sourceAvailable'] = false;
    expect(picker(row).search(''), isEmpty);
  });
  test('invalid integrity or source cannot construct searchable directory', () {
    final envelope = fixture.envelope([fixture.row()]);
    (envelope['integrity'] as Map)['value'] = '00000000';
    expect(
      () => SchoolEndpointDirectory.decode(
        jsonEncode(envelope),
        directoryIds: schools.entries.map((e) => e.id).toSet(),
        now: fixture.clock,
      ),
      throwsFormatException,
    );
    final row = fixture.row()
      ..['sourceUrl'] = 'https://unreviewed.example/links';
    expect(() => picker(row), throwsFormatException);
  });
}
