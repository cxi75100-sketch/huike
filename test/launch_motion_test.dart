import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/app.dart';
import 'package:huike_timetable/core/database/app_database.dart';
import 'package:huike_timetable/core/database/database_provider.dart';
import 'package:huike_timetable/core/glass/glass_motion.dart';
import 'package:huike_timetable/core/theme/theme_preference.dart';
import 'package:huike_timetable/core/theme/theme_preference_provider.dart';
import 'package:huike_timetable/core/widgets/huike_brand_mark.dart';
import 'package:huike_timetable/core/widgets/launch_readiness.dart';
import 'package:huike_timetable/core/widgets/launch_reveal.dart';
import 'package:huike_timetable/features/import/services/course_repository.dart';
import 'package:huike_timetable/features/schools/providers/school_providers.dart';
import 'package:huike_timetable/features/schools/services/adapter_catalog.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_endpoint_directory.dart';
import 'package:huike_timetable/features/schools/services/school_repository.dart';
import 'package:huike_timetable/features/timetable/widgets/liquid_add_button.dart';
import 'package:huike_timetable/features/timetable/widgets/timetable_header.dart';
import 'package:huike_timetable/features/timetable/widgets/weekday_header.dart';
import 'package:huike_timetable/models/course.dart';

void main() {
  setUpAll(() async {
    if (Platform.environment['HUIKE_LAUNCH_QA_DIR'] == null) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final family in ['Roboto', 'Ahem']) {
      await (FontLoader(family)..addFont(
            File(
              'C:/Windows/Fonts/msyh.ttc',
            ).readAsBytes().then(ByteData.sublistView),
          ))
          .load();
    }
    await (FontLoader('MaterialIcons')..addFont(
          File(
            'D:/Tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });

  Future<void> capture(WidgetTester tester, String name) async {
    final directory = Platform.environment['HUIKE_LAUNCH_QA_DIR'];
    if (directory == null) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('launch-qa-screen')),
    );
    await tester.runAsync(() async {
      final picture = await boundary.toImage();
      final data = await picture.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File(
        '$directory/$name.png',
      ).writeAsBytes(data!.buffer.asUint8List());
      picture.dispose();
    });
  }

  testWidgets('saved theme resolves without a default theme tween', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.setSetting(
      'theme_mode',
      themePreferenceToString(ThemePreference.dark),
    );
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const HuikeApp()),
    );
    await tester.runAsync(() => container.read(themePreferenceProvider.future));
    await tester.pump();
    expect(
      tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .themeAnimationDuration,
      Duration.zero,
    );
    final reveal = tester.element(find.byType(LaunchReveal));
    expect(Theme.of(reveal).brightness, Brightness.dark);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(LaunchReveal))).brightness,
      Brightness.dark,
    );
  });

  for (final dark in [false, true]) {
    for (final reduced in [false, true]) {
      testWidgets(
        'launch interactive immediately dark=$dark reduced=$reduced',
        (tester) async {
          var taps = 0;
          Widget app(bool ready) => MaterialApp(
            theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: LaunchReveal(
                ready: ready,
                child: Center(
                  child: TextButton(
                    onPressed: () => taps++,
                    child: const Text('课程'),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpWidget(app(false));
          expect(find.text('课程'), findsNothing);
          expect(find.byType(FlutterLogo), findsNothing);
          expect(
            find.byKey(const ValueKey('launch-brand-mark')),
            findsOneWidget,
          );
          final fill = find.descendant(
            of: find.byKey(const ValueKey('launch-brand-overlay')),
            matching: find.byType(ColoredBox),
          );
          expect(
            tester.widget<ColoredBox>(fill).color,
            dark ? const Color(0xFF0B0D12) : const Color(0xFFF5F6F9),
          );

          await tester.pumpWidget(app(true));
          expect(find.text('课程'), findsOneWidget);
          if (reduced) {
            expect(
              find.byKey(const ValueKey('launch-brand-overlay')),
              findsNothing,
            );
          } else {
            expect(
              find.byKey(const ValueKey('launch-brand-overlay')),
              findsOneWidget,
            );
          }
          await tester.tap(find.text('课程'));
          await tester.pump();
          expect(taps, 1);
          expect(
            find.byKey(const ValueKey('launch-brand-overlay')),
            findsNothing,
          );
          // Startup content stays opaque even while it moves into place.
          expect(
            find.ancestor(of: find.text('课程'), matching: find.byType(Opacity)),
            findsNothing,
          );
          await tester.pump(GlassMotion.launch);
          expect(find.text('课程'), findsOneWidget);
          // Readiness updates (or resume/rebuild) cannot replay launch.
          await tester.pumpWidget(app(false));
          await tester.pumpWidget(app(true));
          expect(find.text('课程'), findsOneWidget);
        },
      );
    }
  }

  testWidgets('品牌退场自然完成且重建不重播', (tester) async {
    Widget app(bool ready) => MaterialApp(
      home: LaunchReveal(ready: ready, child: const Text('首页')),
    );
    await tester.pumpWidget(app(false));
    await tester.pumpWidget(app(true));
    await tester.pump(const Duration(milliseconds: 100));
    final overlay = tester.widget<Opacity>(
      find.byKey(const ValueKey('launch-brand-overlay')),
    );
    expect(overlay.opacity, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('launch-brand-overlay')), findsNothing);
    await tester.pumpWidget(app(false));
    await tester.pumpWidget(app(true));
    expect(find.byKey(const ValueKey('launch-brand-overlay')), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('启动系统栏亮度与明暗底色全程无缝衔接 dark=$dark', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: LaunchReveal(
            ready: true,
            child: Scaffold(appBar: AppBar(title: const Text('首页'))),
          ),
        ),
      );
      final expectedBrightness = dark ? Brightness.light : Brightness.dark;
      final styleFinder = find.byKey(const ValueKey('launch-system-style'));
      final initialStyle = tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(styleFinder)
          .value;
      expect(initialStyle.statusBarIconBrightness, expectedBrightness);
      expect(initialStyle.systemNavigationBarIconBrightness, expectedBrightness);
      expect(initialStyle.systemNavigationBarColor, Colors.transparent);

      await tester.pump(const Duration(milliseconds: 150));
      final midStyle = tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(styleFinder)
          .value;
      expect(midStyle.statusBarIconBrightness, expectedBrightness);

      await tester.pumpAndSettle();
      expect(styleFinder, findsNothing);
    });
  }

  for (final dark in [false, true]) {
    for (final reduced in [false, true]) {
      testWidgets(
        '启动图标与课表空间缩放联动 dark=$dark reduced=$reduced',
        (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              FakeAccessibilityFeatures(disableAnimations: reduced);
          addTearDown(tester.view.reset);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );

          final db = AppDatabase(NativeDatabase.memory());
          final schools = SchoolRepository(db);
          final school = await schools.createSchool(
            displayName: '联动测试大学',
            adapterId: '',
            loginUrl: '',
            confirmedHosts: const [],
          );
          final now = DateTime.now();
          final monday = DateTime(
            now.year,
            now.month,
            now.day,
          ).subtract(Duration(days: now.weekday - 1 + 21));
          final semester = await schools.createSemester(
            schoolId: school.id,
            firstWeekMonday: monday,
            totalWeeks: 16,
          );
          await CourseRepository(db).addManualCourse(
            schoolId: school.id,
            semesterId: semester.id,
            course: Course(
              id: 'launch-course',
              schoolId: school.id,
              semesterId: semester.id,
              name: '高等数学',
              teacher: '张老师',
              classroom: '明理楼201',
              weekday: now.weekday,
              startSection: 1,
              endSection: 2,
              weeks: const [4],
              startTime: '08:20',
              endTime: '09:50',
            ),
          );
          await schools.setActiveSchool(school.id);
          await db.setSetting('theme_mode', dark ? 'dark' : 'light');

          final container = ProviderContainer(
            overrides: [
              databaseProvider.overrideWithValue(db),
              schoolDirectoryProvider.overrideWith(
                (ref) async => SchoolDirectory.decode(
                  File(schoolDirectoryAsset).readAsStringSync(),
                ),
              ),
              schoolEndpointDirectoryProvider.overrideWith(
                (ref) async => SchoolEndpointDirectory([], directoryIds: {}),
              ),
              adapterCatalogProvider.overrideWith(
                (ref) async => const AdapterCatalog(entries: []),
              ),
            ],
          );
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox.shrink());
            container.dispose();
            await tester.runAsync(() => db.close());
          });

          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('launch-qa-screen'),
              child: UncontrolledProviderScope(
                container: container,
                child: const HuikeApp(),
              ),
            ),
          );

          // Advance frames while Drift streams settle so readiness triggers launch cleanly.
          for (
            var i = 0;
            i < 40 && !container.read(launchReadinessProvider);
            i++
          ) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 5)),
            );
            await tester.pump();
          }
          expect(container.read(launchReadinessProvider), isTrue);

          void expectLaunchLayersAtRest() {
            final layerToChild = <(Finder, Finder)>[
              (
                find.byKey(const ValueKey('weekly-grid-launch-depth')),
                find.byKey(const ValueKey('weekly-grid-scroll')),
              ),
              (
                find.byKey(const ValueKey('weekly-header-launch')),
                find.byType(TimetableHeader),
              ),
              (
                find.byKey(const ValueKey('weekday-header-launch')),
                find.byType(WeekdayHeader),
              ),
              (
                find.byKey(const ValueKey('root-switcher-launch')),
                find.byKey(const ValueKey('root-switcher')),
              ),
              (
                find.byKey(const ValueKey('fab-launch')),
                find.byType(LiquidAddButton),
              ),
            ];
            for (final (layer, child) in layerToChild) {
              final transforms = tester.widgetList<Transform>(
                find.descendant(
                  of: layer,
                  matching: find.ancestor(
                    of: child,
                    matching: find.byType(Transform),
                  ),
                ),
              );
              for (final t in transforms) {
                expect(t.transform.isIdentity(), isTrue);
              }
            }
          }

          final tag = '${dark ? 'dark' : 'light'}-${reduced ? 'reduced' : 'normal'}';

          if (reduced) {
            expect(
              find.byKey(const ValueKey('launch-brand-overlay')),
              findsNothing,
            );
            expectLaunchLayersAtRest();
          } else {
            await capture(tester, '$tag-00-start');
            await tester.pump(const Duration(milliseconds: 100));
            await capture(tester, '$tag-01-mid');

            final overlay = tester.widget<Opacity>(
              find.byKey(const ValueKey('launch-brand-overlay')),
            );
            expect(overlay.opacity, inExclusiveRange(0, 1));
            final mark = tester.widget<HuikeBrandMark>(
              find.byKey(const ValueKey('launch-brand-mark')),
            );
            expect(mark.dark, dark);
            expect(mark.expand, greaterThan(0));

            // Weekly grid zooms cleanly from depth with zero ancestor fade.
            final gridTransforms = tester.widgetList<Transform>(
              find.descendant(
                of: find.byKey(const ValueKey('weekly-grid-launch-depth')),
                matching: find.byType(Transform),
              ),
            );
            expect(
              gridTransforms.any(
                (t) =>
                    t.transform.entry(0, 0) > 0.9 &&
                    t.transform.entry(0, 0) < 1.0,
              ),
              isTrue,
            );
            expect(
              gridTransforms.any((t) => t.transform.getTranslation().y > 0),
              isTrue,
            );
            for (final op in tester.widgetList<Opacity>(
              find.ancestor(
                of: find.byKey(const ValueKey('weekly-grid')),
                matching: find.byType(Opacity),
              ),
            )) {
              expect(op.opacity, 1.0);
            }

            // Header & weekday bar slide down gently; bottom switcher & FAB converge up.
            expect(
              tester
                  .widget<Transform>(
                    find.descendant(
                      of: find.byKey(const ValueKey('weekly-header-launch')),
                      matching: find.byType(Transform),
                    ).first,
                  )
                  .transform
                  .getTranslation()
                  .y,
              lessThan(0),
            );
            expect(
              tester
                  .widget<Transform>(
                    find.descendant(
                      of: find.byKey(const ValueKey('weekday-header-launch')),
                      matching: find.byType(Transform),
                    ).first,
                  )
                  .transform
                  .getTranslation()
                  .y,
              lessThan(0),
            );
            expect(
              tester
                  .widget<Transform>(
                    find.descendant(
                      of: find.byKey(const ValueKey('root-switcher-launch')),
                      matching: find.byType(Transform),
                    ).first,
                  )
                  .transform
                  .getTranslation()
                  .y,
              greaterThan(0),
            );
            final fabTransforms = tester.widgetList<Transform>(
              find.descendant(
                of: find.byKey(const ValueKey('fab-launch')),
                matching: find.byType(Transform),
              ),
            );
            expect(
              fabTransforms.any((t) => t.transform.getTranslation().y > 0),
              isTrue,
            );
            expect(
              fabTransforms.any(
                (t) =>
                    t.transform.entry(0, 0) > 0.9 &&
                    t.transform.entry(0, 0) < 1.0,
              ),
              isTrue,
            );

            await tester.pump(const Duration(milliseconds: 120));
            await capture(tester, '$tag-02-converge');
          }

          await tester.pumpAndSettle();
          await capture(tester, '$tag-03-settled');
          expect(
            find.byKey(const ValueKey('launch-brand-overlay')),
            findsNothing,
          );
          expectLaunchLayersAtRest();
          expect(find.text('高等数学'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'unresolved school never paints onboarding as a loading default',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final schoolId = StreamController<String?>();
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          activeSchoolIdProvider.overrideWith((ref) => schoolId.stream),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await schoolId.close();
        await db.close();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const HuikeApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('欢迎使用汇课'), findsNothing);
      schoolId.add(null);
      await tester.pumpAndSettle();
      expect(find.text('你的课表，从这里开始'), findsOneWidget);
    },
  );
}
