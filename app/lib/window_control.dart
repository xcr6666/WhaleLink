import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 桌面端窗口控制：最小化保持远控、退出全屏时恢复普通窗口。
class WindowControl {
  static const MethodChannel _channel = MethodChannel('whalelink/window');
  static bool get _supported => !kIsWeb && (Platform.isMacOS || Platform.isWindows);

  static Future<void> restoreWindowed() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('restoreWindowed');
    } catch (_) {}
  }

  static Future<void> minimize() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('minimizeWindow');
    } catch (_) {}
  }
}
