import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huike_timetable/features/import/services/android_webview_lifecycle.dart';
import 'package:huike_timetable/features/import/services/import_session_cleaner.dart';

class _Controller extends PlatformInAppWebViewController {
  _Controller()
    : super.implementation(
        const PlatformInAppWebViewControllerCreationParams(id: 401),
      );
  @override
  dynamic getViewId() => 401;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(
    'com.pichillilorenzo/flutter_inappwebview_manager',
  );
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
  test('重复 close 共享原生 ACK，dispose 内存清理不调用全局缓存 API', () async {
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'huikeClose');
          expect(call.arguments, {'id': 401});
          calls++;
          return true;
        });
    final controller = InAppWebViewController.fromPlatform(
      platform: _Controller(),
    );
    final lifecycle = AndroidWebViewLifecycle();
    final first = lifecycle.close(controller);
    expect(lifecycle.close(controller), same(first));
    expect(await first, isTrue);
    expect(calls, 1);
    var cleared = 0;
    final cleaner = ImportSessionCleaner(() => cleared++);
    await cleaner.dispose();
    await cleaner.dispose();
    expect(cleared, 1);
  });
  test('native 拒绝关闭不得转换为成功 ACK', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => false);
    expect(
      await AndroidWebViewLifecycle().close(
        InAppWebViewController.fromPlatform(platform: _Controller()),
      ),
      isFalse,
    );
  });
  testWidgets('native ACK超时与迟到成功不会解锁已失败窗口', (tester) async {
    final pending = Completer<bool>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) => pending.future);
    final controller = InAppWebViewController.fromPlatform(
      platform: _Controller(),
    );
    final lifecycle = AndroidWebViewLifecycle();
    final closing = lifecycle.close(controller);
    await tester.pump(const Duration(seconds: 6));
    expect(await closing, isFalse);
    pending.complete(true);
    await tester.pump();
    expect(await lifecycle.close(controller), isFalse);
  });
}
