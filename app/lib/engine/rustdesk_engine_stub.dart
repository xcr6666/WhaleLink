import 'dart:async';
import 'dart:ui' as ui;

import 'engine.dart';
import 'engine_api.dart';

/// Web 预览/不支持的平台使用：不加载原生库，只保留界面可运行的占位状态。
class RustDeskEngineStub extends RustDeskEngineBase {
  @override
  String localId = '';
  @override
  String localName = '';
  @override
  String version = '';
  @override
  bool initialized = false;
  @override
  bool initializing = false;
  @override
  String? error;
  @override
  String status = '预览模式';
  @override
  bool connected = false;
  @override
  String sessionStatus = '';
  /// 引擎上报的真实连接方式（connection_ready 事件）：direct=true 为直连/P2P，否则中继。
  @override
  bool connectionDirect = false;
  @override
  String connectionStreamType = '';
  @override
  String? lastError;
  @override
  ui.Image? frameImage;
  @override
  int frameWidth = 0;
  @override
  int frameHeight = 0;
  @override
  int activeDisplay = 0;
  @override
  int displayOffsetX = 0;
  @override
  int displayOffsetY = 0;
  @override
  double displayScale = 1.0;
  @override
  List<EngineDisplay> displays = const <EngineDisplay>[];
  @override
  EnginePrompt? pendingPrompt;

  final StreamController<EngineEvent> _events = StreamController<EngineEvent>.broadcast();

  @override
  Stream<EngineEvent> get events => _events.stream;

  @override
  Future<void> initialize({String? deviceId, String? deviceName, String? appDir, String? homeDir}) async {
    status = '预览模式';
  }

  @override
  Future<EngineResult> connect(EngineConnectRequest request) async {
    return const EngineResult.error('当前平台不支持原生 RustDesk 引擎（Web 预览）');
  }

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> updateTemporaryPassword() async {}

  @override
  Future<void> sendMouseMove(int x, int y, {String? buttons}) async {}

  @override
  Future<void> sendMouseButton(String type, String button, {int x = 0, int y = 0}) async {}

  @override
  Future<void> sendMouseWheel(int dx, int dy) async {}

  @override
  Future<void> sendKey(String name, {required bool down, bool press = false, bool alt = false, bool ctrl = false, bool shift = false, bool command = false}) async {}

  @override
  Future<void> sendText(String text) async {}

  @override
  Future<void> submitPrompt(String value, {bool trustThisDevice = false}) async {}

  @override
  Future<void> refreshDisplay([int display = 0]) async {}

  @override
  Future<void> switchDisplay(int display) async {}

  @override
  Future<void> reconnect() async {}

  @override
  Future<void> sendPointer(String msg) async {}

  @override
  Future<void> openTerminal(int terminalId, {int rows = 30, int cols = 100}) async {}

  @override
  Future<void> sendTerminalInput(int terminalId, String data) async {}

  @override
  Future<void> resizeTerminal(int terminalId, int rows, int cols) async {}

  @override
  Future<void> closeTerminal(int terminalId) async {}

  @override
  Future<void> readRemoteDir(String path, {bool includeHidden = false}) async {}

  @override
  Future<String?> defaultDownloadDir() async => null;

  @override
  Future<int> downloadFile(String remotePath, String localPath, {bool includeHidden = false, bool isDir = false}) async => 0;

  @override
  Future<int> uploadFile(String localPath, String remoteDir, {bool includeHidden = false}) async => 0;

  @override
  Future<void> addPortForward(int localPort, String remoteHost, int remotePort) async {}

  @override
  Future<void> removePortForward(int localPort) async {}

  @override
  Future<String> getTemporaryPassword() async => '';

  @override
  Future<void> refreshTemporaryPassword() async {}

  @override
  Future<void> changeResolution(int width, int height) async {}

  @override
  Future<void> sendMouseButtonRaw(String type, String button) async {}

  @override
  Future<void> sendMouseRelative(int dx, int dy) async {}

  @override
  Future<void> setImageQuality(String quality) async {}

  @override
  Future<void> setCustomFps(int fps) async {}

  @override
  Future<void> setCustomImageQuality(int quality) async {}

  @override
  Future<void> setTrackpadSpeed(int speed) async {}

  @override
  Future<void> discoverLan() async {}

  @override
  Future<void> toggleSessionOption(String option) async {}

  @override
  Future<String> getControllingClients() async => '[]';

  @override
  Future<int> measureLatency() async => 0;

  @override
  String peerPlatform = '';

  @override
  Future<String> getLanPeers() async => '[]';

  @override
  Future<void> setMainOption(String key, String value) async {}

  @override
  Future<bool> setPermanentPassword(String password) async => true;

  @override
  Future<bool> hasPermanentPassword() async => false;

  @override
  void dispose() {
    _events.close();
    super.dispose();
  }
}
