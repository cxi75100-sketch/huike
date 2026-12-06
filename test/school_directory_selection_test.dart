import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/core/database/app_database.dart';
import 'package:huike_timetable/features/import/services/login_session_coordinator.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_directory_selection.dart';
import 'package:huike_timetable/features/schools/services/school_repository.dart';

void main() {
  late AppDatabase db;
  late SchoolDirectory directory;
  late SchoolDirectorySelection selection;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    directory = SchoolDirectory.decode(
      File(schoolDirectoryAsset).readAsStringSync(),
    );
    selection = SchoolDirectorySelection(db);
  });
  tearDown(() async => db.close());

  Future<void> local(String id, String name) async {
    await db
        .into(db.schools)
        .insert(
          SchoolsCompanion.insert(
            id: id,
            displayName: name,
            loginUrl: const Value('https://manual.example.edu.cn/login'),
            createdAt: DateTime(2026),
            acceptedHostsJson: const Value('["manual.example.edu.cn"]'),
          ),
        );
    await db
        .into(db.semesters)
        .insert(
          SemestersCompanion.insert(
            id: 'term-$id',
            schoolId: id,
            firstWeekMondayIso: '2026-09-07',
            totalWeeks: 20,
          ),
        );
  }

  test(
    'loading/searching the public directory never inserts user school rows',
    () async {
      await local('legacy', '历史合成学校');
      await db.setSetting('active_school_id', 'legacy');
      expect(directory.search('北京大学'), isNotEmpty);
      expect(
        await selection.findExisting(directory.search('北京大学').first),
        isNull,
      );
      expect((await db.select(db.schools).get()).single.id, 'legacy');
      expect((await db.select(db.semesters).get()).single.id, 'term-legacy');
      expect(await db.settingValue('active_school_id'), 'legacy');
      expect(db.schemaVersion, 3);
    },
  );

  test(
    'explicit binding preserves legacy local ID, URL and fixed ImportTarget',
    () async {
      await local('legacy-pku', '北京大学');
      final entry = directory.search('北京大学').first;
      final existing = await selection.findExisting(entry);
      expect(existing?.id, 'legacy-pku');
      expect(
        await db.settingValue(
          SchoolDirectorySelection.bindingKey('legacy-pku'),
        ),
        '',
      );
      await selection.bind('legacy-pku', entry);
      expect(
        await db.settingValue(
          SchoolDirectorySelection.bindingKey('legacy-pku'),
        ),
        entry.id,
      );
      final target = await captureImportTarget(db, 'legacy-pku');
      expect(target?.localSchoolId, 'legacy-pku');
      expect(target?.semesterId, 'term-legacy-pku');
      expect(
        (await selection.findExisting(entry))?.loginUrl,
        'https://manual.example.edu.cn/login',
      );
      expect(await db.select(db.schools).get(), hasLength(1));
    },
  );

  test(
    'ambiguous legacy names do not silently select or overwrite a profile',
    () async {
      await local('one', '北京大学');
      await local('two', '北京大学');
      final entry = directory.search('北京大学').first;
      expect(await selection.findExisting(entry), isNull);
      await selection.bind('two', entry);
      expect((await selection.findExisting(entry))?.id, 'two');
      expect(await db.select(db.schools).get(), hasLength(2));
    },
  );

  test('fuzzy names, conflicting bindings and missing local rows never bind automatically', () async {
    final pku = directory.search('北京大学').first;
    final cqu = directory.search('重庆大学').first;
    await local('short-name', '北大');
    expect(await selection.findExisting(pku), isNull);
    await expectLater(selection.bind('short-name', pku), throwsStateError);
    await expectLater(selection.bind('missing', pku), throwsStateError);
    await local('conflict', '北京大学');
    await db.setSetting(
      SchoolDirectorySelection.bindingKey('conflict'),
      cqu.id,
    );
    expect(await selection.findExisting(pku), isNull);
  });

  test('manual HTTP/HTTPS address remains user controlled and binding adds no host trust', () async {
    await local('pku', '北京大学');
    final entry = directory.search('北京大学').first;
    await selection.bind('pku', entry);
    var row = (await db.select(db.schools).get()).single;
    expect(row.acceptedHostsJson, '["manual.example.edu.cn"]');
    await SchoolRepository(db).updateLoginUrl(
      'pku',
      Uri.parse('http://changed.example.edu.cn:8080/login'),
    );
    row = (await db.select(db.schools).get()).single;
    expect(row.loginUrl, 'http://changed.example.edu.cn:8080/login');
    expect(
      await db.settingValue(SchoolDirectorySelection.bindingKey('pku')),
      entry.id,
    );
  });
}
