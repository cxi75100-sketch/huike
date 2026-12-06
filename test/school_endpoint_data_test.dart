import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_endpoint_directory.dart';
import 'package:huike_timetable/features/schools/services/searchable_school_directory.dart';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw StateError('Network forbidden in static directory test');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('NCPU is searchable from exact official-document endpoint; other IPs stay rejected', () {
    final schools = SchoolDirectory.decode(
      File(schoolDirectoryAsset).readAsStringSync(),
    );
    final endpoints = SchoolEndpointDirectory.decode(
      File(schoolEndpointDirectoryAsset).readAsStringSync(),
      directoryIds: schools.entries.map((s) => s.id).toSet(),
    );
    final entry = endpoints.recommendedFor('moe:4136013421').single;
    final searchable = SearchableSchoolDirectory(schools, endpoints);
    expect(searchable.search('南昌工学院').first.id, entry.directoryId);
    expect(searchable.search('ncgxy').first.id, entry.directoryId);
    expect(entry.url, 'http://218.204.129.252:8088/jwglxt');
    expect(entry.evidence.method, 'officialDocumentUrl');
    for (final url in [
      'http://218.204.129.252:8089/jwglxt',
      'http://218.204.129.253:8088/jwglxt',
      'http://127.0.0.1/',
      'https://218.204.129.252:8088/jwglxt',
    ]) {
      expect(() => checkEndpointUrl(url), throwsFormatException);
    }
  });

  test('25-school pool exactly matches official identities and representative strata', () {
    final pool =
        _json('tool/school_endpoints/survey_pool.json')['schools'] as List;
    final official = {
      for (final e in SchoolDirectory.decode(
        File(schoolDirectoryAsset).readAsStringSync(),
      ).entries)
        e.id: e,
    };
    expect(pool, hasLength(25));
    expect(pool.map((e) => e['directoryId']).toSet(), hasLength(25));
    for (final row in pool) {
      final entry = official[row['directoryId']]!;
      expect(row['name'], entry.name);
      expect(row['province'], entry.province);
      expect(row['level'], entry.level);
    }
    expect(pool.map((e) => e['region']).toSet(), {'东部', '中部', '西部', '东北'});
    expect(pool.any((e) => e['level'] == '专科'), isTrue);
    expect(pool.any((e) => e['remarks'] == '民办'), isTrue);
  });

  test(
    'production data equals immutable baseline plus reviewed exact links',
    () {
      final catalog = _json(schoolEndpointDirectoryAsset);
      final baseline = _json('tool/school_endpoints/catalog_baseline.json');
      final records =
          _json('tool/school_endpoints/reviewed_entries.json')['records']
              as List;
      final rows = catalog['entries'] as List;
      expect(rows.take(2).toList(), baseline['entries']);
      expect(catalog['schemaVersion'], 1);
      expect(catalog['count'], 18);
      expect(catalog['integrity']['value'], endpointIntegrity(rows));
      expect(
        rows.skip(2).map((e) => e['endpointId']).toSet(),
        records.map((r) => r['entry']['endpointId']).toSet(),
      );
      for (final record in records) {
        final entry = record['entry'];
        final review = record['review'];
        final observed = _json(review['evidenceFile'] as String);
        expect(
          rows.singleWhere((e) => e['endpointId'] == entry['endpointId']),
          entry,
        );
        expect(review['approved'], isTrue);
        expect(observed['identityMatched'], isTrue);
        expect(observed['schoolIdentityLiteral'], review['name']);
        expect(observed['pageSha256'], review['pageSha256']);
        expect(observed['sourceUrl'], entry['sourceUrl']);
        expect(
          (observed['links'] as List).any(
            (link) =>
                link['label'] == review['linkText'] &&
                link['url'] == entry['url'],
          ),
          isTrue,
        );
        expect(observed['targetsFetched'], isFalse);
        expect(observed['redirectsFollowed'], isFalse);
        expect(entry['evidence']['publishedUrl'], entry['url']);
      }
      final diff = _json('tool/school_endpoints/catalog_diff.json');
      expect(diff['removedEndpointIds'], isEmpty);
      expect(diff['modifiedEndpointIds'], isEmpty);
      expect(diff['addedEndpointIds'], hasLength(16));
    },
  );

  test(
    'reviewed host pins match production policy; failed schools are excluded',
    () {
      final pins = _json('tool/school_endpoints/reviewed_host_pins.json');
      expect(pins.keys.toSet(), schoolEndpointTrustedSourceHosts.keys.toSet());
      for (final entry in pins.entries) {
        expect(
          (entry.value as List).toSet(),
          schoolEndpointTrustedSourceHosts[entry.key],
        );
      }
      final rows = _json(schoolEndpointDirectoryAsset)['entries'] as List;
      final ids = rows.map((r) => r['directoryId']).toSet();
      final survey =
          _json('tool/school_endpoints/survey_results.json')['schools'] as List;
      for (final row in survey) {
        expect(
          ids.contains(row['directoryId']),
          row['result'] == 'verified' || row['directoryId'] == 'moe:4136013421',
        );
      }
      for (final row in rows.where(
        (r) => (r['url'] as String).startsWith('http://'),
      )) {
        expect((row['accessNotes'] as List).join(' '), contains('HTTP'));
      }
    },
  );

  test('actual packaged static school and endpoint assets load with network disabled', () async {
    await HttpOverrides.runZoned(() async {
      final schools = await SchoolDirectory.load();
      final endpoints = await SchoolEndpointDirectory.load(
        directoryIds: schools.entries.map((e) => e.id).toSet(),
      );
      expect(schools.entries, hasLength(3196));
      expect(endpoints.entries, hasLength(18));
      expect(
        endpoints.entries.map((e) => e.directoryId).toSet(),
        hasLength(13),
      );
    }, createHttpClient: (context) => _NoNetwork().createHttpClient(context));
  });
}
