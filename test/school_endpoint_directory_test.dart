import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/features/schools/models/school_endpoint_entry.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_endpoint_directory.dart';

// Entirely synthetic example.test fixtures; not real school evidence.
const schoolA = 'moe:4111010001';
const schoolB = 'moe:4111010002';
final clock = DateTime.utc(2026, 10, 12);
const pins = {
  schoolA: {'official.example.test', 'jw.example.test'},
  schoolB: {'other.example.test'},
};

Map<String, dynamic> row({
  String id = 'test:main',
  String school = schoolA,
  String url = 'https://jw.example.test/login',
  String status = 'verified',
  String sourceType = 'officialDirect',
}) => {
  'endpointId': id,
  'directoryId': school,
  'url': url,
  'displayName': '合成教务入口',
  'sourceUrl': 'https://official.example.test/links',
  'sourceType': sourceType,
  'verifiedAt': status == 'unknown' ? null : '2026-10-11T00:00:00.000Z',
  'lastCheckedAt': '2026-10-11T00:00:00.000Z',
  'status': status,
  'accessNotes': ['校园网条件为合成说明'],
  'evidence': {
    'method': 'officialPageLink',
    'publishedUrl': url,
    'relation': '合成官方页面明确指向此服务',
    'sourceAvailable': true,
  },
};

Map<String, dynamic> envelope(List<Map<String, dynamic>> rows) => {
  'schemaVersion': 1,
  'datasetVersion': '2026-10-12.1',
  'generatedAt': '2026-10-12T00:00:00.000Z',
  'sourceDescription': 'synthetic only',
  'count': rows.length,
  'integrity': {
    'algorithm': 'fnv1a32-canonical-json',
    'value': endpointIntegrity(rows),
  },
  'entries': rows,
};

SchoolEndpointDirectory decode(List<Map<String, dynamic>> rows) =>
    SchoolEndpointDirectory.decode(
      jsonEncode(envelope(rows)),
      directoryIds: {schoolA, schoolB},
      trustedSourceHosts: pins,
      now: clock,
    );

class _OfflineBundle extends CachingAssetBundle {
  _OfflineBundle(this.content);
  final String content;
  int reads = 0;

  @override
  Future<ByteData> load(String key) async {
    expect(key, schoolEndpointDirectoryAsset);
    reads++;
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(content)));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('production asset has reviewed published endpoints and valid FKs', () {
    final schools = SchoolDirectory.decode(
      File(schoolDirectoryAsset).readAsStringSync(),
    );
    final directory = SchoolEndpointDirectory.decode(
      File(schoolEndpointDirectoryAsset).readAsStringSync(),
      directoryIds: schools.entries.map((e) => e.id).toSet(),
      now: DateTime.now().toUtc(),
    );
    expect(directory.entries, hasLength(18));
    expect(directory.recommendedFor('moe:4132010316'), hasLength(3));
    expect(directory.entries.map((e) => e.directoryId).toSet(), hasLength(13));
    final actualClockDirectory = SchoolEndpointDirectory.decode(
      File(schoolEndpointDirectoryAsset).readAsStringSync(),
      directoryIds: schools.entries.map((e) => e.id).toSet(),
    );
    expect(actualClockDirectory.entries, hasLength(18));
  });

  test(
    'normal verified evidence loads offline and keeps immutable results',
    () {
      final directory = decode([row()]);
      expect(
        directory.recommendedFor(schoolA).single.url,
        'https://jw.example.test/login',
      );
      expect(() => directory.entries.clear(), throwsUnsupportedError);
      expect(
        () => directory.entriesFor(schoolA).clear(),
        throwsUnsupportedError,
      );
      expect(directory.recommendedFor('unknown'), isEmpty);
    },
  );

  test('empty directory is a normal exact empty lookup', () {
    expect(decode([]).recommendedFor(schoolA), isEmpty);
  });

  test(
    'asset bundle lookup requires no network and failures stay explicit',
    () async {
      final data = envelope([])..['generatedAt'] = '2026-10-11T00:00:00.000Z';
      final bundle = _OfflineBundle(jsonEncode(data));
      final directory = await SchoolEndpointDirectory.load(
        directoryIds: {schoolA},
        bundle: bundle,
      );
      expect(bundle.reads, 1);
      expect(directory.recommendedFor(schoolA), isEmpty);
      await expectLater(
        SchoolEndpointDirectory.load(
          directoryIds: {schoolA},
          bundle: _OfflineBundle('{broken'),
        ),
        throwsFormatException,
      );
    },
  );

  test('constructor freezes caller access notes as well as endpoint list', () {
    final original = SchoolEndpointEntry.fromJson(row());
    final notes = ['original'];
    final entry = SchoolEndpointEntry(
      endpointId: original.endpointId,
      directoryId: original.directoryId,
      url: original.url,
      displayName: original.displayName,
      sourceUrl: original.sourceUrl,
      sourceType: original.sourceType,
      verifiedAt: original.verifiedAt,
      lastCheckedAt: original.lastCheckedAt,
      status: original.status,
      accessNotes: notes,
      evidence: original.evidence,
    );
    final directory = SchoolEndpointDirectory(
      [entry],
      directoryIds: {schoolA},
      trustedSourceHosts: pins,
      now: clock,
    );
    notes.add('changed');
    expect(directory.entries.single.accessNotes, ['original']);
    expect(
      () => directory.entries.single.accessNotes.clear(),
      throwsUnsupportedError,
    );
  });

  test('multiple endpoints preserve explicit choice and HTTPS/HTTP facts', () {
    final directory = decode([
      row(),
      row(id: 'test:old', url: 'http://jw.example.test:8080/old'),
    ]);
    expect(directory.recommendedFor(schoolA), hasLength(2));
    expect(Uri.parse(directory.entries.last.url).scheme, 'http');
  });

  test(
    'identical display names in different schools never inherit endpoints',
    () {
      final other = row(
        id: 'test:b',
        school: schoolB,
        url: 'https://other.example.test/login',
      );
      other['sourceUrl'] = 'https://other.example.test/links';
      final directory = decode([row(), other]);
      expect(directory.entriesFor(schoolA).single.endpointId, 'test:main');
      expect(directory.entriesFor(schoolB).single.endpointId, 'test:b');
      expect(directory.entriesFor('合成教务入口'), isEmpty);
    },
  );

  test('duplicate endpoint IDs rejected', () {
    expect(
      () => decode([row(), row(url: 'https://jw.example.test/other')]),
      throwsFormatException,
    );
  });

  test('duplicate URL and conflicting status records rejected', () {
    expect(
      () => decode([row(), row(id: 'test:revoked', status: 'revoked')]),
      throwsFormatException,
    );
  });

  test('foreign key and local profile IDs rejected', () {
    for (final id in ['moe:4111019999', 'school-123', '北大']) {
      expect(() => decode([row(school: id)]), throwsFormatException);
    }
  });

  test('wrong schema, version, count and damaged checksum rejected', () {
    for (final mutation in [
      {'schemaVersion': 2},
      {'datasetVersion': 'latest'},
      {'datasetVersion': '2026-99-99.1'},
      {'count': 3},
      {
        'integrity': {'algorithm': 'sha256', 'value': 'self-declared'},
      },
    ]) {
      final data = envelope([row()])..addAll(mutation);
      expect(
        () => SchoolEndpointDirectory.decode(
          jsonEncode(data),
          directoryIds: {schoolA},
          trustedSourceHosts: pins,
          now: clock,
        ),
        throwsFormatException,
      );
    }
  });

  test('damaged JSON and missing source metadata rejected', () {
    expect(
      () => SchoolEndpointDirectory.decode('{', directoryIds: {}),
      throwsFormatException,
    );
    final entry = row()..remove('sourceUrl');
    expect(() => decode([entry]), throwsFormatException);
    final data = envelope([])..remove('sourceDescription');
    expect(
      () => SchoolEndpointDirectory.decode(
        jsonEncode(data),
        directoryIds: {},
        now: clock,
      ),
      throwsFormatException,
    );
  });

  test('unknown and revoked are retained but never recommended', () {
    final directory = decode([
      row(status: 'unknown', sourceType: 'candidate'),
      row(
        id: 'test:withdrawn',
        status: 'revoked',
        sourceType: 'withdrawn',
        url: 'https://jw.example.test/old',
      ),
    ]);
    expect(directory.entriesFor(schoolA), hasLength(2));
    expect(directory.entries.first.status, SchoolEndpointStatus.unknown);
    expect(directory.recommendedFor(schoolA), isEmpty);
  });

  test('candidate or withdrawn sources cannot self-promote to verified', () {
    for (final type in ['candidate', 'withdrawn']) {
      expect(() => decode([row(sourceType: type)]), throwsFormatException);
    }
  });

  test('official source host pin required independently of payload', () {
    expect(
      () => SchoolEndpointDirectory.decode(
        jsonEncode(envelope([row()])),
        directoryIds: {schoolA},
        now: clock,
      ),
      throwsFormatException,
    );
    final entry = row()
      ..['sourceUrl'] = 'https://official.example.test.evil.test/links';
    expect(() => decode([entry]), throwsFormatException);
  });

  test(
    'third party official linked service requires exact published relationship',
    () {
      final entry = row(
        url: 'https://sso.vendor.test/login',
        sourceType: 'officialLinked',
      );
      expect(decode([entry]).recommendedFor(schoolA), hasLength(1));
      (entry['evidence'] as Map)['relation'] = '';
      expect(() => decode([entry]), throwsFormatException);
    },
  );

  test(
    'direct target near-similar host and unrecorded redirect host rejected',
    () {
      expect(
        () => decode([row(url: 'https://jw.example.test.evil.test/login')]),
        throwsFormatException,
      );
      final entry = row(sourceType: 'officialLinked');
      (entry['evidence'] as Map)['publishedUrl'] =
          'https://redirect.other.test/login';
      expect(() => decode([entry]), throwsFormatException);
    },
  );

  test('HTTP source cannot authenticate official evidence', () {
    final entry = row()..['sourceUrl'] = 'http://official.example.test/links';
    expect(() => decode([entry]), throwsFormatException);
  });

  test(
    'failed source no longer recommended without changing original state',
    () {
      final entry = row();
      (entry['evidence'] as Map)['sourceAvailable'] = false;
      final directory = decode([entry]);
      expect(directory.entries.single.status, SchoolEndpointStatus.verified);
      expect(directory.recommendedFor(schoolA), isEmpty);
    },
  );

  test('old verification and old last check fail closed', () {
    final old = row()..['verifiedAt'] = '2025-10-11T00:00:00.000Z';
    expect(decode([old]).recommendedFor(schoolA), isEmpty);
    old['lastCheckedAt'] = '2025-10-11T00:00:00.000Z';
    expect(decode([old]).recommendedFor(schoolA), isEmpty);
  });

  test('future chronology and normalized overflow calendar dates rejected', () {
    for (final value in [
      '2026-10-13T00:00:00.000Z',
      '2026-09-42T00:00:00.000Z',
      '2026-10-11',
    ]) {
      final entry = row()..['lastCheckedAt'] = value;
      expect(() => decode([entry]), throwsFormatException);
    }
  });

  test('source evidence method, published URL and verified date required', () {
    for (final key in ['method', 'publishedUrl']) {
      final entry = row();
      (entry['evidence'] as Map)[key] = key == 'method'
          ? 'http200'
          : 'https://jw.example.test/other';
      expect(() => decode([entry]), throwsFormatException);
    }
    final entry = row()..['verifiedAt'] = null;
    expect(() => decode([entry]), throwsFormatException);
  });

  test('URL schemes, userinfo and abnormal characters rejected', () {
    for (final url in [
      'javascript:alert(1)',
      'data:text/html,x',
      'file:///tmp/login',
      'ftp://jw.example.test/login',
      'https://user:pass@jw.example.test/login',
      'https://@jw.example.test/login',
      'https://official.example.test@evil.test/login',
      ' https://jw.example.test',
      'https://jw.example.test/a b',
      'https://jw.example.test/a%0ab',
      'https://jw.example.test/a%20b',
      'https://jw.example.test/a%xx',
      'https://jw.example.test\\evil',
      'https://jw.example.test/#fragment',
    ]) {
      expect(() => checkEndpointUrl(url), throwsFormatException, reason: url);
    }
  });

  test(
    'punycode, ports and exact subdomains supported without trust implication',
    () {
      for (final url in [
        'https://xn--fiqs8s.example.test:8443/login',
        'http://department.jw.example.test:8080/login',
        'https://jw.example.test/a?next=%2F',
      ]) {
        expect(checkEndpointUrl(url).host, isNotEmpty);
      }
      expect(
        () => decode([row(url: 'https://department.jw.example.test/login')]),
        throwsFormatException,
      );
    },
  );

  test('noncanonical IDN, IP, invalid labels and port ranges rejected', () {
    for (final url in [
      'https://学校.example.test/',
      'https://127.0.0.1/',
      'https://[::1]/',
      'https://localhost/',
      'https://-bad.example.test/',
      'https://bad_.example.test/',
      'https://jw.example.test:0/',
      'https://jw.example.test:65536/',
    ]) {
      expect(() => checkEndpointUrl(url), throwsFormatException, reason: url);
    }
  });

  test(
    'checksum known empty vector and map ordering are stable, not trust',
    () {
      expect(endpointIntegrity([]), '741638a5');
      expect(
        endpointIntegrity([
          {'b': 2, 'a': 1},
        ]),
        endpointIntegrity([
          {'a': 1, 'b': 2},
        ]),
      );
      expect(endpointIntegrity([1, 2]), isNot(endpointIntegrity([2, 1])));
    },
  );
}
