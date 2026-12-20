import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'engine.dart';

class EngineEvent {
  EngineEvent(this.name, this.data, this.raw);
  final String name;
  final Map<String, dynamic> data;
  final String raw;

  @override
  String toString() => 'EngineEvent($name, $data)';
}

class EnginePrompt {
  const EnginePrompt({required this.type, required this.title, required this.text});
  final String type;
  final String title;
  final String text;
}

class EngineDisplay {
  const EngineDisplay({
    required this.index,
    required this.width,
    required this.height,
    required this.originalWidth,
    required this.originalHeight,
    required this.x,
    required this.y,
  });

  final int index;
  final int width;
  final int height;
  final int originalWidth;
  final int originalHeight;
  final int x;
  final int y;

  String get label {
    final w = originalWidth > 0 ? originalWidth : width;
    final h = originalHeight > 0 ? originalHeight : height;
    return '显示器 ${index + 1} · $w×$h';
  }
}

/// 引擎对外稳定接口：Web 预览使用空实现，原生端由 RustDeskNativeEngine 实现。
abstract class RustDeskEngineBase extends ChangeNotifier implements RemoteEngine {
  String get localId;
  String get localName;
  String get version;
  bool get initialized;
  bool get initializing;
  String? get error;
  String get status;
  bool get connected;
  String get sessionStatus;
  bool get connectionDirect;
  String get connectionStreamType;
  String? get lastError;
  ui.Image? get frameImage;
  int get frameWidth;
  int get frameHeight;
  int get activeDisplay;
  int get displayOffsetX;
  int get displayOffsetY;
  double get displayScale;
  List<EngineDisplay> get displays;
  EnginePrompt? get pendingPrompt;
  Stream<EngineEvent> get events;

  Future<void> initialize({
    String? deviceId,
    String? deviceName,
    String? appDir,
    String? homeDir,
  });

  /// 获取本机当前临时连接密码。
  Future<String> getTemporaryPassword();

  /// 刷新本机临时连接密码。
  Future<void> refreshTemporaryPassword();

  /// 设置本机固定连接密码（桌面端被控用）。
  Future<bool> setPermanentPassword(String password);

  /// 是否已设置固定连接密码。
  Future<bool> hasPermanentPassword();

  Future<void> sendMouseMove(int x, int y, {String? buttons});
  Future<void> sendMouseButton(String type, String button, {int x = 0, int y = 0});
  Future<void> sendMouseButtonRaw(String type, String button);
  Future<void> sendMouseRelative(int dx, int dy);
  Future<void> sendMouseWheel(int dx, int dy);
  Future<void> sendKey(
    String name, {
    required bool down,
    bool press = false,
    bool alt = false,
    bool ctrl = false,
    bool shift = false,
    bool command = false,
  });
  Future<void> sendText(String text);
  Future<void> submitPrompt(String value, {bool trustThisDevice = false});
  Future<void> refreshDisplay([int display = 0]);
  Future<void> switchDisplay(int display);
  Future<void> changeResolution(int width, int height);
  Future<void> setImageQuality(String quality);
  Future<void> setCustomFps(int fps);
  Future<void> setCustomImageQuality(int quality);
  Future<void> setTrackpadSpeed(int speed);
  Future<void> discoverLan();
  Future<String> getLanPeers();
  Future<void> setMainOption(String key, String value);
  Future<void> toggleSessionOption(String option);
  Future<String> getControllingClients();
  Future<int> measureLatency();
  String get peerPlatform;
  Future<void> reconnect();
  Future<void> sendPointer(String msg);
  Future<void> openTerminal(int terminalId, {int rows = 30, int cols = 100});
  Future<void> sendTerminalInput(int terminalId, String data);
  Future<void> resizeTerminal(int terminalId, int rows, int cols);
  Future<void> closeTerminal(int terminalId);
  Future<void> readRemoteDir(String path, {bool includeHidden = false});
  Future<String?> defaultDownloadDir();
  Future<int> downloadFile(String remotePath, String localPath, {bool includeHidden = false, bool isDir = false});
  Future<int> uploadFile(String localPath, String remoteDir, {bool includeHidden = false});
  Future<void> addPortForward(int localPort, String remoteHost, int remotePort);
  Future<void> removePortForward(int localPort);
}
