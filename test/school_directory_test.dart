import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/features/schools/models/school_directory_entry.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> source;
  late SchoolDirectory directory;
  setUpAll(() {
    source = jsonDecode(
      File(schoolDirectoryAsset).readAsStringSync(),
    ) as Map<String, dynamic>;
    directory = SchoolDirectory.decode(jsonEncode(source));
  });

  test('official snapshot has all 3196 unique IDs and records with source metadata', () {
    expect(source['publishedAt'], '2026-06-18');
    expect(source['asOf'], '2026-06-17');
    expect(directory.entries, hasLength(3196));
    expect(directory.entries.map((e) => e.id).toSet(), hasLength(3196));
    expect(
      directory.entries.map((e) => '${e.name}|${e.province}|${e.kind}').toSet(),
      hasLength(3196),
    );
    expect(
      directory.entries.where((e) => e.kind == 'ordinary'),
      hasLength(2952),
    );
    expect(directory.entries.where((e) => e.level == '本科'), hasLength(1412));
    expect(directory.entries.where((e) => e.level == '专科'), hasLength(1540));
    expect(directory.entries.where((e) => e.kind == 'adult'), hasLength(244));
    expect(directory.entries.map((e) => e.province).toSet(), hasLength(31));
    for (final entry in directory.entries) {
      expect(entry.id, 'moe:${entry.officialCode}');
      expect(entry.officialCode, matches(r'^\d{10}$'));
      expect(entry.pinyin, isNotEmpty);
      expect(entry.initials, isNotEmpty);
      if (entry.kind == 'adult') expect(entry.city, isEmpty);
    }
    final sources = source['sources'] as List;
    expect(sources.map((s) => s['count']), [2952, 244]);
    expect(
      sources.first['sha256'],
      '29c40f083b639888e429cf40b68f9a75782d1ce81131c99aabca65b65b36eaea',
    );
    expect(
      sources.last['sha256'],
      '34765edba0ceda935ca7d4455bc2eb105b94eee8d8d4d7c9150fba327cf11bbf',
    );
    for (final row in source['entries'] as List) {
      expect((row as Map).keys, isNot(contains('loginUrl')));
      expect(row.keys, isNot(contains('supported')));
    }
  });

  test('malformed fields, ID/category, duplicate IDs/records, and wrong count fail closed', () {
    final original = Map<String, dynamic>.from(
      (source['entries'] as List).first as Map,
    );
    for (final change in <Map<String, dynamic>>[
      {'name': ''},
      {'id': 'local-1'},
      {'officialCode': '10001'},
      {'kind': 'supported'},
      {'level': '未知'},
      {
        'aliases': [1],
      },
      {'pinyin': []},
      {'initials': null},
      {'city': ''},
    ]) {
      expect(
        () => SchoolDirectoryEntry.fromJson({...original, ...change}),
        throwsFormatException,
      );
    }
    final first = SchoolDirectoryEntry.fromJson(original);
    expect(() => SchoolDirectory([first, first]), throwsFormatException);
    final otherId = SchoolDirectoryEntry.fromJson({
      ...original,
      'id': 'moe:4111111111',
      'officialCode': '4111111111',
    });
    expect(() => SchoolDirectory([first, otherId]), throwsFormatException);
    expect(
      () => SchoolDirectory.decode(jsonEncode({...source, 'count': 3195})),
      throwsFormatException,
    );
    expect(
      () => SchoolDirectory.decode(jsonEncode({...source, 'schemaVersion': 9})),
      throwsFormatException,
    );
    expect(
      () =>
          SchoolDirectory.decode('{"schemaVersion":1,"count":1,"entries":[0]}'),
      throwsFormatException,
    );
  });

  test('Chinese exact name and verified aliases rank first', () {
    expect(directory.search('北京大学').first.id, 'moe:4111010001');
    expect(directory.search('北大').first.name, '北京大学');
    expect(directory.search('重大').first.name, '重庆大学');
    expect(directory.search('厦大').first.name, '厦门大学');
    expect(directory.search('长大').first.name, '长安大学');
  });

  test(
    'full pinyin, alias pinyin, initials, casing and spaces work offline',
    () {
      for (final query in [
        'beijingdaxue',
        'BEIJING DAXUE',
        'b j d x',
        'beida',
        'bd',
      ]) {
        expect(directory.search(query).first.name, '北京大学', reason: query);
      }
      expect(directory.search('南昌工学院').first.id, 'moe:4136013421');
      expect(directory.search('ncgxy').first.name, '南昌工学院');
      expect(directory.search('lüliangxueyuan').first.name, '吕梁学院');
    },
  );

  test('contextual polyphones use place/alias readings', () {
    for (final pair in [
      ('chongqingdaxue', '重庆大学'),
      ('chongda', '重庆大学'),
      ('chongqing', '重庆大学'),
      ('changan', '长安大学'),
      ('changda', '长安大学'),
      ('xiamendaxue', '厦门大学'),
      ('xiada', '厦门大学'),
      ('luohezhiyejishuxueyuan', '漯河职业技术学院'),
    ]) {
      expect(directory.search(pair.$1).map((e) => e.name), contains(pair.$2));
    }
    expect(directory.search('luohezhiy ejishuxueyuan').first.name, '漯河职业技术学院');
    expect(directory.search('luanzhiyejishuxueyuan').first.name, '六安职业技术学院');
  });

  test('substring, Chinese abbreviation, ordered pinyin and single typo are bounded', () {
    expect(directory.search('北京理工').first.name, '北京理工大学');
    expect(directory.search('北邮').map((e) => e.name), contains('北京邮电大学'));
    expect(
      directory.search('南工').map((e) => e.name),
      containsAll(['南昌工学院', '南京工业大学']),
    );
    expect(directory.search('北京大雪').map((e) => e.name), contains('北京大学'));
    expect(
      directory.search('beijingdaxuf').map((e) => e.name),
      contains('北京大学'),
    );
    expect(directory.search('不存在的合成学校'), isEmpty);
    expect(directory.search('z' * 101), isEmpty);
    expect(directory.search('', limit: 7), hasLength(7));
    expect(directory.search('北京', limit: 0), isEmpty);
  });

  test('ambiguous aliases remain separate and ties deterministic regardless of file order', () {
    final original = Map<String, dynamic>.from(
      (source['entries'] as List).first as Map,
    );
    final one = SchoolDirectoryEntry.fromJson({
      ...original,
      'name': '同名大学',
      'aliases': ['同大'],
      'pinyin': ['tongmingdaxue', 'tongda'],
    });
    final two = SchoolDirectoryEntry.fromJson({
      ...original,
      'id': 'moe:4111111111',
      'officialCode': '4111111111',
      'name': '同名大学',
      'province': '陕西省',
      'city': '西安市',
      'aliases': ['同大'],
      'pinyin': ['tongmingdaxue', 'tongda'],
    });
    final a = SchoolDirectory([one, two]);
    final b = SchoolDirectory([two, one]);
    expect(a.search('同大'), hasLength(2));
    expect(a.search('同大').map((e) => e.id), b.search('同大').map((e) => e.id));
    expect(a.search('陕西 同大').single.id, two.id);
    expect(one.regionLabel, '北京市');
    expect(two.regionLabel, '陕西省 · 西安市');
  });

  test(
    'packaged asset loads and searches while all HTTP clients are forbidden',
    () async {
      var networkCalls = 0;
      await HttpOverrides.runZoned(
        () async {
          final offline = await SchoolDirectory.load();
          expect(offline.entries, hasLength(3196));
          expect(offline.search('beida').first.name, '北京大学');
        },
        createHttpClient: (_) {
          networkCalls++;
          throw StateError('Network forbidden');
        },
      );
      expect(networkCalls, 0);
    },
  );

  test('3196-school search benchmark records host measurements only', () {
    const queries = ['北京', 'ncgxy', 'chongqing', '不存在的合成学校', '北京大雪'];
    for (var i = 0; i < 20; i++) {
      directory.search(
        queries[i % queries.length],
        limit: directory.entries.length,
      );
    }
    final times = <int>[];
    for (var i = 0; i < 100; i++) {
      final watch = Stopwatch()..start();
      directory.search(queries[i % queries.length]);
      times.add(watch.elapsedMicroseconds);
    }
    times.sort();
    final evidence = {
      'environment': 'Windows Flutter test host; not Android device',
      'schools': directory.entries.length,
      'samples': times.length,
      'queries': queries,
      'medianMicros': times[49],
      'p95Micros': times[94],
      'maxMicros': times.last,
    };
    Directory('build/school-directory-01').createSync(recursive: true);
    File('build/school-directory-01/search-performance.json')
        .writeAsStringSync(jsonEncode(evidence));
    // Deliberately no device latency assertion on a shared CI/development host.
    expect(times, hasLength(100));
  });
}
