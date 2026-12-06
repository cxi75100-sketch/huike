import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/app.dart';
import 'package:huike_timetable/core/database/app_database.dart';
import 'package:huike_timetable/core/database/database_provider.dart';
import 'package:huike_timetable/core/glass/glass_form.dart';
import 'package:huike_timetable/core/router/app_router.dart';
import 'package:huike_timetable/core/theme/app_theme.dart';
import 'package:huike_timetable/features/import/pages/import_web_page.dart';
import 'package:huike_timetable/features/import/services/login_session_coordinator.dart';
import 'package:huike_timetable/features/schools/pages/school_directory_page.dart';
import 'package:huike_timetable/features/schools/services/adapter_catalog.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_directory_selection.dart';
import 'package:huike_timetable/features/schools/services/school_endpoint_directory.dart';
import 'package:huike_timetable/models/course.dart';
import 'package:huike_timetable/models/semester.dart';
import 'package:huike_timetable/features/schools/services/school_repository.dart';
import 'package:huike_timetable/features/schools/models/school_directory_entry.dart';

import 'fixtures/searchable_endpoints.dart';

class _RejectBinding extends SchoolDirectorySelection {
  _RejectBinding(super.db);
  @override
  Future<void> bind(String localSchoolId, SchoolDirectoryEntry entry) async {
    throw StateError('Synthetic binding failure');
  }
}

class _RejectSemester extends SchoolRepository {
  _RejectSemester(super.db);
  @override
  Future<Semester> createSemester({
    required String schoolId,
    required DateTime firstWeekMonday,
    required int totalWeeks,
  }) async {
    await super.createSemester(
      schoolId: schoolId,
      firstWeekMonday: firstWeekMonday,
      totalWeeks: totalWeeks,
    );
    throw StateError('Synthetic semester failure');
  }
}

void main() {
  late AppDatabase db;
  late SchoolDirectory directory;
  var qaFontLoaded = false;
  setUpAll(() async {
    // QA-only fonts; do not add these licensed OS files to the app or repo.
    final chinese = File('C:/Windows/Fonts/msyh.ttc');
    final icons = File(
      'D:/Tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (chinese.existsSync() && icons.existsSync()) {
      await (FontLoader('DirectoryQA')..addFont(
            Future.value(ByteData.sublistView(chinese.readAsBytesSync())),
          ))
          .load();
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icons.readAsBytesSync())),
          ))
          .load();
      qaFontLoaded = true;
    }
  });
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    directory = SchoolDirectory.decode(
      File(schoolDirectoryAsset).readAsStringSync(),
    );
  });
  tearDown(() async => db.close());

  Future<void> local(String id, String name, {String url = ''}) async {
    await db
        .into(db.schools)
        .insert(
          SchoolsCompanion.insert(
            id: id,
            displayName: name,
            loginUrl: Value(url),
            createdAt: DateTime(2026),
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
    await db
        .into(db.courseEntries)
        .insert(
          CourseEntriesCompanion.insert(
            id: 'course-$id',
            schoolId: id,
            semesterId: 'term-$id',
            source: CourseSource.manual,
            name: '合成课程',
            weekday: 1,
            startSection: 1,
            endSection: 2,
            weeksJson: '[1,2]',
          ),
        );
  }

  void viewport(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double scale = 1,
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<ProviderContainer> app(
    WidgetTester tester, {
    bool rejectBinding = false,
    bool rejectSemester = false,
    bool noEndpoints = false,
  }) async {
    viewport(tester);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        if (rejectSemester)
          schoolRepositoryProvider.overrideWithValue(_RejectSemester(db)),
        if (rejectBinding)
          schoolDirectorySelectionProvider.overrideWithValue(
            _RejectBinding(db),
          ),
        schoolDirectoryProvider.overrideWith((ref) async => directory),
        schoolEndpointDirectoryProvider.overrideWith(
          (ref) async => noEndpoints
              ? SchoolEndpointDirectory(
                  [],
                  directoryIds: directory.entries.map((e) => e.id).toSet(),
                )
              : pickerEndpoints(directory),
        ),
        adapterCatalogProvider.overrideWith(
          (ref) async => const AdapterCatalog(entries: []),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const HuikeApp()),
    );
    await tester.pumpAndSettle();
    container.read(appRouterProvider).push('/import');
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField).last, query);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String name) async {
    await tester.tap(find.text('选择学校'));
    await tester.pumpAndSettle();
    await search(tester, name);
    await tester.tap(find.widgetWithText(ListTile, name).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('手动输入教务网址').last);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'first screen searches; selected known endpoint only asks semester',
    (tester) async {
      await app(tester);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('创建学校'), findsNothing);
      await search(tester, '北京大学');
      await tester.tap(find.widgetWithText(ListTile, '北京大学'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('合成入口'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('使用所选入口'));
      await tester.pumpAndSettle();
      expect(find.text('设置学期'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(await db.select(db.schools).get(), isEmpty);
      await tester.tap(find.text('继续'));
      await tester.pumpAndSettle();
      expect((await db.select(db.schools).get()).single.displayName, '北京大学');
      expect(find.text('确认并进入教务登录'), findsOneWidget);
    },
  );

  testWidgets(
    'no trusted endpoints still allows local school without URL or binding',
    (tester) async {
      await app(tester, noEndpoints: true);
      await tester.tap(find.text('选择学校'));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNothing);
      await tester.tap(find.text('找不到我的学校？手动添加'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('创建学校'));
      await tester.pumpAndSettle();
      expect(find.text('学校名称不能为空'), findsOneWidget);
      expect(await db.select(db.schools).get(), isEmpty);
      await tester.enterText(find.byType(TextField).first, '无入口合成学校');
      await tester.tap(find.text('创建学校'));
      await tester.pumpAndSettle();
      final row = (await db.select(db.schools).get()).single;
      expect(row.loginUrl, '');
      expect(
        await db.settingValue(SchoolDirectorySelection.bindingKey(row.id)),
        '',
      );
      expect(await db.select(db.semesters).get(), hasLength(1));
    },
  );

  testWidgets(
    'free creation without URL retains old data and creates no public binding',
    (tester) async {
      await local('old', '历史未收录大学', url: 'https://old.example/login');
      await db.setSetting('active_school_id', 'old');
      await app(tester);
      await tester.tap(find.text('选择学校'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('找不到我的学校？手动添加'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '合成自由大学');
      await tester.tap(find.text('创建学校'));
      await tester.pumpAndSettle();
      final rows = await db.select(db.schools).get();
      final school = rows.singleWhere((e) => e.id != 'old');
      expect(school.id, startsWith('school-'));
      expect(school.loginUrl, '');
      expect(school.adapterId, '');
      expect(
        await db.settingValue(SchoolDirectorySelection.bindingKey(school.id)),
        '',
      );
      expect(await db.select(db.semesters).get(), hasLength(2));
      expect(await db.select(db.sectionTimeEntries).get(), isNotEmpty);
      expect((await db.select(db.courseEntries).get()).single.id, 'course-old');
      expect(
        rows.singleWhere((e) => e.id == 'old').loginUrl,
        'https://old.example/login',
      );
      expect(await db.settingValue('active_school_id'), school.id);
      expect(
        (await captureImportTarget(db, school.id))?.localSchoolId,
        school.id,
      );
      expect(find.text('确认并进入教务登录'), findsOneWidget);
    },
  );

  testWidgets('free creation semester failure rolls back all writes', (
    tester,
  ) async {
    await local('old', '历史大学');
    await db.setSetting('active_school_id', 'old');
    await app(tester, rejectSemester: true);
    await tester.tap(find.text('选择学校'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('找不到我的学校？手动添加'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '合成自由大学');
    await tester.tap(find.text('创建学校'));
    await tester.pumpAndSettle();
    expect(find.textContaining('创建失败'), findsOneWidget);
    expect((await db.select(db.schools).get()).single.id, 'old');
    expect((await db.select(db.semesters).get()).single.id, 'term-old');
    expect(await db.select(db.sectionTimeEntries).get(), isEmpty);
    expect(await db.settingValue('active_school_id'), 'old');
    expect(await db.settingValue('active_semester:old'), '');
    expect(await db.select(db.settings).get(), hasLength(1));
  });

  testWidgets(
    'manual invalid URL blocks creation and narrow keyboard CTA stays visible',
    (tester) async {
      await app(tester);
      await tester.tap(find.text('选择学校'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('找不到我的学校？手动添加'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '合成大学');
      await tester.enterText(
        find.byType(TextField).last,
        'file://invalid.example/login',
      );
      await tester.tap(find.text('创建学校'));
      await tester.pumpAndSettle();
      expect(find.text('只支持 http:// 或 https:// 开头的网址'), findsOneWidget);
      expect(await db.select(db.schools).get(), isEmpty);
      tester.view.physicalSize = const Size(320, 568);
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text('创建学校')).dy, lessThan(348));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'first import searches/selects/reselects without writing until creation',
    (tester) async {
      await app(tester);
      await choose(tester, '北京大学');
      expect(
        tester
            .widget<GlassTextField>(find.byType(GlassTextField).first)
            .controller!
            .text,
        '北京大学',
      );
      expect(find.text('你仍可手动输入学校教务系统网址。'), findsOneWidget);
      expect(await db.select(db.schools).get(), isEmpty);
      await tester.enterText(
        find.byType(TextField).last,
        'https://first.example.edu.cn',
      );
      await choose(tester, '重庆大学');
      expect(
        tester
            .widget<GlassTextField>(find.byType(GlassTextField).first)
            .controller!
            .text,
        '重庆大学',
      );
      expect(
        tester
            .widget<GlassTextField>(find.byType(GlassTextField).last)
            .controller!
            .text,
        '',
      );
      expect(await db.select(db.schools).get(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cancel/back preserve edited name/URL and do not create a school',
    (tester) async {
      await app(tester);
      await tester.tap(find.text('找不到我的学校？手动添加'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '合成手动大学');
      await tester.enterText(
        find.byType(TextField).last,
        'https://manual.example.edu.cn',
      );
      for (final cancel in [true, false]) {
        await tester.tap(find.text('选择学校'));
        await tester.pumpAndSettle();
        await search(tester, '北大');
        if (cancel) {
          await tester.tap(find.text('取消'));
        } else {
          await tester.pageBack();
        }
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<GlassTextField>(find.byType(GlassTextField).first)
              .controller!
              .text,
          '合成手动大学',
        );
        expect(
          tester
              .widget<GlassTextField>(find.byType(GlassTextField).last)
              .controller!
              .text,
          'https://manual.example.edu.cn',
        );
        expect(await db.select(db.schools).get(), isEmpty);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty result opens free creation and cancellation preserves old profile',
    (tester) async {
      await local('old', '历史合成大学', url: 'https://old.example.edu.cn');
      await db.setSetting('active_school_id', 'old');
      await app(tester);
      await tester.tap(find.text('选择学校'));
      await tester.pumpAndSettle();
      await search(tester, '不存在的合成学校');
      expect(find.text('暂未找到已收录教务入口的学校。'), findsOneWidget);
      await tester.tap(find.text('找不到我的学校？手动添加'));
      await tester.pumpAndSettle();
      expect(find.text('创建学校'), findsOneWidget);
      expect(
        tester
            .widget<GlassTextField>(find.byType(GlassTextField).first)
            .controller!
            .text,
        '',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(await db.settingValue('active_school_id'), 'old');
      expect(await db.select(db.schools).get(), hasLength(1));
    },
  );

  testWidgets(
    'select existing school/reselect resets consent and keeps old courses/URLs/IDs',
    (tester) async {
      await local('pku', '北京大学', url: 'https://pku-fixture.example.edu.cn');
      await local('cqu', '重庆大学', url: 'https://cqu-fixture.example.edu.cn');
      await db.setSetting('active_school_id', 'pku');
      await app(tester);
      await tester.tap(find.widgetWithText(ListTile, '已保存的学校'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('我确认以上地址是我学校自己的教务系统'));
      await tester.pumpAndSettle();
      await choose(tester, '重庆大学');
      expect(await db.settingValue('active_school_id'), 'cqu');
      expect(
        tester
            .widget<GlassTextField>(find.byType(GlassTextField))
            .controller!
            .text,
        'https://cqu-fixture.example.edu.cn',
      );
      expect(
        tester.widget<GlassToggleRow>(find.byType(GlassToggleRow)).value,
        isFalse,
      );
      expect(
        await db.settingValue(SchoolDirectorySelection.bindingKey('cqu')),
        'moe:4150010611',
      );
      await choose(tester, '北京大学');
      expect(await db.settingValue('active_school_id'), 'pku');
      expect(await db.select(db.schools).get(), hasLength(2));
      expect(await db.select(db.courseEntries).get(), hasLength(2));
      expect((await captureImportTarget(db, 'pku'))?.semesterId, 'term-pku');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'existing import cancel and new-school form back keep active profile and courses',
    (tester) async {
      await local('old', '历史合成学校', url: 'https://old.example.edu.cn');
      await db.setSetting('active_school_id', 'old');
      await app(tester);
      await tester.tap(find.widgetWithText(ListTile, '已保存的学校'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('选择学校'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await choose(tester, '北京大学');
      expect(find.text('创建学校'), findsOneWidget);
      expect(await db.select(db.schools).get(), hasLength(1));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(await db.settingValue('active_school_id'), 'old');
      expect(await db.select(db.courseEntries).get(), hasLength(1));
      expect(
        tester
            .widget<GlassTextField>(find.byType(GlassTextField))
            .controller!
            .text,
        'https://old.example.edu.cn',
      );
    },
  );

  testWidgets(
    'new selected school requires explicit form creation and retains legacy data',
    (tester) async {
      await local('old', '历史合成学校', url: 'https://old.example.edu.cn');
      await db.setSetting('active_school_id', 'old');
      await app(tester);
      await choose(tester, '北京大学');
      await tester.enterText(
        find.byType(TextField).last,
        'http://manual.example.edu.cn:8080/login',
      );
      await tester.tap(find.text('创建学校'));
      await tester.pumpAndSettle();
      expect(find.text('确认并进入教务登录'), findsOneWidget);
      final rows = await db.select(db.schools).get();
      expect(rows, hasLength(2));
      final newSchool = rows.singleWhere((s) => s.displayName == '北京大学');
      expect(newSchool.id, isNot('moe:4111010001'));
      expect(newSchool.loginUrl, 'http://manual.example.edu.cn:8080/login');
      expect(
        await db.settingValue(
          SchoolDirectorySelection.bindingKey(newSchool.id),
        ),
        'moe:4111010001',
      );
      expect(
        (await captureImportTarget(db, newSchool.id))?.localSchoolId,
        newSchool.id,
      );
      expect(await db.select(db.courseEntries).get(), hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'changing selected name drops public binding without guessing identity',
    (tester) async {
      await app(tester);
      await choose(tester, '北京大学');
      await tester.enterText(find.byType(TextField).first, '合成手动学校');
      await tester.tap(find.text('创建学校'));
      await tester.pumpAndSettle();
      final row = (await db.select(db.schools).get()).single;
      expect(
        await db.settingValue(SchoolDirectorySelection.bindingKey(row.id)),
        '',
      );
      expect(row.displayName, '合成手动学校');
    },
  );

  testWidgets(
    'manual address still uses the existing HTTP consent and fixed-target WebView route',
    (tester) async {
      await local('pku', '北京大学');
      await db.setSetting('active_school_id', 'pku');
      await app(tester);
      await choose(tester, '北京大学');
      await tester.enterText(
        find.byType(TextField),
        'http://manual.example.edu.cn:8080/login',
      );
      await tester.tap(find.text('我确认以上地址是我学校自己的教务系统'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认并进入教务登录'));
      await tester.pumpAndSettle();
      expect(find.textContaining('明文 HTTP'), findsOneWidget);
      await tester.tap(find.text('继续'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // Reuse the existing route-test boundary: no native WebView in widget tests.
      expect('${tester.takeException()}', contains('InAppWebViewPlatform'));
      final page = tester.widget<ImportWebPage>(find.byType(ImportWebPage));
      expect(page.initialUrl, 'http://manual.example.edu.cn:8080/login');
      expect(page.localSchoolId, 'pku');
      expect(page.target?.localSchoolId, 'pku');
      expect(page.target?.semesterId, 'term-pku');
      expect(
        (await db.select(db.schools).get()).single.loginUrl,
        page.initialUrl,
      );
    },
  );

  testWidgets(
    'binding failure rolls back new school/semester/section times and active ID',
    (tester) async {
      await local('old', '历史合成学校');
      await db.setSetting('active_school_id', 'old');
      await app(tester, rejectBinding: true);
      await choose(tester, '北京大学');
      await tester.tap(find.text('创建学校'));
      await tester.pumpAndSettle();
      expect(find.textContaining('创建失败'), findsOneWidget);
      expect((await db.select(db.schools).get()).single.id, 'old');
      expect((await db.select(db.semesters).get()).single.id, 'term-old');
      expect((await db.select(db.courseEntries).get()).single.id, 'course-old');
      expect(await db.select(db.sectionTimeEntries).get(), isEmpty);
      expect(await db.settingValue('active_school_id'), 'old');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'edited manual URL requires fresh consent after directory selection',
    (tester) async {
      await local('pku', '北京大学');
      await db.setSetting('active_school_id', 'pku');
      await app(tester);
      await choose(tester, '北京大学');
      await tester.enterText(
        find.byType(TextField),
        'https://one.example.edu.cn',
      );
      await tester.tap(find.text('我确认以上地址是我学校自己的教务系统'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<GlassToggleRow>(find.byType(GlassToggleRow)).value,
        isTrue,
      );
      await tester.enterText(
        find.byType(TextField),
        'https://two.example.edu.cn',
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<GlassToggleRow>(find.byType(GlassToggleRow)).value,
        isFalse,
      );
      expect((await db.select(db.schools).get()).single.loginUrl, '');
    },
  );

  testWidgets('directory read failure has retry and manual fallback', (
    tester,
  ) async {
    viewport(tester);
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          schoolDirectoryProvider.overrideWith((ref) async {
            if (attempts++ == 0) throw const FormatException('Fixture failure');
            return directory;
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const SchoolDirectoryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('学校入口列表暂时无法读取'), findsOneWidget);
    expect(find.text('找不到我的学校？手动添加'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    await search(tester, 'beida');
    expect(find.widgetWithText(ListTile, '北京大学'), findsOneWidget);
  });

  testWidgets('loading remains cancellable', (tester) async {
    final pending = Completer<SchoolDirectory>();
    viewport(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          schoolDirectoryProvider.overrideWith((ref) => pending.future),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => chooseDirectorySchool(context),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('打开'), findsOneWidget);
    pending.complete(directory);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'narrow/large text/keyboard ${dark ? 'dark' : 'light'} search layout',
      (tester) async {
        viewport(tester, size: const Size(320, 568), scale: 1.5);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              schoolDirectoryProvider.overrideWith((ref) async => directory),
              schoolEndpointDirectoryProvider.overrideWith(
                (ref) async => pickerEndpoints(directory),
              ),
            ],
            child: MaterialApp(
              theme: () {
                final theme = dark ? AppTheme.dark() : AppTheme.light();
                return qaFontLoaded
                    ? theme.copyWith(
                        textTheme: theme.textTheme.apply(
                          fontFamily: 'DirectoryQA',
                        ),
                        primaryTextTheme: theme.primaryTextTheme.apply(
                          fontFamily: 'DirectoryQA',
                        ),
                        appBarTheme: theme.appBarTheme.copyWith(
                          titleTextStyle: theme.appBarTheme.titleTextStyle
                              ?.copyWith(fontFamily: 'DirectoryQA'),
                        ),
                        listTileTheme: theme.listTileTheme.copyWith(
                          titleTextStyle: theme.listTileTheme.titleTextStyle
                              ?.copyWith(fontFamily: 'DirectoryQA'),
                          subtitleTextStyle: theme
                              .listTileTheme
                              .subtitleTextStyle
                              ?.copyWith(fontFamily: 'DirectoryQA'),
                        ),
                        textButtonTheme: TextButtonThemeData(
                          style: theme.textButtonTheme.style?.copyWith(
                            textStyle: const WidgetStatePropertyAll(
                              TextStyle(
                                fontFamily: 'DirectoryQA',
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      )
                    : theme;
              }(),
              home: RepaintBoundary(
                key: const ValueKey('directory-capture'),
                child: const SchoolDirectoryPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await search(tester, '北大');
        expect(find.textContaining('找不到我的学校？'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('directory-capture')),
        );
        await tester.runAsync(() async {
          final pixels = await boundary.toImage();
          final bytes = await pixels.toByteData(format: ui.ImageByteFormat.png);
          await Directory('build/school-directory-refine-01')
              .create(recursive: true);
          await File(
            'build/school-directory-refine-01/ui-${dark ? 'dark' : 'light'}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          pixels.dispose();
        });
        tester.view.viewInsets = const FakeViewPadding(bottom: 220);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final manual = find.textContaining('找不到我的学校？');
        expect(tester.getBottomLeft(manual).dy, lessThan(348));
      },
    );
  }

  testWidgets(
    'iOS import keeps the prior manual flow without directory entry',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await app(tester);
      expect(find.text('选择学校'), findsNothing);
      expect(find.widgetWithText(TextField, '学校名称（必填）'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
