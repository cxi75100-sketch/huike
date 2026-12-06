import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart' hide Cookie;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:huike_timetable/features/import/pages/import_web_page.dart';
import 'package:huike_timetable/features/import/models/import_target.dart';
import 'package:huike_timetable/features/import/services/import_session.dart';
import 'package:huike_timetable/features/import/services/login_session_coordinator.dart';
import 'package:huike_timetable/features/schools/providers/school_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:huike_timetable/features/import/services/android_webview_lifecycle.dart';

import 'import_webview_test.dart' as redirects;
import 'login_recovery_flow_test.dart' as recovery;

const manager = MethodChannel(
  'com.pichillilorenzo/flutter_inappwebview_manager',
);

Future<void> until(WidgetTester tester, bool Function() predicate) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  while (!predicate() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  expect(predicate(), isTrue);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  redirects.main();
  recovery.main();

  testWidgets('revoked pending popup cannot attach after task cancellation', (
    tester,
  ) async {
    InAppWebViewController? main;
    InAppWebViewController? latePopup;
    int? window;
    var loaded = false;
    var revokedRequests = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final base = 'http://127.0.0.1:${server.port}';
    server.listen((request) async {
      if (request.uri.path == '/revoked') revokedRequests++;
      request.response.headers.contentType = ContentType.html;
      request.response.write('<html>synthetic pending window</html>');
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              Expanded(
                child: InAppWebView(
                  key: const ValueKey('pending-main'),
                  initialSettings: InAppWebViewSettings(
                    supportMultipleWindows: true,
                    javaScriptCanOpenWindowsAutomatically: true,
                  ),
                  initialUrlRequest: URLRequest(url: WebUri('$base/main')),
                  onWebViewCreated: (value) => main = value,
                  onLoadStop: (_, uri) => loaded = true,
                  onCreateWindow: (_, action) async {
                    expect(
                      await AndroidWebViewLifecycle().closePopup(
                        action.windowId,
                      ),
                      isTrue,
                    );
                    setState(() => window = action.windowId);
                    return true;
                  },
                ),
              ),
              if (window != null)
                Expanded(
                  child: InAppWebView(
                    windowId: window,
                    onWebViewCreated: (value) => latePopup = value,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await until(tester, () => main != null && loaded);
    await main!.evaluateJavascript(
      source: "window.open('$base/revoked','revoked');",
    );
    await until(tester, () => latePopup != null);
    expect(await AndroidWebViewLifecycle().close(latePopup!), isTrue);
    expect(revokedRequests, 0);
    expect(await main!.evaluateJavascript(source: '2+2'), 4);
    expect(await AndroidWebViewLifecycle().close(main!), isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets(
    'production popup user gesture, shared synthetic cookie, close and cancel barrier',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final base = 'http://127.0.0.1:${server.port}';
      var popupRequests = 0;
      var sharedCookie = false;
      server.listen((request) async {
        request.response.headers.contentType = ContentType.html;
        if (request.uri.path == '/popup') {
          popupRequests++;
          sharedCookie = request.cookies.any(
            (cookie) =>
                cookie.name == 'huike_stability_popup' &&
                cookie.value == 'synthetic',
          );
          request.response.write(
            '<html><body>Synthetic SSO popup</body></html>',
          );
        } else {
          request.response.cookies.add(
            Cookie('huike_stability_popup', 'synthetic')..path = '/',
          );
          request.response.write(
            '<html><head><meta name="viewport" content="width=device-width,initial-scale=1"></head><body style="margin:0"><a href="$base/popup" target="_blank" style="display:block;height:90px;font-size:24px">Synthetic SSO popup</a><input placeholder="Synthetic CAPTCHA"></body></html>',
          );
        }
        await request.response.close();
      });
      final container = ProviderContainer(
        overrides: [activeSchoolProvider.overrideWith((ref) => null)],
      );
      final coordinator = container.read(loginSessionCoordinatorProvider);
      final previousInput = tester.binding.shouldPropagateDevicePointerEvents;
      tester.binding.shouldPropagateDevicePointerEvents = true;
      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: ImportWebPage(
                host: '127.0.0.1',
                initialUrl: '$base/main',
                target: const ImportTarget(
                  localSchoolId: 'synthetic',
                  semesterId: 'synthetic',
                ),
              ),
            ),
          ),
        );
        await until(
          tester,
          () => find.byType(InAppWebView).evaluate().length == 1,
        );
        await Future<void>.delayed(const Duration(seconds: 1));
        await tester.pump();
        final task = container.read(importSessionProvider).task;
        final point =
            tester.getTopLeft(find.byType(InAppWebView)) + const Offset(70, 40);
        final ratio = tester.view.devicePixelRatio;
        // Hybrid native view: the host sends one real adb fixture tap.
        debugPrint(
          'STABILITY_NATIVE_TAP ${(point.dx * ratio).round()} ${(point.dy * ratio).round()}',
        );
        await until(tester, () => popupRequests > 0);
        expect(sharedCookie, isTrue);
        expect(find.byType(InAppWebView), findsNWidgets(2));
        expect(container.read(importSessionProvider).task, same(task));
        await tester.tap(find.text('关闭'));
        await tester.pump(const Duration(milliseconds: 600));
        await until(
          tester,
          () => find.byType(InAppWebView).evaluate().length == 1,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await coordinator.waitForRecovery().timeout(
          const Duration(seconds: 10),
        );
        expect(tester.takeException(), isNull);
      } finally {
        tester.binding.shouldPropagateDevicePointerEvents = previousInput;
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await coordinator.waitForRecovery().timeout(
          const Duration(seconds: 10),
        );
        container.dispose();
        await CookieManager.instance().deleteCookie(
          url: WebUri(base),
          name: 'huike_stability_popup',
          path: '/',
        );
        await server.close(force: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'native destroy ACK: loading, repeat close, after Flutter dispose, unknown ID',
    (tester) async {
      InAppWebViewController? controller;
      await tester.pumpWidget(
        MaterialApp(
          home: InAppWebView(
            initialData: InAppWebViewInitialData(
              data: '<html>synthetic pending page</html>',
            ),
            onWebViewCreated: (value) => controller = value,
          ),
        ),
      );
      await until(tester, () => controller != null);
      final id = controller!.getViewId();
      final lifecycle = AndroidWebViewLifecycle();
      expect(await lifecycle.close(controller!), isTrue);
      expect(
        await manager.invokeMethod<bool>('huikeClose', {'id': id}),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        await manager.invokeMethod<bool>('huikeClose', {'id': id}),
        isTrue,
      );
      expect(
        await manager.invokeMethod<bool>('huikeClose', {'id': -9999}),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'native renderer crash destroys window before event; fresh view works',
    (tester) async {
      InAppWebViewController? controller;
      var gone = false;
      var ready = false;
      await tester.pumpWidget(
        MaterialApp(
          home: InAppWebView(
            initialSettings: InAppWebViewSettings(useOnRenderProcessGone: true),
            initialData: InAppWebViewInitialData(
              data: '<html>synthetic crash fixture</html>',
            ),
            onWebViewCreated: (value) => controller = value,
            onLoadStop: (_, uri) => ready = true,
            onRenderProcessGone: (_, detail) => gone = true,
          ),
        ),
      );
      await until(tester, () => ready && controller != null);
      final id = controller!.getViewId();
      await controller!.loadUrl(
        urlRequest: URLRequest(url: WebUri('chrome://crash')),
      );
      await until(tester, () => gone);
      expect(
        await manager.invokeMethod<bool>('huikeClose', {'id': id}),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      ready = false;
      await tester.pumpWidget(
        MaterialApp(
          home: InAppWebView(
            initialData: InAppWebViewInitialData(
              data: '<html>synthetic recovered</html>',
            ),
            onLoadStop: (_, uri) => ready = true,
          ),
        ),
      );
      await until(tester, () => ready);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets('native popup same shared storage and independent destroy ACK', (
    tester,
  ) async {
    InAppWebViewController? main;
    InAppWebViewController? popup;
    int? window;
    var popupLoaded = false;
    var mainLoaded = false;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final base = 'http://127.0.0.1:${server.port}';
    server.listen((request) async {
      request.response.headers.contentType = ContentType.html;
      request.response.write(
        '<html><body>synthetic popup fixture</body></html>',
      );
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              Expanded(
                child: InAppWebView(
                  key: const ValueKey('main'),
                  initialSettings: InAppWebViewSettings(
                    supportMultipleWindows: true,
                    javaScriptCanOpenWindowsAutomatically: true,
                  ),
                  initialUrlRequest: URLRequest(url: WebUri('$base/main')),
                  onWebViewCreated: (value) => main = value,
                  onLoadStop: (_, uri) => mainLoaded = true,
                  onCreateWindow: (_, action) async {
                    setState(() => window = action.windowId);
                    return true;
                  },
                ),
              ),
              if (window != null)
                Expanded(
                  child: InAppWebView(
                    key: ValueKey(window),
                    windowId: window,
                    onWebViewCreated: (value) => popup = value,
                    onLoadStop: (_, uri) => popupLoaded = true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await until(tester, () => main != null && mainLoaded);
    await main!.evaluateJavascript(
      source:
          "localStorage.setItem('huike_stability_fixture','synthetic');window.open('$base/popup','fixture');",
    );
    await until(tester, () => popup != null && popupLoaded);
    expect(
      await popup!.evaluateJavascript(
        source: "localStorage.getItem('huike_stability_fixture')",
      ),
      'synthetic',
    );
    await main!.evaluateJavascript(
      source: "localStorage.removeItem('huike_stability_fixture');",
    );
    expect(await AndroidWebViewLifecycle().close(popup!), isTrue);
    expect(await main!.evaluateJavascript(source: '1+1'), 2);
    expect(await AndroidWebViewLifecycle().close(main!), isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
