import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 只关闭指定原生窗口。ACK 表示 destroy() 已返回，不表示共享数据已擦除。
class AndroidWebViewLifecycle {
  final _closing = Expando<Future<bool>>();

  Future<bool> close(InAppWebViewController controller) {
    return _closing[controller] ??= _close(controller);
  }

  Future<bool> closePopup(int windowId) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      return await const MethodChannel(
                'com.pichillilorenzo/flutter_inappwebview_manager',
              )
              .invokeMethod<bool>('huikeClosePopup', {'windowId': windowId})
              .timeout(const Duration(seconds: 5)) ==
          true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _close(InAppWebViewController controller) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final id = controller.getViewId();
      final result =
          await const MethodChannel(
                'com.pichillilorenzo/flutter_inappwebview_manager',
              )
              .invokeMethod<bool>('huikeClose', {'id': id})
              .timeout(const Duration(seconds: 5));
      return result == true;
    } catch (_) {
      return false;
    }
  }
}

final androidWebViewLifecycleProvider = Provider<AndroidWebViewLifecycle>(
  (ref) => AndroidWebViewLifecycle(),
);
