// ignore_for_file: deprecated_member_use
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class MacPermissionStatus {
  const MacPermissionStatus({required this.screenRecording, required this.accessibility, this.supported = true});
  final bool screenRecording;
  final bool accessibility;
  final bool supported;

  bool get allGranted => screenRecording && accessibility;
  bool get anyMissing => supported && (!screenRecording || !accessibility);
}

/// macOS 被控/控制权限检测：屏幕录制（采集画面）与辅助功能（键鼠注入）。
class MacPermissions {
  static const MethodChannel _channel = MethodChannel('whalelink/permissions');

  static bool get supported => !kIsWeb && Platform.isMacOS;

  static Future<MacPermissionStatus> status() async {
    if (!supported) return const MacPermissionStatus(screenRecording: true, accessibility: true, supported: false);
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('status');
      return MacPermissionStatus(
        screenRecording: raw?['screenRecording'] == true,
        accessibility: raw?['accessibility'] == true,
      );
    } catch (_) {
      return const MacPermissionStatus(screenRecording: false, accessibility: false);
    }
  }

  static Future<bool> requestScreenRecording() async {
    if (!supported) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('requestScreenRecording');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestAccessibility() async {
    if (!supported) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('requestAccessibility');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openScreenRecordingSettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openScreenRecordingSettings');
    } catch (_) {}
  }

  static Future<void> openAccessibilitySettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openAccessibilitySettings');
    } catch (_) {}
  }
}
