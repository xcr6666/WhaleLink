import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 桌面端窗口控制：退出远控全屏时恢复普通窗口，避免应用窗口停留在全屏/最大化。
class WindowControl {
  static const MethodChannel _channel = MethodChannel('whalelink/window');

  static Future<void> restoreWindowed() async {
    if (kIsWeb || !Platform.isMacOS) return;
    try {
      await _channel.invokeMethod<void>('restoreWindowed');
    } catch (_) {}
  }
}
