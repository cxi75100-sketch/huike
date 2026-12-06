// Synthetic endpoints only: no real university authentication or import proof.
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/app.dart';
import 'package:huike_timetable/core/database/app_database.dart';
import 'package:huike_timetable/core/database/database_provider.dart';
import 'package:huike_timetable/core/glass/glass_form.dart';
import 'package:huike_timetable/core/router/app_router.dart';
import 'package:huike_timetable/core/theme/app_theme.dart';
import 'package:huike_timetable/features/import/pages/import_web_page.dart';
import 'package:huike_timetable/features/schools/models/school_endpoint_entry.dart';
import 'package:huike_timetable/features/schools/pages/school_directory_page.dart';
import 'package:huike_timetable/features/schools/pages/school_endpoint_page.dart';
import 'package:huike_timetable/features/schools/services/adapter_catalog.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_endpoint_directory.dart';

const _pku = 'moe:4111010001';
final _clock = DateTime.utc(2026, 10, 12);
SchoolEndpointEntry _endpoint(String id, {bool http = false}) {
  final url = '${http ? 'http' : 'https'}://official.example/$id';
  return SchoolEndpointEntry(
    endpointId: id,
    directoryId: _pku,
    url: url,
    displayName: '合成入口$id',
    sourceUrl: 'https://official.example/sources',
    sourceType: SchoolEndpointSourceType.officialDirect,
    verifiedAt: _clock,
    lastCheckedAt: _clock,
    status: SchoolEndpointStatus.verified,
    accessNotes: const ['合成校园网提示'],
    evidence: SchoolEndpointEvidence(
      method: 'officialPageLink',
      publishedUrl: url,
      relation: '合成官方链接',
      sourceAvailable: true,
    ),
  );
}

void main() {
  late AppDatabase db;
  late SchoolDirectory schools;
  late SchoolEndpointDirectory endpoints;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    schools = SchoolDirectory.decode(
      File(schoolDirectoryAsset).readAsStringSync(),
    );
    endpoints = SchoolEndpointDirectory(
      [_endpoint('one'), _endpoint('two', http: true)],
      directoryIds: schools.entries.map((e) => e.id).toSet(),
      trustedSourceHosts: const {
        _pku: {'official.example'},
      },
      now: _clock,
    );
  });
  tearDown(() => db.close());

  Future<void> seed() async {
    await db
        .into(db.schools)
        .insert(
          SchoolsCompanion.insert(
            id: 'old',
            displayName: '北京大学',
            loginUrl: const Value('https://old.example/login'),
            createdAt: _clock,
          ),
        );
    await db
        .into(db.semesters)
        .insert(
          SemestersCompanion.insert(
            id: 'old-term',
            schoolId: 'old',
            firstWeekMondayIso: '2026-09-07',
            totalWeeks: 20,
          ),
        );
    await db.setSetting('active_school_id', 'old');
  }

  Future<void> app(
    WidgetTester tester, {
    bool import = false,
    Future<SchoolEndpointDirectory> Function()? loader,
  }) async {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        schoolDirectoryProvider.overrideWith((ref) async => schools),
        schoolEndpointDirectoryProvider.overrideWith(
          (ref) => loader?.call() ?? Future.value(endpoints),
        ),
        adapterCatalogProvider.overrideWith(
          (ref) async => const AdapterCatalog(entries: []),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: import
            ? const HuikeApp()
            : MaterialApp(
                theme: AppTheme.light(),
                home: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => chooseDirectorySchool(context),
                    child: const Text('打开'),
                  ),
                ),
              ),
      ),
    );
    await tester.pumpAndSettle();
    if (import) {
      container.read(appRouterProvider).push('/import');
      await tester.pumpAndSettle();
    }
  }

  Future<void> school(
    WidgetTester tester,
    String name, {
    bool import = false,
  }) async {
    await tester.tap(find.text(import ? '选择学校' : '打开'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, name);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, name).first);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String id) async {
    await tester.tap(find.text('合成入口$id'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('使用所选入口'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'synthetic multiple endpoints show evidence and require explicit selection',
    (tester) async {
      await app(tester);
      await school(tester, '北京大学');
      expect(find.text('合成入口one'), findsOneWidget);
      expect(find.text('合成入口two'), findsOneWidget);
      expect(
        find.text('来源：https://official.example/sources'),
        findsNWidgets(2),
      );
      expect(find.text('合成校园网提示'), findsNWidgets(2));
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(await db.select(db.schools).get(), isEmpty);
      await tester.tap(find.text('合成入口two'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      await tester.tap(find.text('使用所选入口'));
      await tester.pumpAndSettle();
      expect(find.text('打开'), findsOneWidget);
      expect(await db.select(db.schools).get(), isEmpty);
    },
  );
  testWidgets(
    'endpoint cancel/back keeps search and permits different school manual fallback',
    (tester) async {
      await app(tester);
      await school(tester, '北京大学');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '北京大学',
      );
      await tester.tap(find.widgetWithText(ListTile, '北京大学'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '重庆大学');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, '重庆大学'), findsNothing);
      expect(find.text('合成入口one'), findsNothing);
      await tester.tap(find.text('找不到我的学校？手动添加'));
      await tester.pumpAndSettle();
      expect(find.text('打开'), findsOneWidget);
      expect(await db.select(db.schools).get(), isEmpty);
    },
  );
  testWidgets(
    'failed endpoint load offers manual fallback without database changes',
    (tester) async {
      await seed();
      await app(
        tester,
        loader: () async => throw const FormatException('synthetic failure'),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(find.text('学校入口列表暂时无法读取'), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
      await tester.tap(find.text('找不到我的学校？手动添加'));
      await tester.pumpAndSettle();
      expect(
        (await db.select(db.schools).get()).single.loginUrl,
        'https://old.example/login',
      );
      expect((await db.select(db.semesters).get()).single.id, 'old-term');
    },
  );
  testWidgets('endpoint loading cancel ignores late future completion', (
    tester,
  ) async {
    final future = Completer<SchoolEndpointDirectory>();
    await app(tester);
    // Replace only the endpoint provider through a fresh scope before opening.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          schoolDirectoryProvider.overrideWith((ref) async => schools),
          schoolEndpointDirectoryProvider.overrideWith((ref) => future.future),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      SchoolEndpointPage(school: schools.entries.first),
                ),
              ),
              child: const Text('打开加载入口'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开加载入口'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    future.complete(endpoints);
    await tester.pumpAndSettle();
    expect(find.text('打开加载入口'), findsOneWidget);
    expect(await db.select(db.schools).get(), isEmpty);
    expect(await db.select(db.semesters).get(), isEmpty);
    expect(tester.takeException(), isNull);
  });
  for (final action in ['取消', '保留当前网址', '使用所选入口']) {
    testWidgets(
      'old URL conflict $action preserves persisted school and semester',
      (tester) async {
        await seed();
        await app(tester, import: true);
        await school(tester, '北京大学', import: true);
        await pick(tester, 'one');
        expect(find.text('选择教务网址'), findsOneWidget);
        await tester.tap(find.text(action).last);
        await tester.pumpAndSettle();
        if (action == '取消') {
          expect(find.text('学校名称、简称或拼音'), findsOneWidget);
          expect(
            (await db.select(db.schools).get()).single.loginUrl,
            'https://old.example/login',
          );
          return;
        }
        final field = tester.widget<GlassTextField>(
          find.byType(GlassTextField),
        );
        expect(
          field.controller!.text,
          action == '使用所选入口'
              ? 'https://official.example/one'
              : 'https://old.example/login',
        );
        expect(
          (await db.select(db.schools).get()).single.loginUrl,
          'https://old.example/login',
        );
        expect((await db.select(db.semesters).get()).single.id, 'old-term');
        expect(await db.select(db.courseEntries).get(), isEmpty);
      },
    );
  }
  testWidgets(
    'HTTP endpoint still prompts risk before fixed-target WebView route',
    (tester) async {
      await seed();
      await app(tester, import: true);
      await school(tester, '北京大学', import: true);
      await pick(tester, 'two');
      await tester.tap(find.text('使用所选入口'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('我确认以上地址是我学校自己的教务系统'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认并进入教务登录'));
      await tester.pumpAndSettle();
      expect(find.textContaining('明文 HTTP'), findsOneWidget);
      expect(
        (await db.select(db.schools).get()).single.loginUrl,
        'https://old.example/login',
      );
      await tester.tap(find.text('继续'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect('${tester.takeException()}', contains('InAppWebViewPlatform'));
      final page = tester.widget<ImportWebPage>(find.byType(ImportWebPage));
      expect(page.initialUrl, 'http://official.example/two');
      expect(page.localSchoolId, 'old');
      expect(page.target?.semesterId, 'old-term');
    },
  );
}
