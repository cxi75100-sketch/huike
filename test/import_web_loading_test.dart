import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:huike_timetable/core/glass/glass_button.dart';
import 'package:huike_timetable/features/import/models/import_target.dart';
import 'package:huike_timetable/features/import/services/import_session.dart';
import 'package:huike_timetable/features/import/services/login_session_coordinator.dart';
import 'package:huike_timetable/features/schools/services/adapter_catalog.dart';
import 'package:huike_timetable/features/import/pages/import_web_page.dart';
import 'package:huike_timetable/features/import/services/adapter_bridge.dart';
import 'package:huike_timetable/features/import/services/login_session_reset.dart';
import 'package:huike_timetable/features/schools/providers/school_providers.dart';

class _Controller extends PlatformInAppWebViewController {
  _Controller()
    : super.implementation(
        const PlatformInAppWebViewControllerCreationParams(id: 99),
      );
  int reloads = 0;
  @override
  dynamic getViewId() => 99;
  int evaluations = 0;
  int bootstraps = 0;
  final sources = <String>[];
  Future<dynamic> Function(String)? evaluate;
  Completer<void>? pendingEvaluation;
  final handlers = <String, JavaScriptHandlerCallback>{};
  @override
  void addJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) {
    handlers[handlerName] = callback;
  }

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    evaluations++;
    sources.add(source);
    if (source == AdapterBridge.bootstrapJs) bootstraps++;
    if (evaluate != null) return evaluate!(source);
    final pending = pendingEvaluation;
    if (pending != null) await pending.future;
    return null;
  }

  @override
  Future<void> reload() async {
    reloads++;
  }

  @override
  void dispose({bool isKeepAlive = false}) {}
}

class _WebWidget extends PlatformInAppWebViewWidget {
  _WebWidget(super.params, {this.finishOnDispose = true})
    : super.implementation();
  final bool finishOnDispose;
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;
  @override
  void dispose() {
    if (finishOnDispose) {
      params.onWebViewCreated?.call(
        controllerFromPlatform<InAppWebViewController>(_Controller()),
      );
    }
  }
}

class _Platform extends InAppWebViewPlatform {
  bool finishOnDispose = true;
  final created = <PlatformInAppWebViewWidgetCreationParams>[];
  late PlatformInAppWebViewWidgetCreationParams latest;
  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) {
    latest = params;
    created.add(params);
    return _WebWidget(params, finishOnDispose: finishOnDispose);
  }
}

class _LoginReset extends LoginSessionReset {
  int calls = 0;
  List<Uri> visited = [];
  Completer<void>? pending;
  bool complete = true;
  @override
  Future<LoginResetResult> reset({
    required Iterable<Uri> urls,
    required InAppWebViewController controller,
    required Future<void> Function() revokePage,
  }) async {
    calls++;
    visited = urls.toList();
    await revokePage();
    final wait = pending;
    if (wait != null) await wait.future;
    return LoginResetResult(skippedCookies: complete ? 0 : 1);
  }
}

void main() {
  for (final outcome in ['success', 'navigate', 'close', 'http-error']) {
    testWidgets('浮层课表导入：$outcome，采集仅来自当前窗口', (tester) async {
      rootBundle.evict('assets/adapters/urp_01.js');
      final previous = InAppWebViewPlatform.instance;
      final platform = _Platform()..finishOnDispose = false;
      InAppWebViewPlatform.instance = platform;
      addTearDown(
        () => InAppWebViewPlatform.instance = previous ?? _Platform(),
      );
      final container = ProviderContainer(
        overrides: [
          activeSchoolProvider.overrideWith((ref) => null),
          schoolsProvider.overrideWith((ref) => Stream.value([])),
          adapterCatalogProvider.overrideWith(
            (ref) async => const AdapterCatalog(
              entries: [
                AdapterCatalogEntry(
                  id: 'urp',
                  name: 'synthetic',
                  kind: 'jsScript',
                  asset: 'urp_01.js',
                  description: '',
                  hints: '',
                  maintainer: '',
                  familyId: 'urp',
                  supportsAttemptToken: true,
                ),
              ],
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const ImportWebPage(
              host: 'portal.example.test',
              initialUrl: 'https://portal.example.test/login',
              target: ImportTarget(localSchoolId: 's', semesterId: 't'),
            ),
          ),
          GoRoute(
            path: '/import/preview',
            builder: (_, _) => const Scaffold(body: Text('浮层合成预览')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      container.read(adapterCatalogProvider);
      await tester.pumpAndSettle();
      final mainCallbacks = platform.latest;
      final main = _Controller();
      final mainView = InAppWebViewController.fromPlatform(platform: main);
      mainCallbacks.onWebViewCreated!(mainView);
      await mainCallbacks.onCreateWindow!(
        mainView,
        CreateWindowAction(
          windowId: 61,
          isForMainFrame: true,
          request: URLRequest(
            url: WebUri('https://portal.example.test/timetable'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final callbacks = platform.created.lastWhere(
        (params) => params.windowId == 61,
      );
      final popup = _Controller();
      final view = InAppWebViewController.fromPlatform(platform: popup);
      callbacks.onWebViewCreated!(view);
      GlassButton button() => tester.widget<GlassButton>(
        find.widgetWithText(GlassButton, '执行导入').last,
      );
      expect(button().onPressed, isNull);
      callbacks.onLoadStart!(
        view,
        WebUri('https://portal.example.test/timetable'),
      );
      callbacks.onLoadStop!(
        view,
        WebUri('https://portal.example.test/timetable'),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      expect(button().onPressed, isNotNull);
      expect(popup.handlers.length, AdapterBridge.handlerNames.length);
      final executing = Completer<void>();
      final release = Completer<void>();
      popup.evaluate = (source) async {
        if (source.contains('var visited = 0')) {
          return {
            'matches': {'urp': true},
            'timetableMarkerPresent': true,
          };
        }
        if (source.contains('var root = window, target = root')) {
          executing.complete();
          await release.future;
        }
        return null;
      };
      button().onPressed!();
      for (var i = 0; i < 50 && !executing.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(
        executing.isCompleted,
        isTrue,
        reason:
            '${container.read(importSessionProvider).task?.phase}, ${popup.sources.map((s) => s.substring(0, s.length < 65 ? s.length : 65)).toList()}',
      );
      final attempt = container.read(importSessionProvider).activeAttemptId!;
      const payload =
          '[{"name":"合成课","day":1,"startSection":1,"endSection":2,"weeks":[1,2]}]';
      expect(
        await main.handlers[AdapterBridge.saveCoursesHandler]!([
          payload,
          attempt,
        ]),
        isFalse,
      );
      if (outcome == 'navigate') {
        callbacks.onLoadStart!(
          view,
          WebUri('https://portal.example.test/next'),
        );
      }
      if (outcome == 'close') {
        await tester.tap(find.widgetWithText(GlassButton, '关闭'));
        await tester.pumpAndSettle();
        callbacks.onLoadStart!(
          view,
          WebUri('https://portal.example.test/late'),
        );
        callbacks.onReceivedError!(
          view,
          WebResourceRequest(
            url: WebUri('https://portal.example.test/late'),
            isForMainFrame: true,
          ),
          WebResourceError(
            description: 'synthetic',
            type: WebResourceErrorType.HOST_LOOKUP,
          ),
        );
        callbacks.onLoadStop!(view, WebUri('https://portal.example.test/late'));
        expect(
          await popup.handlers[AdapterBridge.alertHandler]!([
            '迟到窗口',
            'synthetic',
            '确定',
          ]),
          isNull,
        );
        await tester.pumpAndSettle();
        expect(find.text('迟到窗口'), findsNothing);
      }
      if (outcome == 'http-error') {
        callbacks.onReceivedHttpError!(
          view,
          WebResourceRequest(
            url: WebUri('https://portal.example.test/timetable'),
            isForMainFrame: true,
          ),
          WebResourceResponse(statusCode: 403),
        );
        callbacks.onLoadStop!(
          view,
          WebUri('https://portal.example.test/timetable'),
        );
        await tester.pump();
      }
      expect(
        await popup.handlers[AdapterBridge.saveCoursesHandler]!([
          payload,
          attempt,
        ]),
        outcome == 'success',
      );
      await popup.handlers[AdapterBridge.completionHandler]!([attempt]);
      release.complete();
      await tester.pumpAndSettle();
      expect(
        find.text('浮层合成预览'),
        outcome == 'success' ? findsOneWidget : findsNothing,
      );
      if (outcome == 'success') {
        expect(
          container.read(importSessionProvider).normalized!.courses.single.name,
          '合成课',
        );
        expect(find.text('关闭'), findsNothing);
      } else {
        expect(container.read(importSessionProvider).rawCourses, isNull);
        expect(find.text('没有适配到你的课表'), findsNothing);
        if (outcome != 'close') expect(button().onPressed, isNull);
      }
      expect(main.evaluations, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }
  testWidgets('进入预览返回后，同task下一次解析仍能进入预览', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final container = ProviderContainer(
      overrides: [activeSchoolProvider.overrideWith((ref) => null)],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const ImportWebPage(
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login',
            target: ImportTarget(localSchoolId: 's', semesterId: 't'),
          ),
        ),
        GoRoute(
          path: '/import/preview',
          builder: (_, _) => const Scaffold(body: Text('合成预览路由')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    platform.latest.onWebViewCreated!(
      InAppWebViewController.fromPlatform(platform: _Controller()),
    );
    final session = container.read(importSessionProvider.notifier);
    final task = container.read(importSessionProvider).task!;
    for (var attempt = 0; attempt < 2; attempt++) {
      session.beginAttempt(
        task: task,
        attemptId: 'preview-$attempt',
        adapterId: 'synthetic',
        familyId: 'synthetic',
        tokenRequired: true,
      );
      session.complete(task: task, attemptId: 'preview-$attempt');
      await tester.pumpAndSettle();
      expect(find.text('合成预览路由'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(ImportWebPage), findsOneWidget);
      expect(container.read(importSessionProvider).task, same(task));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  testWidgets('主窗口创建pending退出，新task必须等待旧native创建及destroy ACK', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform()..finishOnDispose = false;
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final container = ProviderContainer(
      overrides: [activeSchoolProvider.overrideWith((ref) => null)],
    );
    addTearDown(container.dispose);
    Future<void> show(String id) => tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ImportWebPage(
            key: ValueKey(id),
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login',
          ),
        ),
      ),
    );
    await show('a');
    await tester.pump();
    final old = platform.latest;
    await show('b');
    await tester.pump();
    expect(find.byType(InAppWebView), findsNothing);
    old.onWebViewCreated!(
      InAppWebViewController.fromPlatform(platform: _Controller()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(InAppWebView), findsOneWidget);
    platform.latest.onWebViewCreated!(
      InAppWebViewController.fromPlatform(platform: _Controller()),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  testWidgets('popup关闭失败退出后仍阻止下一task，pending popup同步撤销', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final container = ProviderContainer(
      overrides: [activeSchoolProvider.overrideWith((ref) => null)],
    );
    addTearDown(container.dispose);
    Future<void> show(String id) => tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ImportWebPage(
            key: ValueKey(id),
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login',
          ),
        ),
      ),
    );
    await show('a');
    await tester.pump();
    final main = InAppWebViewController.fromPlatform(platform: _Controller());
    platform.latest.onWebViewCreated!(main);
    expect(
      await platform.latest.onCreateWindow!(
        main,
        CreateWindowAction(
          windowId: 44,
          isForMainFrame: true,
          request: URLRequest(url: WebUri('https://portal.example.test/popup')),
        ),
      ),
      isTrue,
    );
    await tester.pumpAndSettle();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(
            'com.pichillilorenzo/flutter_inappwebview_manager',
          ),
          (call) async => call.method != 'huikeClosePopup',
        );
    await tester.tap(find.widgetWithText(GlassButton, '关闭'));
    await tester.pumpAndSettle();
    await show('b');
    await tester.pumpAndSettle();
    expect(find.byType(InAppWebView), findsNothing);
    expect(
      container.read(loginSessionCoordinatorProvider).recoveryInProgress,
      isTrue,
    );
    expect(find.text('上次页面尚未安全关闭，请退出导入并重启应用后再试。'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  Future<
    ({
      ProviderContainer container,
      _Platform platform,
      _Controller native,
      InAppWebViewController facade,
    })
  >
  fixture(WidgetTester tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final container = ProviderContainer(
      overrides: [
        activeSchoolProvider.overrideWith((ref) => null),
        schoolsProvider.overrideWith((ref) => Stream.value([])),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ImportWebPage(
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login',
            target: const ImportTarget(localSchoolId: 's', semesterId: 't'),
          ),
        ),
      ),
    );
    await tester.pump();
    final native = _Controller();
    final facade = InAppWebViewController.fromPlatform(platform: native);
    platform.latest.onWebViewCreated!(facade);
    await tester.pump();
    return (
      container: container,
      platform: platform,
      native: native,
      facade: facade,
    );
  }

  testWidgets('加载45秒仅提示；commit后验证码输入不自动刷新', (tester) async {
    final f = await fixture(tester);
    await tester.pump(const Duration(seconds: 46));
    expect(find.text('教务页面加载较慢，可以继续等待或重新开始。'), findsOneWidget);
    expect(f.native.reloads, 0);
    expect(find.byType(InAppWebView), findsOneWidget);
    f.platform.latest.onLoadStart!(
      f.facade,
      WebUri('https://portal.example.test/captcha'),
    );
    f.platform.latest.onPageCommitVisible!(
      f.facade,
      WebUri('https://portal.example.test/captcha'),
    );
    await tester.pump(const Duration(seconds: 90));
    expect(find.text('教务页面加载较慢，可以继续等待或重新开始。'), findsNothing);
    expect(f.native.reloads, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('连续重新开始创建新task并拒绝旧窗口popup与桥', (tester) async {
    final f = await fixture(tester);
    final old = f.platform.latest;
    final oldTask = f.container.read(importSessionProvider).task;
    await tester.pump(const Duration(seconds: 46));
    await tester.tap(find.text('重新开始'));
    await tester.pumpAndSettle();
    final newTask = f.container.read(importSessionProvider).task;
    expect(newTask, isNot(same(oldTask)));
    expect(newTask!.target, same(oldTask!.target));
    expect(
      await old.onCreateWindow!(
        f.facade,
        CreateWindowAction(
          windowId: 1,
          isForMainFrame: true,
          request: URLRequest(url: WebUri('https://portal.example.test/popup')),
        ),
      ),
      isFalse,
    );
    expect(
      await f.native.handlers[AdapterBridge.saveCoursesHandler]!([
        '[]',
        'stale',
      ]),
      isFalse,
    );
    final next = InAppWebViewController.fromPlatform(platform: _Controller());
    f.platform.latest.onWebViewCreated!(next);
    await tester.pump(const Duration(seconds: 46));
    await tester.tap(find.text('重新开始'));
    await tester.pumpAndSettle();
    expect(f.container.read(importSessionProvider).task, isNot(same(newTask)));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('renderer gone撤销任务；destroy ACK后新任务恢复', (tester) async {
    final f = await fixture(tester);
    final callbacks = f.platform.latest;
    final task = f.container.read(importSessionProvider).task!;
    callbacks.onRenderProcessGone!(
      f.facade,
      RenderProcessGoneDetail(didCrash: true),
    );
    await tester.pumpAndSettle();
    expect(
      f.container.read(loginSessionCoordinatorProvider).owns(task),
      isFalse,
    );
    expect(find.byType(InAppWebView), findsNothing);
    await tester.tap(find.widgetWithText(GlassButton, '重新加载'));
    await tester.pumpAndSettle();
    expect(find.byType(InAppWebView), findsOneWidget);
    expect(f.container.read(importSessionProvider).task, isNot(same(task)));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('renderer responsive迟到不能恢复导航后页面就绪', (tester) async {
    final f = await fixture(tester);
    f.platform.latest.onLoadStop!(
      f.facade,
      WebUri('https://portal.example.test/login'),
    );
    await tester.pump();
    await f.platform.latest.onRenderProcessUnresponsive!(f.facade, null);
    f.native.pendingEvaluation = Completer<void>();
    final response = f.platform.latest.onRenderProcessResponsive!(
      f.facade,
      null,
    );
    f.platform.latest.onLoadStart!(
      f.facade,
      WebUri('https://portal.example.test/redirect'),
    );
    f.native.pendingEvaluation!.complete();
    await response;
    await tester.pump();
    expect(
      tester
          .widget<GlassButton>(find.widgetWithText(GlassButton, '执行导入'))
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('原生拒绝ACK阻止新窗口，保留固定错误恢复入口', (tester) async {
    final f = await fixture(tester);
    expect(f.container.read(importSessionProvider).task, isNotNull);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(
            'com.pichillilorenzo/flutter_inappwebview_manager',
          ),
          (_) async => false,
        );
    await tester.pump(const Duration(seconds: 46));
    await tester.tap(find.text('重新开始'));
    await tester.pumpAndSettle();
    expect(find.byType(InAppWebView), findsNothing);
    expect(find.text('页面未能安全关闭，请退出导入并重启应用后再试。'), findsOneWidget);
    expect(
      tester
          .widget<GlassButton>(find.widgetWithText(GlassButton, '重新加载'))
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('prompt关闭过渡不提前dispose控制器；popup归属于当前task', (tester) async {
    final f = await fixture(tester);
    final task = f.container.read(importSessionProvider).task;
    final prompt = f.native.handlers[AdapterBridge.promptHandler]!([
      '合成输入',
      '',
      'fixture',
    ]);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(GlassButton, '确定'));
    await tester.pumpAndSettle();
    await prompt;
    expect(tester.takeException(), isNull);
    expect(
      await f.platform.latest.onCreateWindow!(
        f.facade,
        CreateWindowAction(
          windowId: 3,
          isForMainFrame: true,
          request: URLRequest(url: WebUri('https://portal.example.test/popup')),
        ),
      ),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(find.byType(InAppWebView), findsNWidgets(2));
    expect(f.container.read(importSessionProvider).task, same(task));
    await tester.tap(find.widgetWithText(GlassButton, '关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(InAppWebView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(
            'com.pichillilorenzo/flutter_inappwebview_manager',
          ),
          (call) async {
            if (call.method == 'huikeClose' ||
                call.method == 'huikeClosePopup') {
              return true;
            }
            throw MissingPluginException();
          },
        );
  });
  testWidgets('旧重登原生操作未收尾时新页面不创建 WebView；收尾不清新会话', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final reset = _LoginReset()..pending = Completer<void>();
    final container = ProviderContainer(
      overrides: [
        activeSchoolProvider.overrideWith((ref) => null),
        loginSessionResetProvider.overrideWithValue(reset),
        schoolsProvider.overrideWith((ref) => Stream.value([])),
      ],
    );
    addTearDown(container.dispose);
    Future<void> show(String id) => tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ImportWebPage(
            key: ValueKey(id),
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login',
          ),
        ),
      ),
    );
    await show('a');
    await tester.pump();
    final facade = InAppWebViewController.fromPlatform(platform: _Controller());
    platform.latest.onWebViewCreated!(facade);
    platform.latest.onReceivedHttpError!(
      facade,
      WebResourceRequest(
        url: WebUri('https://portal.example.test/login'),
        isForMainFrame: true,
      ),
      WebResourceResponse(statusCode: 401),
    );
    await tester.pump();
    await tester.pump();
    expect(reset.calls, 1);
    expect(
      container.read(loginSessionCoordinatorProvider).recoveryInProgress,
      isTrue,
    );
    await show('b');
    await tester.pump();
    expect(find.byType(InAppWebView), findsNothing);
    final snapshot = container.read(importSessionProvider);
    reset.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(InAppWebView), findsOneWidget);
    expect(container.read(importSessionProvider), same(snapshot));
    expect(
      container.read(loginSessionCoordinatorProvider).owns(snapshot.task!),
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('旧 WebView 解析恢复/桥/销毁清理不污染新任务，并拒绝重复解析', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final container = ProviderContainer(
      overrides: [
        activeSchoolProvider.overrideWith((ref) => null),
        schoolsProvider.overrideWith((ref) => Stream.value([])),
        adapterCatalogProvider.overrideWith(
          (ref) async => const AdapterCatalog(entries: []),
        ),
      ],
    );
    addTearDown(container.dispose);
    Future<void> show(String id) => tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: ImportWebPage(
            key: ValueKey(id),
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login',
            target: ImportTarget(localSchoolId: id, semesterId: 'term-$id'),
          ),
        ),
      ),
    );
    await show('a');
    await tester.pumpAndSettle();
    container.read(adapterCatalogProvider);
    await tester.pumpAndSettle();
    final oldCallbacks = platform.latest;
    final controller = _Controller();
    final facade = InAppWebViewController.fromPlatform(platform: controller);
    oldCallbacks.onWebViewCreated!(facade);
    oldCallbacks.onLoadStop!(
      facade,
      WebUri('https://portal.example.test/login'),
    );
    await tester.pumpAndSettle();
    final pending = controller.pendingEvaluation = Completer<void>();
    final button = tester.widget<GlassButton>(
      find.widgetWithText(GlassButton, '执行导入'),
    );
    button.onPressed!();
    button.onPressed!();
    await tester.pump();
    final old = container.read(importSessionProvider).task!;
    expect(old.phase, LoginTaskPhase.parsing);
    expect(controller.evaluations, 2); // load bridge plus one page probe
    await show('b');
    await tester.pump();
    final next = container.read(importSessionProvider).task!;
    expect(next, isNot(same(old)));
    expect(container.read(importSessionProvider).target!.localSchoolId, 'b');
    final snapshot = container.read(importSessionProvider);
    expect(
      await controller.handlers[AdapterBridge.saveCoursesHandler]!([
        '[]',
        'old',
      ]),
      isFalse,
    );
    oldCallbacks.onReceivedHttpError!(
      facade,
      WebResourceRequest(
        url: WebUri('https://portal.example.test/login'),
        isForMainFrame: true,
      ),
      WebResourceResponse(statusCode: 500),
    );
    controller.pendingEvaluation = null;
    pending.complete();
    await tester.pumpAndSettle();
    expect(container.read(importSessionProvider), same(snapshot));
    expect(find.text('教务页面未能加载'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('旧桥弹窗在页面代数变化后返回 false', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final container = ProviderContainer(
      overrides: [activeSchoolProvider.overrideWith((ref) => null)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ImportWebPage(
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login',
          ),
        ),
      ),
    );
    await tester.pump();
    final controller = _Controller();
    final facade = InAppWebViewController.fromPlatform(platform: controller);
    platform.latest.onWebViewCreated!(facade);
    final result = controller.handlers[AdapterBridge.alertHandler]!([
      '合成提示',
      '合成内容',
      '继续',
    ]);
    await tester.pumpAndSettle();
    platform.latest.onLoadStart!(
      facade,
      WebUri('https://portal.example.test/new'),
    );
    await tester.tap(find.widgetWithText(GlassButton, '继续'));
    await tester.pumpAndSettle();
    expect(await result, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('旧手动确认不能在自动恢复后再次清理新页面', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final reset = _LoginReset();
    final container = ProviderContainer(
      overrides: [
        activeSchoolProvider.overrideWith((ref) => null),
        loginSessionResetProvider.overrideWithValue(reset),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ImportWebPage(
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login',
          ),
        ),
      ),
    );
    final controller = _Controller();
    final facade = InAppWebViewController.fromPlatform(platform: controller);
    await tester.pump();
    final callbacks = platform.latest;
    callbacks.onWebViewCreated!(facade);
    await tester.pump();
    await tester.tap(find.byTooltip('登录选项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重新登录'));
    await tester.pumpAndSettle();
    callbacks.onReceivedHttpError!(
      facade,
      WebResourceRequest(
        url: WebUri('https://portal.example.test/login'),
        isForMainFrame: true,
      ),
      WebResourceResponse(statusCode: 401),
    );
    await tester.pumpAndSettle();
    expect(reset.calls, 1);
    final freshCallbacks = platform.latest;
    final freshViewKey = tester
        .widget<InAppWebView>(find.byType(InAppWebView))
        .key;
    freshCallbacks.onWebViewCreated!(
      InAppWebViewController.fromPlatform(platform: _Controller()),
    );
    // Recovery removes the exact stale confirmation route.
    expect(find.widgetWithText(GlassButton, '重新登录'), findsNothing);
    await tester.pumpAndSettle();
    expect(reset.calls, 1);
    expect(
      tester.widget<InAppWebView>(find.byType(InAppWebView)).key,
      freshViewKey,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  for (final redirectLoop in [false, true]) {
    testWidgets('明确登录失效自动恢复一次，不清未确认域/子资源 redirectLoop=$redirectLoop', (
      tester,
    ) async {
      final previous = InAppWebViewPlatform.instance;
      final platform = _Platform();
      InAppWebViewPlatform.instance = platform;
      addTearDown(
        () => InAppWebViewPlatform.instance = previous ?? _Platform(),
      );
      final reset = _LoginReset();
      final container = ProviderContainer(
        overrides: [
          activeSchoolProvider.overrideWith((ref) => null),
          loginSessionResetProvider.overrideWithValue(reset),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ImportWebPage(
              host: 'portal.example.test',
              initialUrl: 'https://portal.example.test/login',
            ),
          ),
        ),
      );
      final facade = InAppWebViewController.fromPlatform(
        platform: _Controller(),
      );
      await tester.pump();
      platform.latest.onWebViewCreated!(facade);
      void fail(
        PlatformInAppWebViewWidgetCreationParams callbacks,
        String url, {
        bool mainFrame = true,
      }) {
        final request = WebResourceRequest(
          url: WebUri(url),
          isForMainFrame: mainFrame,
        );
        if (redirectLoop) {
          callbacks.onReceivedError!(
            facade,
            request,
            WebResourceError(
              type: WebResourceErrorType.TOO_MANY_REDIRECTS,
              description: 'synthetic',
            ),
          );
        } else {
          callbacks.onReceivedHttpError!(
            facade,
            request,
            WebResourceResponse(statusCode: 401),
          );
        }
      }

      fail(platform.latest, 'https://other.example.test/login');
      await tester.pump();
      fail(
        platform.latest,
        'https://portal.example.test/login',
        mainFrame: false,
      );
      await tester.pump();
      expect(reset.calls, 0);
      fail(platform.latest, 'https://portal.example.test/login');
      await tester.pumpAndSettle();
      expect(reset.calls, 1);
      expect(find.text('正在准备重新登录…'), findsNothing);
      expect(find.text('取消'), findsNothing);
      platform.latest.onWebViewCreated!(
        InAppWebViewController.fromPlatform(platform: _Controller()),
      );
      fail(platform.latest, 'https://portal.example.test/login');
      await tester.pumpAndSettle();
      expect(reset.calls, 1);
      expect(find.text('教务页面未能加载'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }
  testWidgets('重新登录仅确认后清理，取消/网络失败不清；重建并阻断旧桥', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final reset = _LoginReset();
    final container = ProviderContainer(
      overrides: [
        activeSchoolProvider.overrideWith((ref) => null),
        loginSessionResetProvider.overrideWithValue(reset),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ImportWebPage(
            host: 'portal.example.test',
            initialUrl: 'https://portal.example.test/login?token=synthetic',
          ),
        ),
      ),
    );
    final controller = _Controller();
    final facade = InAppWebViewController.fromPlatform(platform: controller);
    await tester.pump();
    final oldCallbacks = platform.latest;
    oldCallbacks.onWebViewCreated!(facade);
    oldCallbacks.onReceivedHttpError!(
      facade,
      WebResourceRequest(
        url: WebUri('https://portal.example.test/login'),
        isForMainFrame: true,
      ),
      WebResourceResponse(statusCode: 403),
    );
    await tester.pump();
    expect(reset.calls, 0);
    Future<void> menu() async {
      await tester.tap(find.byTooltip('登录选项'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重新登录'));
      await tester.pumpAndSettle();
    }

    await menu();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(reset.calls, 0);
    await menu();
    reset.pending = Completer<void>();
    await tester.tap(find.widgetWithText(GlassButton, '重新登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(reset.calls, 1);
    expect(find.text('正在准备重新登录…'), findsOneWidget);
    expect(reset.visited.single.query, isEmpty);
    expect(reset.visited.single.path, '/login');
    expect(
      await controller.handlers[AdapterBridge.toastHandler]!(['stale']),
      isNull,
    );
    reset.pending!.complete();
    await tester.pumpAndSettle();
    expect(
      platform.latest.initialUrlRequest!.url.toString(),
      'https://portal.example.test/login?token=synthetic',
    );
    final freshController = _Controller();
    final freshFacade = InAppWebViewController.fromPlatform(
      platform: freshController,
    );
    platform.latest.onWebViewCreated!(freshFacade);
    oldCallbacks.onReceivedHttpError!(
      facade,
      WebResourceRequest(
        url: WebUri('https://portal.example.test/login'),
        isForMainFrame: true,
      ),
      WebResourceResponse(statusCode: 403),
    );
    await tester.pump();
    expect(find.text('教务页面未能加载'), findsNothing);
    expect(
      await controller.handlers[AdapterBridge.toastHandler]!(['stale']),
      isNull,
    );
    expect(find.text('stale'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  testWidgets('加载失败禁用导入；子资源失败不盖住页面；重试后恢复', (tester) async {
    final previous = InAppWebViewPlatform.instance;
    final platform = _Platform();
    InAppWebViewPlatform.instance = platform;
    addTearDown(() => InAppWebViewPlatform.instance = previous ?? _Platform());
    final container = ProviderContainer(
      overrides: [activeSchoolProvider.overrideWith((ref) => null)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: ImportWebPage(
            host: '10.8.2.3',
            initialUrl: 'http://10.8.2.3:7777/login',
          ),
        ),
      ),
    );
    final controller = _Controller();
    final facade = InAppWebViewController.fromPlatform(platform: controller);
    await tester.pump();
    final callbacks = platform.latest;
    callbacks.onWebViewCreated!(facade);
    GlassButton importButton() =>
        tester.widget<GlassButton>(find.widgetWithText(GlassButton, '执行导入'));
    expect(importButton().onPressed, isNull);
    callbacks.onLoadStop!(facade, WebUri('http://10.8.2.3:7777/login'));
    await tester.pump();
    expect(importButton().onPressed, isNotNull);
    callbacks.onReceivedError!(
      facade,
      WebResourceRequest(
        url: WebUri('http://10.8.2.3:7777/login'),
        isForMainFrame: true,
      ),
      WebResourceError(
        description: 'cancelled redirect',
        type: WebResourceErrorType.CANCELLED,
      ),
    );
    await tester.pump();
    expect(importButton().onPressed, isNotNull);
    callbacks.onLoadStart!(facade, WebUri('http://10.8.2.3/old'));
    final pending = controller.pendingEvaluation = Completer<void>();
    callbacks.onLoadStop!(facade, WebUri('http://10.8.2.3/old'));
    callbacks.onLoadStart!(facade, WebUri('http://10.8.2.3/new'));
    pending.complete();
    controller.pendingEvaluation = null;
    await tester.pump();
    expect(importButton().onPressed, isNull);
    callbacks.onLoadStop!(facade, WebUri('http://10.8.2.3/new'));
    await tester.pumpAndSettle();
    expect(importButton().onPressed, isNotNull);
    final error = WebResourceError(
      description: 'secret URL should not appear',
      type: WebResourceErrorType.HOST_LOOKUP,
    );
    callbacks.onReceivedError!(
      facade,
      WebResourceRequest(
        url: WebUri('http://10.8.2.3/image'),
        isForMainFrame: false,
      ),
      error,
    );
    await tester.pump();
    expect(find.text('教务页面未能加载'), findsNothing);
    callbacks.onLoadStart!(facade, WebUri('http://10.8.2.3:7777/login'));
    callbacks.onReceivedError!(
      facade,
      WebResourceRequest(
        url: WebUri('http://10.8.2.3:7777/login?ticket=SECRET'),
        isForMainFrame: true,
      ),
      error,
    );
    callbacks.onLoadStop!(facade, WebUri('http://10.8.2.3:7777/login'));
    await tester.pump();
    expect(find.text('教务页面未能加载'), findsOneWidget);
    expect(find.textContaining('内网'), findsOneWidget);
    expect(find.textContaining('SECRET'), findsNothing);
    expect(importButton().onPressed, isNull);
    expect(controller.bootstraps, 3);
    await tester.tap(find.text('重新加载'));
    await tester.pump();
    expect(controller.reloads, 1);
    expect(importButton().onPressed, isNull);
    callbacks.onLoadStart!(facade, WebUri('http://10.8.2.3:7777/login'));
    callbacks.onLoadStop!(facade, WebUri('http://10.8.2.3:7777/login'));
    await tester.pump();
    expect(importButton().onPressed, isNotNull);
    callbacks.onReceivedHttpError!(
      facade,
      WebResourceRequest(
        url: WebUri('http://10.8.2.3:7777/login'),
        isForMainFrame: true,
      ),
      WebResourceResponse(statusCode: 403),
    );
    await tester.pump();
    expect(find.textContaining('拒绝'), findsOneWidget);
    expect(importButton().onPressed, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
