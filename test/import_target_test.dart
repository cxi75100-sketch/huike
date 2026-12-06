import 'dart:async';

import 'package:huike_timetable/features/import/models/adapter_batch.dart';
import 'package:huike_timetable/features/import/services/course_repository.dart';
import 'package:huike_timetable/models/bell_schedule.dart';

import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:huike_timetable/core/database/app_database.dart';
import 'package:huike_timetable/core/database/database_provider.dart';
import 'package:huike_timetable/core/glass/glass_button.dart';
import 'package:huike_timetable/features/import/pages/import_preview_page.dart';
import 'package:huike_timetable/features/import/models/import_target.dart';
import 'package:huike_timetable/features/import/services/import_session.dart';
import 'package:huike_timetable/features/import/services/login_session_coordinator.dart';
import 'package:huike_timetable/features/schools/services/school_repository.dart';

class _BlockingCourses extends CourseRepository {
  _BlockingCourses(super.db);
  final pending = Completer<void>();
  @override
  Future<void> confirmImport({
    required String schoolId,
    required String semesterId,
    required AdapterImportBatch batch,
    required BellSchedule schedule,
    required SchoolRepository schoolRepository,
    required bool replaceSchedule,
    required bool applyConfig,
    bool Function()? isCurrent,
  }) async {
    await pending.future;
    await super.confirmImport(
      schoolId: schoolId,
      semesterId: semesterId,
      batch: batch,
      schedule: schedule,
      schoolRepository: schoolRepository,
      replaceSchedule: replaceSchedule,
      applyConfig: applyConfig,
      isCurrent: isCurrent,
    );
  }
}

void main() {
  late AppDatabase db;
  late SchoolRepository schools;
  late String a;
  late String b;
  late String termA;
  late String termB;
  late String otherTermA;
  late ProviderContainer container;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    schools = SchoolRepository(db);
    var schoolIndex = 0;
    Future<String> school(String name) async {
      final id = 'school-${schoolIndex++}';
      await db
          .into(db.schools)
          .insert(
            SchoolsCompanion.insert(
              id: id,
              displayName: name,
              createdAt: DateTime(2026),
            ),
          );
      return id;
    }

    a = await school('合成学校 A');
    b = await school('合成学校 B');
    var termIndex = 0;
    Future<String> term(String id, DateTime start) async {
      final termId = 'term-${termIndex++}';
      await db
          .into(db.semesters)
          .insert(
            SemestersCompanion.insert(
              id: termId,
              schoolId: id,
              firstWeekMondayIso: start.toIso8601String().substring(0, 10),
              totalWeeks: 20,
            ),
          );
      return termId;
    }

    termA = await term(a, DateTime(2026, 8, 31));
    otherTermA = await term(a, DateTime(2027, 2, 22));
    termB = await term(b, DateTime(2026, 8, 31));
    await schools.setActiveSchool(a);
    await schools.setActiveSemester(a, termA);
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  LoginTask readyPreview() {
    final coordinator = container.read(loginSessionCoordinatorProvider);
    final task = coordinator.create(
      target: ImportTarget(localSchoolId: a, semesterId: termA),
    );
    final session = container.read(importSessionProvider.notifier)
      ..startTask(task);
    final lease = coordinator.beginParse(task)!;
    session.beginAttempt(
      task: task,
      attemptId: 'fixture',
      adapterId: 'fixture',
      familyId: 'fixture',
      tokenRequired: true,
    );
    session.stageCourses(
      '[{"name":"合成导入课程","day":1,"startSection":1,"weeks":[1]}]',
      task: task,
      attemptId: 'fixture',
    );
    coordinator.endParse(task, lease, preview: true);
    session.complete(task: task, attemptId: 'fixture');
    return task;
  }

  Future<void> mount(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/preview',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('完成')),
        ),
        GoRoute(path: '/preview', builder: (_, _) => const ImportPreviewPage()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  }

  test('捕获只按指定学校选择学期，不读取另一所 activeSchool', () async {
    await schools.setActiveSchool(b);
    final target = (await captureImportTarget(db, a))!;
    expect(target.localSchoolId, a);
    expect(target.semesterId, termA);
    await schools.setActiveSemester(a, otherTermA);
    expect(target.semesterId, termA);
  });
  test('失效学期设置回退最近开始学期，与原 provider 一致', () async {
    await schools.setActiveSemester(a, 'missing');
    expect((await captureImportTarget(db, a))!.semesterId, otherTermA);
  });
  test('学校或学期不存在不凭空创建目标', () async {
    expect(await captureImportTarget(db, 'missing'), isNull);
    await (db.delete(db.semesters)..where((t) => t.schoolId.equals(a))).go();
    expect(await captureImportTarget(db, a), isNull);
  });

  testWidgets('切换学校和学期后预览和写入仍固定 A 原学期；重复点击只提交一次', (tester) async {
    final task = readyPreview();
    await mount(tester);
    await schools.setActiveSchool(b);
    await schools.setActiveSemester(a, otherTermA);
    await tester.pumpAndSettle();
    expect(find.textContaining('导入目标：合成学校 A'), findsOneWidget);
    expect(find.textContaining('2026-08-31'), findsOneWidget);
    final button = tester.widget<GlassButton>(
      find.widgetWithText(GlassButton, '确认写入 1 门课程'),
    );
    button.onPressed!();
    button.onPressed!();
    await tester.pumpAndSettle();
    final courses = await db.select(db.courseEntries).get();
    expect(courses, hasLength(1));
    expect(courses.single.schoolId, a);
    expect(courses.single.semesterId, termA);
    expect(task.phase, LoginTaskPhase.completed);
    expect(container.read(importSessionProvider).normalized, isNull);
    await unmount(tester);
  });

  for (final missing in ['school', 'term', 'ownership']) {
    testWidgets('预览目标失效 $missing 禁止旧按钮写入并保持原数据', (tester) async {
      readyPreview();
      await mount(tester);
      final button = tester.widget<GlassButton>(
        find.widgetWithText(GlassButton, '确认写入 1 门课程'),
      );
      if (missing == 'school') {
        await (db.delete(db.schools)..where((t) => t.id.equals(a))).go();
      } else if (missing == 'term') {
        await (db.delete(db.semesters)..where((t) => t.id.equals(termA))).go();
      } else {
        await (db.update(db.semesters)..where((t) => t.id.equals(termA))).write(
          SemestersCompanion(schoolId: Value(b)),
        );
      }
      // Call the saved callback before stream-driven rebuild: repository must validate again.
      button.onPressed!();
      await tester.pumpAndSettle();
      expect(await db.select(db.courseEntries).get(), isEmpty);
      expect(find.text('没有可预览的导入数据'), findsOneWidget);
      await unmount(tester);
    });
  }

  testWidgets('写入等待期间返回不留 writing 忙态，不写库且可重试解析', (tester) async {
    container.dispose();
    final repository = _BlockingCourses(db);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        courseRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final task = readyPreview();
    await mount(tester);
    tester
        .widget<GlassButton>(find.widgetWithText(GlassButton, '确认写入 1 门课程'))
        .onPressed!();
    await tester.pump();
    expect(task.phase, LoginTaskPhase.writing);
    await tester.pumpWidget(const SizedBox());
    repository.pending.complete();
    await tester.pumpAndSettle();
    expect(await db.select(db.courseEntries).get(), isEmpty);
    expect(task.phase, LoginTaskPhase.preview);
    final coordinator = container.read(loginSessionCoordinatorProvider);
    final lease = coordinator.beginParse(task);
    expect(lease, isNotNull);
    coordinator.endParse(task, lease!);
    await unmount(tester);
  });

  testWidgets('旧预览按钮在新任务创建后不能提交或清掉新会话', (tester) async {
    readyPreview();
    await mount(tester);
    final button = tester.widget<GlassButton>(
      find.widgetWithText(GlassButton, '确认写入 1 门课程'),
    );
    final next = container
        .read(loginSessionCoordinatorProvider)
        .create(
          target: ImportTarget(localSchoolId: b, semesterId: termB),
        );
    container.read(importSessionProvider.notifier).startTask(next);
    final snapshot = container.read(importSessionProvider);
    button.onPressed!();
    await tester.pumpAndSettle();
    expect(await db.select(db.courseEntries).get(), isEmpty);
    expect(container.read(importSessionProvider), same(snapshot));
    await unmount(tester);
  });
}
