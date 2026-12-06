// Actual Android UI, entirely synthetic fixtures; no authentication or WebView.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:drift/native.dart';
import 'package:huike_timetable/core/database/app_database.dart';
import 'package:huike_timetable/core/database/database_provider.dart';
import 'package:huike_timetable/features/onboarding/pages/onboarding_page.dart';
import 'package:huike_timetable/features/schools/services/school_directory_selection.dart';
import 'package:huike_timetable/core/theme/app_theme.dart';
import 'package:huike_timetable/features/schools/models/school_endpoint_entry.dart';
import 'package:huike_timetable/features/schools/pages/school_directory_page.dart';
import 'package:huike_timetable/features/schools/services/school_directory.dart';
import 'package:huike_timetable/features/schools/services/school_endpoint_directory.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android empty trusted directory manual cancel and no-URL creation',
    (tester) async {
      // Private in-memory fixture: never open the installed app's user database.
      final db = AppDatabase(NativeDatabase.memory());
      final schools = await SchoolDirectory.load();
      final endpoints = SchoolEndpointDirectory(
        [],
        directoryIds: schools.entries.map((e) => e.id).toSet(),
      );
      String? createdId;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            schoolDirectoryProvider.overrideWith((ref) async => schools),
            schoolEndpointDirectoryProvider.overrideWith(
              (ref) async => endpoints,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => TextButton(
                child: const Text('打开自由建校'),
                onPressed: () async {
                  final choice = await chooseDirectorySchool(context);
                  if (!context.mounted ||
                      choice == null ||
                      choice.entry != null) {
                    return;
                  }
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (formContext) => OnboardingPage(
                        forImport: true,
                        onSchoolCreated: (id) {
                          createdId = id;
                          Navigator.of(formContext).pop();
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> manual() async {
        await tester.tap(find.text('打开自由建校'));
        await tester.pumpAndSettle();
        expect(find.byType(ListTile), findsNothing);
        await tester.tap(find.text('找不到我的学校？手动添加'));
        await tester.pumpAndSettle();
      }

      await manual();
      await tester.enterText(find.byType(TextField).first, '合成取消学校');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(await db.select(db.schools).get(), isEmpty);
      expect(await db.select(db.semesters).get(), isEmpty);
      expect(await db.select(db.settings).get(), isEmpty);
      await manual();
      await tester.enterText(find.byType(TextField).first, '合成自由学校');
      await tester.tap(find.text('创建学校'));
      await tester.pumpAndSettle();
      final school = (await db.select(db.schools).get()).single;
      expect(createdId, school.id);
      expect(school.id, startsWith('school-'));
      expect(school.loginUrl, '');
      expect(await db.select(db.semesters).get(), hasLength(1));
      expect(await db.select(db.sectionTimeEntries).get(), isNotEmpty);
      expect(
        await db.settingValue(SchoolDirectorySelection.bindingKey(school.id)),
        '',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await db.close();
    },
  );
  testWidgets(
    'Android synthetic school endpoint selection back cancel manual flow',
    (tester) async {
      final schools = await SchoolDirectory.load();
      const id = 'moe:4111010001';
      final now = DateTime.now().toUtc();
      SchoolEndpointEntry endpoint(String suffix) => SchoolEndpointEntry(
        endpointId: 'synthetic-$suffix',
        directoryId: id,
        url: 'https://official.example/$suffix',
        displayName: '合成入口$suffix',
        sourceUrl: 'https://official.example/source',
        sourceType: SchoolEndpointSourceType.officialDirect,
        verifiedAt: now,
        lastCheckedAt: now,
        status: SchoolEndpointStatus.verified,
        accessNotes: const ['合成校园网提示'],
        evidence: SchoolEndpointEvidence(
          method: 'officialPageLink',
          publishedUrl: 'https://official.example/$suffix',
          relation: '合成链接关系',
          sourceAvailable: true,
        ),
      );
      final endpoints = SchoolEndpointDirectory(
        [endpoint('one'), endpoint('two')],
        directoryIds: schools.entries.map((e) => e.id).toSet(),
        now: now,
        trustedSourceHosts: const {
          id: {'official.example'},
        },
      );
      SchoolDirectoryChoice? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            schoolDirectoryProvider.overrideWith((ref) async => schools),
            schoolEndpointDirectoryProvider.overrideWith(
              (ref) async => endpoints,
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await chooseDirectorySchool(context);
                },
                child: const Text('打开合成选择'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> openSchool(String name, {bool open = true}) async {
        if (open) {
          await tester.tap(find.text('打开合成选择'));
          await tester.pumpAndSettle();
        }
        await tester.enterText(find.byType(TextField), name);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, name).first);
        await tester.pumpAndSettle();
      }

      await openSchool('北京大学');
      expect(find.text('合成入口one'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '北京大学',
      );
      expect(result, isNull);
      await openSchool('北京大学', open: false);
      await tester.tap(find.text('合成入口two'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('使用所选入口'));
      await tester.pumpAndSettle();
      expect(result?.endpoint?.endpointId, 'synthetic-two');
      await tester.tap(find.text('打开合成选择'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '重庆大学');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, '重庆大学'), findsNothing);
      await tester.tap(find.text('找不到我的学校？手动添加'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect(result?.entry, isNull);
      expect(result?.endpoint, isNull);
      await openSchool('北京大学');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(SchoolDirectoryPage), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(result, isNull);
    },
  );
}
