import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:uuid/uuid.dart';

import '../models.dart';
import 'engine.dart';
import 'engine_api.dart';
import 'generated_bridge.dart';
import 'native_library.dart';
import 'settings_store.dart';

typedef _SessionGetRgbaNative = ffi.Pointer<ffi.Uint8> Function(ffi.Pointer<Utf8>, ffi.Int32);
typedef _SessionGetRgbaDart = ffi.Pointer<ffi.Uint8> Function(ffi.Pointer<Utf8>, int);
typedef _StartServerNative = ffi.Void Function();
typedef _StartServerDart = void Function();
typedef _HasPermanentPasswordNative = ffi.Int32 Function();
typedef _HasPermanentPasswordDart = int Function();

/// 真实 RustDesk Rust 引擎封装：单例加载动态库，管理初始化、会话、画面帧与输入。
class RustDeskNativeEngine extends RustDeskEngineBase {
  RustDeskNativeEngine._();

  static final RustDeskNativeEngine instance = RustDeskNativeEngine._();

  RustdeskImpl? _bind;
  ffi.DynamicLibrary? _library;
  _SessionGetRgbaDart? _sessionGetRgba;
  _StartServerDart? _startEmbeddedServer;
  _HasPermanentPasswordDart? _hasPermanentPasswordFn;
  StreamSubscription<String>? _globalSub;
  StreamSubscription<EventToUI>? _sessionSub;
  Future<void>? _initFuture;
  UuidValue? _sessionId;
  bool _watchOnly = false;
  bool _disconnecting = false;
  int _frameSeq = 0;
  int _lastAppliedSeq = 0;
  int _nextActId = 1000;
  bool _loggedFirstFrame = false;
  /// 测试或特殊模式下可关闭内嵌被控服务启动。
  bool startServerOnInit = true;
  final Uuid _uuid = const Uuid();
  final KeyValueStore _store = createKeyValueStore();
  final StreamController<EngineEvent> _eventsController = StreamController<EngineEvent>.broadcast();
  final List<EngineEvent> _recentEvents = <EngineEvent>[];
  List<Map<String, dynamic>> _displays = <Map<String, dynamic>>[];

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
  String status = '未初始化';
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
  String peerPlatform = '';
  String _lastIdServer = '';
  String _lastPeerCode = '';
  bool _lanFallbackTried = false;
  EngineConnectRequest? _activeRequest;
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
  int get displayOffsetX {
    if (activeDisplay >= 0 && activeDisplay < _displays.length) {
      return _asInt(_displays[activeDisplay]['x']);
    }
    return 0;
  }

  @override
  int get displayOffsetY {
    if (activeDisplay >= 0 && activeDisplay < _displays.length) {
      return _asInt(_displays[activeDisplay]['y']);
    }
    return 0;
  }

  @override
  double get displayScale {
    if (activeDisplay >= 0 && activeDisplay < _displays.length) {
      final d = _displays[activeDisplay];
      final width = _asInt(d['width']);
      final scaledWidth = _asInt(d['scaled_width']);
      if (width > 0 && scaledWidth > 0) {
        final scale = width / scaledWidth;
        return scale > 1.0 ? scale : 1.0;
      }
    }
    return 1.0;
  }

  @override
  List<EngineDisplay> get displays {
    final result = <EngineDisplay>[];
    for (var i = 0; i < _displays.length; i++) {
      final d = _displays[i];
      result.add(EngineDisplay(
        index: i,
        width: _asInt(d['width']),
        height: _asInt(d['height']),
        originalWidth: _asInt(d['original_width']),
        originalHeight: _asInt(d['original_height']),
        x: _asInt(d['x']),
        y: _asInt(d['y']),
      ));
    }
    return result;
  }

  @override
  EnginePrompt? pendingPrompt;

  @override
  Stream<EngineEvent> get events => _eventsController.stream;

  List<EngineEvent> get recentEvents => List<EngineEvent>.unmodifiable(_recentEvents);

  RustdeskImpl? get binding => _bind;

  @override
  Future<void> initialize({
    String? deviceId,
    String? deviceName,
    String? appDir,
    String? homeDir,
  }) {
    return _initFuture ??= _doInitialize(
      deviceId: deviceId,
      deviceName: deviceName,
      appDir: appDir,
      homeDir: homeDir,
    );
  }

  @override
  Future<String> getTemporaryPassword() async {
    final bind = _bind;
    if (bind == null) return '';
    try {
      return await bind.mainGetTemporaryPassword();
    } catch (e) {
      _log('get temporary password failed: $e');
      return '';
    }
  }

  @override
  Future<void> refreshTemporaryPassword() async {
    final bind = _bind;
    if (bind == null) return;
    try {
      await bind.mainUpdateTemporaryPassword();
    } catch (e) {
      _log('refresh temporary password failed: $e');
    }
  }

  @override
  Future<void> changeResolution(int width, int height) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionChangeResolution(
      sessionId: sid,
      display: activeDisplay,
      width: width,
      height: height,
    );
  }

  @override
  Future<void> setImageQuality(String quality) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionSetImageQuality(sessionId: sid, value: quality);
  }

  @override
  Future<void> setCustomFps(int fps) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionSetCustomFps(sessionId: sid, fps: fps);
  }

  @override
  Future<void> setCustomImageQuality(int quality) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionSetCustomImageQuality(sessionId: sid, value: quality);
  }

  @override
  Future<void> setTrackpadSpeed(int speed) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionSetTrackpadSpeed(sessionId: sid, value: speed);
  }

  @override
  Future<void> toggleSessionOption(String option) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    try {
      await bind.sessionToggleOption(sessionId: sid, value: option);
    } catch (e) {
      _log('toggleSessionOption $option failed: $e');
    }
  }

  @override
  Future<String> getControllingClients() async {
    final bind = _bind;
    if (bind == null) return '[]';
    try {
      return await bind.cmGetClientsState();
    } catch (e) {
      return '[]';
    }
  }

  @override
  Future<int> measureLatency() async {
    // 优先测直连对端 TCP 端口；否则测 ID 服务器 TCP 连通耗时（近似网络 RTT/握手耗时）。
    String host = '';
    int port = 21116;
    final code = _lastPeerCode.trim();
    final ipMatch = RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3})(?::(\d+))?$').firstMatch(code);
    if (ipMatch != null) {
      host = ipMatch.group(1)!;
      port = int.tryParse(ipMatch.group(2) ?? '') ?? 21118;
    } else {
      final server = _lastIdServer.trim();
      if (server.isNotEmpty) {
        final idx = server.lastIndexOf(':');
        if (idx > 0) {
          host = server.substring(0, idx);
          port = int.tryParse(server.substring(idx + 1)) ?? 21116;
        } else {
          host = server;
          port = 21116;
        }
      }
    }
    if (host.isEmpty) return 0;
    final sw = Stopwatch()..start();
    try {
      final sock = await Socket.connect(host, port, timeout: const Duration(seconds: 2));
      sw.stop();
      sock.destroy();
      return sw.elapsedMilliseconds.clamp(1, 9999);
    } catch (_) {
      return -1;
    }
  }

  @override
  Future<void> discoverLan() async {
    final bind = _bind;
    if (bind == null) return;
    try {
      await bind.mainDiscover();
    } catch (e) {
      _log('discoverLan failed: $e');
    }
  }

  @override
  Future<String> getLanPeers() async {
    final bind = _bind;
    if (bind == null) return '[]';
    try {
      return await bind.mainGetLanPeers();
    } catch (e) {
      _log('getLanPeers failed: $e');
      return '[]';
    }
  }

  @override
  Future<void> setMainOption(String key, String value) async {
    final bind = _bind;
    if (bind == null) return;
    try {
      await bind.mainSetOption(key: key, value: value);
    } catch (e) {
      _log('setMainOption $key failed: $e');
    }
  }

  @override
  Future<bool> setPermanentPassword(String password) async {
    final bind = _bind;
    if (bind == null) return false;
    try {
      return await bind.mainSetPermanentPasswordWithResult(password: password);
    } catch (e) {
      _log('set permanent password failed: $e');
      return false;
    }
  }

  @override
  Future<bool> hasPermanentPassword() async {
    final fn = _hasPermanentPasswordFn;
    if (fn == null) return false;
    try {
      return fn() != 0;
    } catch (e) {
      _log('has permanent password failed: $e');
      return false;
    }
  }

  Future<void> _doInitialize({
    String? deviceId,
    String? deviceName,
    String? appDir,
    String? homeDir,
  }) async {
    if (initialized) return;
    initializing = true;
    error = null;
    status = '初始化中';
    notifyListeners();
    try {
      final probe = NativeLibraryProbe.probe();
      if (!probe.available) {
        throw StateError(probe.error ?? '找不到 RustDesk 引擎动态库');
      }
      if (Platform.isIOS) {
        _library = ffi.DynamicLibrary.process();
      } else if (probe.path != null) {
        _library = ffi.DynamicLibrary.open(probe.path!);
      } else {
        throw StateError('无法打开 RustDesk 引擎动态库');
      }
      _sessionGetRgba = _library!.lookupFunction<_SessionGetRgbaNative, _SessionGetRgbaDart>('session_get_rgba');
      if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
        try {
          _startEmbeddedServer = _library!.lookupFunction<_StartServerNative, _StartServerDart>('start_whalelink_server');
          _hasPermanentPasswordFn = _library!.lookupFunction<_HasPermanentPasswordNative, _HasPermanentPasswordDart>('whalelink_has_permanent_password');
        } catch (e) {
          _log('embedded server symbols unavailable: $e');
        }
      }
      final bind = RustdeskImpl(_library!);
      _bind = bind;
      version = await bind.mainGetVersion();

      final dirs = _resolveDirs(appDir, homeDir);

      if (Platform.isMacOS) {
        try {
          await bind.mainStartIpcUrlServer();
        } catch (e) {
          _log('mainStartIpcUrlServer failed (non-fatal): $e');
        }
      }

      await _globalSub?.cancel();
      _globalSub = bind.startGlobalEventStream(appType: 'main').listen(
        _onGlobalEvent,
        onError: (Object e) => _log('global event stream error: $e'),
      );

      var id = deviceId;
      if (id == null || id.isEmpty) {
        id = await _systemGuid() ?? await _store.read('whalelink.deviceId') ?? '';
        if (id.isEmpty) {
          id = _uuid.v4();
          await _store.write('whalelink.deviceId', id);
        }
      }
      final name = (deviceName == null || deviceName.isEmpty)
          ? (Platform.localHostname.isNotEmpty ? Platform.localHostname : 'WhaleLink')
          : deviceName;

      await bind.mainDeviceId(id: id);
      await bind.mainDeviceName(name: name);
      await bind.mainSetHomeDir(home: dirs.home);
      if (Platform.isIOS) {
        // iOS 的 RustDesk 在 mainInit 前必须先用 mainGetDataDirIos 设置 APP_DIR，
        // 否则配置路径为空，ID/密钥无法持久化。
        try {
          bind.mainGetDataDirIos(appDir: dirs.app);
        } catch (e) {
          _log('mainGetDataDirIos failed: $e');
        }
      }
      await bind.mainInit(appDir: dirs.app, customClientConfig: '');
      if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
        // 开启局域网发现与 IP 直连（RustDesk 原生能力）：局域网内可被发现/直连，外网仍走配置的服务器。
        try {
          await bind.mainSetOption(key: 'enable-lan-discovery', value: 'Y');
          await bind.mainSetOption(key: 'direct-server', value: 'Y');
          _log('LAN discovery + direct IP enabled');
        } catch (e) {
          _log('enable LAN discovery/direct IP failed: $e');
        }
      }
      final inFlutterTest = Platform.environment['FLUTTER_TEST'] == 'true';
      _log('embedded server decision flag=$startServerOnInit flutterTest=$inFlutterTest noServer=${Platform.environment['WHALELINK_NO_SERVER']} fn=${_startEmbeddedServer != null}');
      if (_startEmbeddedServer != null && startServerOnInit && !inFlutterTest && Platform.environment['WHALELINK_NO_SERVER'] != '1') {
        try {
          _startEmbeddedServer!();
          _log('embedded RustDesk server start requested');
          try {
            await bind.mainCheckConnectStatus();
            _log('UI IPC status sync started');
          } catch (e) {
            _log('mainCheckConnectStatus failed: $e');
          }
          try {
            await bind.cmInit();
            _log('in-process CM IPC started');
          } catch (e) {
            _log('cmInit failed: $e');
          }
        } catch (e) {
          _log('embedded server start failed: $e');
        }
      }

      localName = name;
      final realId = await bind.mainGetMyId();
      localId = realId.isNotEmpty ? realId : id;
      if (version.isEmpty) version = await bind.mainGetVersion();
      initialized = true;
      error = null;
      status = '引擎就绪';
      _log('initialized version=$version id=$localId name=$localName appDir=${dirs.app}');
      notifyListeners();
      if (!kReleaseMode) {
        var e2ePeer = Platform.environment['WHALELINK_E2E_PEER'];
        var e2ePass = Platform.environment['WHALELINK_E2E_PASS'] ?? '';
        if (e2ePeer == null || e2ePeer.isEmpty) {
          try {
            final f = File('${dirs.app}/e2e_peer.txt');
            if (f.existsSync()) {
              final lines = f.readAsLinesSync();
              if (lines.isNotEmpty) e2ePeer = lines[0].trim();
              if (lines.length > 1) e2ePass = lines[1].trim();
            }
          } catch (_) {}
        }
        if (e2ePeer != null && e2ePeer.isNotEmpty) {
          _log('E2E autoconnect peer=$e2ePeer');
          unawaited(connect(EngineConnectRequest(
            code: e2ePeer,
            kind: LaunchKind.desktop,
            profile: ServerProfile.defaultRustDesk,
            password: e2ePass,
          )));
        }
      }
    } catch (e, st) {
      error = e.toString();
      status = '初始化失败';
      _log('initialize failed: $e\n$st');
      notifyListeners();
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  ({String app, String home}) _resolveDirs(String? appDir, String? homeDir) {
    String base;
    if (Platform.isAndroid || Platform.isIOS) {
      base = Directory.systemTemp.parent.path;
      final app = Directory('$base/WhaleLink');
      try {
        app.createSync(recursive: true);
      } catch (_) {}
      final appPath = app.path;
      return (app: appPath, home: homeDir ?? appPath);
    }
    if (appDir != null && appDir.isNotEmpty) {
      base = appDir;
    } else if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? Directory.current.path;
      base = '$home/Library/Application Support/WhaleLink';
    } else if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'] ?? Platform.environment['USERPROFILE'] ?? Directory.current.path;
      base = '$appData\\WhaleLink';
    } else {
      final home = Platform.environment['HOME'] ?? Directory.current.path;
      base = '$home/.local/share/whalelink';
    }
    try {
      Directory(base).createSync(recursive: true);
    } catch (_) {}
    return (app: base, home: (homeDir != null && homeDir.isNotEmpty) ? homeDir : base);
  }

  Future<String?> _systemGuid() async {
    try {
      if (Platform.isMacOS) {
        final result = await Process.run('ioreg', ['-rd1', '-c', 'IOPlatformExpertDevice']);
        final match = RegExp(r'"IOPlatformUUID"\s*=\s*"([^"]+)"').firstMatch(result.stdout.toString());
        if (match != null) return match.group(1);
      } else if (Platform.isLinux) {
        final file = File('/etc/machine-id');
        if (await file.exists()) {
          final value = (await file.readAsString()).trim();
          if (value.isNotEmpty) return value;
        }
      }
    } catch (_) {
      // 读取系统唯一标识失败时回退到本地持久化 UUID。
    }
    return null;
  }

  void _onGlobalEvent(String message) {
    try {
      final decoded = jsonDecode(message);
      if (decoded is Map) {
        final data = decoded.map((k, v) => MapEntry(k.toString(), v));
        final name = data['name']?.toString() ?? 'message';
        _emit(EngineEvent(name, data, message));
        if (data['error'] != null) {
          lastError = data['error'].toString();
        }
      }
    } catch (e) {
      _log('global event decode error: $e');
    }
  }

  void _emit(EngineEvent event) {
    _recentEvents.add(event);
    if (_recentEvents.length > 200) {
      _recentEvents.removeRange(0, _recentEvents.length - 200);
    }
    if (!_eventsController.isClosed) {
      _eventsController.add(event);
    }
  }

  @override
  Future<EngineResult> connect(EngineConnectRequest request) async {
    if (!initialized) {
      await initialize();
    }
    if (!initialized || _bind == null) {
      return EngineResult.error(error ?? '引擎初始化失败');
    }
    final bind = _bind!;
    final isDirectCode = RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?$').hasMatch(request.code.trim());
    if (!isDirectCode) {
      _lanFallbackTried = false;
      _activeRequest = request;
    }
    if (_sessionId != null) {
      await disconnect();
    }
    status = '连接中';
    sessionStatus = '正在连接 ${request.code}…';
    lastError = null;
    pendingPrompt = null;
    connected = false;
    connectionDirect = false;
    connectionStreamType = '';
    notifyListeners();
    try {
      final profileOptions = <String, String>{
        'custom-rendezvous-server': request.profile.idServer,
        'relay-server': request.profile.relayServer,
        'api-server': request.profile.apiServer,
        'key': request.profile.key,
      };
      final options = <String, String>{...profileOptions, ...request.options};
      for (final entry in options.entries) {
        if (entry.key == 'api-server' || entry.key == 'key') {
          await bind.mainSetOption(key: entry.key, value: entry.value);
        } else if (entry.value.isNotEmpty) {
          await bind.mainSetOption(key: entry.key, value: entry.value);
        }
      }

      _lastIdServer = request.profile.idServer;
      _lastPeerCode = request.code;
      final sessionId = _uuid.v4obj();
      final kind = request.kind;
      final addRes = bind.sessionAddSync(
        sessionId: sessionId,
        id: request.code,
        isFileTransfer: kind == LaunchKind.file,
        isViewCamera: false,
        isPortForward: kind == LaunchKind.portForward,
        isRdp: false,
        isTerminal: kind == LaunchKind.terminal,
        switchUuid: '',
        forceRelay: request.forceRelay,
        password: request.password,
        isSharedPassword: false,
        connToken: null,
        loginMethod: '',
      );
      if (addRes.isNotEmpty) {
        if (_isOfflineError(addRes) && _activeRequest != null) {
          // 服务器把设备标记离线时返回 ok 并异步切局域网直连，避免首页直接报错退出。
          unawaited(_tryLanFallback());
          return const EngineResult.ok('服务器离线，尝试局域网直连…');
        }
        status = '连接失败';
        lastError = addRes;
        sessionStatus = addRes;
        notifyListeners();
        return EngineResult.error(addRes);
      }
      _sessionId = sessionId;
      _watchOnly = request.watchOnly;
      _loggedFirstFrame = false;
      _displays = <Map<String, dynamic>>[];
      frameWidth = 0;
      frameHeight = 0;
      activeDisplay = 0;
      await _sessionSub?.cancel();
      _sessionSub = bind.sessionStart(sessionId: sessionId, id: request.code).listen(
        _onSessionEvent,
        onError: (Object e) {
          lastError = e.toString();
          sessionStatus = '会话流错误: $e';
          status = '连接失败';
          notifyListeners();
        },
      );
      _log('session start requested id=${request.code} session=${sessionId.toString()}');
      notifyListeners();
      return EngineResult.ok('正在连接 ${request.code}…');
    } catch (e, st) {
      lastError = e.toString();
      sessionStatus = e.toString();
      status = '连接失败';
      _log('connect failed: $e\n$st');
      notifyListeners();
      return EngineResult.error(e.toString());
    }
  }

  @override
  Future<void> disconnect() async {
    if (_disconnecting) return;
    _disconnecting = true;
    final bind = _bind;
    final sid = _sessionId;
    _sessionId = null;
    final sub = _sessionSub;
    _sessionSub = null;
    try {
      await sub?.cancel().timeout(const Duration(seconds: 2));
    } catch (_) {}
    if (bind != null && sid != null) {
      try {
        await bind.sessionClose(sessionId: sid).timeout(const Duration(seconds: 2));
      } catch (e) {
        _log('sessionClose failed: $e');
      }
    }
    connected = false;
    sessionStatus = '已断开';
    status = initialized ? '引擎就绪' : status;
    pendingPrompt = null;
    _clearFrame();
    _disconnecting = false;
    notifyListeners();
  }

  void _clearFrame() {
    final old = frameImage;
    frameImage = null;
    frameWidth = 0;
    frameHeight = 0;
    if (old != null) {
      _disposeImageLater(old);
    }
  }

  void _disposeImageLater(ui.Image image) {
    try {
      WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
    } catch (_) {
      image.dispose();
    }
  }

  void _onSessionEvent(EventToUI message) {
    if (message is EventToUI_Event) {
      final raw = message.field0;
      if (raw == 'close') {
        _log('session close event');
        connected = false;
        sessionStatus = '连接已断开';
        status = initialized ? '引擎就绪' : status;
        final pending = _sessionId;
        if (pending != null && !_disconnecting) {
          unawaited(disconnect());
        } else {
          notifyListeners();
        }
        return;
      }
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _handleSessionUiEvent(decoded.map((k, v) => MapEntry(k.toString(), v)));
        }
      } catch (e) {
        _log('session event decode error: $e');
      }
    } else if (message is EventToUI_Rgba) {
      _handleRgba(message.field0);
    } else if (message is EventToUI_Texture) {
      _log('texture event display=${message.field0} gpu=${message.field1}; using software RGBA path');
    } else if (message is EventToUI_Cursor) {
      // 光标形状暂未绘制到远程画布，保留事件供后续扩展。
    }
  }

  void _handleSessionUiEvent(Map<String, dynamic> evt) {
    final name = evt['name']?.toString() ?? '';
    _emit(EngineEvent(name, evt, jsonEncode(evt)));
    switch (name) {
      case 'peer_info':
        peerPlatform = evt['platform']?.toString() ?? '';
        try {
          final displaysRaw = evt['displays'];
          if (displaysRaw is String && displaysRaw.isNotEmpty) {
            final decoded = jsonDecode(displaysRaw);
            if (decoded is List) {
              _displays = decoded.whereType<Map>().map((e) => e.map((k, v) => MapEntry(k.toString(), v))).toList();
              if (_displays.isNotEmpty) {
                final d = _displays[activeDisplay < _displays.length ? activeDisplay : 0];
                frameWidth = _asInt(d['width']);
                frameHeight = _asInt(d['height']);
              }
              _log('peer_info displays=${jsonEncode(_displays)} frame=${frameWidth}x$frameHeight scale=$displayScale');
            }
          }
          final current = evt['current_display'];
          if (current != null) {
            activeDisplay = int.tryParse(current.toString()) ?? activeDisplay;
          }
          sessionStatus = '已获取设备信息 ${evt['hostname'] ?? ''}'.trim();
        } catch (e) {
          _log('peer_info parse error: $e');
        }
        notifyListeners();
        break;
      case 'connection_ready':
        connected = true;
        status = '已连接';
        final secure = evt['secure'] == 'true';
        final direct = evt['direct'] == 'true';
        connectionDirect = direct;
        connectionStreamType = evt['stream_type']?.toString() ?? '';
        sessionStatus = '${secure ? '加密' : '未加密'} · ${direct ? '直连' : '中继'}';
        _log('connection_ready secure=$secure direct=$direct');
        if (_watchOnly) {
          unawaited(_applyViewOnly());
        }
        notifyListeners();
        break;
      case 'msgbox':
        _handleMsgBox(evt);
        break;
      case 'close_connection':
        connected = false;
        sessionStatus = '连接已断开';
        status = initialized ? '引擎就绪' : status;
        notifyListeners();
        break;
      case 'toast':
        sessionStatus = evt['text']?.toString() ?? sessionStatus;
        notifyListeners();
        break;
      case 'permission':
        _log('permission ${jsonEncode(evt)}');
        break;
      case 'update_privacy_mode':
      case 'cursor_id':
      case 'cursor_position':
      case 'sync_peer_info':
      case 'sync_platform_additions':
      case 'fingerprint':
        break;
      case 'switch_display':
        final display = int.tryParse(evt['display']?.toString() ?? '');
        if (display != null && display >= 0) {
          activeDisplay = display;
          if (display < _displays.length) {
            final d = _displays[display];
            frameWidth = _asInt(d['width']);
            frameHeight = _asInt(d['height']);
          }
          notifyListeners();
        }
        break;
      default:
        break;
    }
  }

  bool _isOfflineError(String? text) {
    final t = (text ?? '').toLowerCase();
    return t.contains('offline') || t.contains('离线');
  }

  String? _pickPeerIp(Map peer) {
    final ipMac = peer['ip_mac'];
    if (ipMac is! Map) return null;
    for (final k in ipMac.keys) {
      final ip = k.toString();
      if (RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$').hasMatch(ip) && !ip.startsWith('127.')) return ip;
    }
    return null;
  }

  Future<String?> _findPeerLanIp(String peerId) async {
    final bind = _bind;
    if (bind == null) return null;
    Future<String?> lookup() async {
      try {
        final raw = await bind.mainGetLanPeers();
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final p in decoded) {
            if (p is Map && p['id']?.toString() == peerId) {
              final ip = _pickPeerIp(p);
              if (ip != null) return ip;
            }
          }
        }
      } catch (_) {}
      return null;
    }

    var ip = await lookup();
    if (ip != null) return ip;
    try {
      await bind.mainDiscover();
    } catch (_) {}
    ip = await lookup();
    return ip;
  }

  Future<void> _tryLanFallback() async {
    if (_lanFallbackTried) return;
    final req = _activeRequest;
    if (req == null) return;
    if (req.forceRelay) return;
    final code = req.code.trim();
    if (RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?$').hasMatch(code)) return;
    _lanFallbackTried = true;
    final ip = await _findPeerLanIp(code);
    if (ip == null) return;
    final directCode = '$ip:21118';
    _log('ID connect offline for $code; fallback LAN direct $directCode');
    sessionStatus = '服务器离线，正在尝试局域网直连 $directCode…';
    lastError = null;
    notifyListeners();
    try {
      await disconnect();
    } catch (_) {}
    final directReq = EngineConnectRequest(
      code: directCode,
      kind: req.kind,
      profile: req.profile,
      password: req.password,
      watchOnly: req.watchOnly,
      forceRelay: false,
      options: req.options,
    );
    _activeRequest = directReq;
    await connect(directReq);
  }

  void _handleMsgBox(Map<String, dynamic> evt) {
    final type = evt['type']?.toString() ?? '';
    final title = evt['title']?.toString() ?? '';
    final text = evt['text']?.toString() ?? '';
    _log('msgbox type=$type title=$title text=$text');
    if (type == 'input-password' || type == 're-input-password') {
      pendingPrompt = EnginePrompt(type: 'password', title: title.isEmpty ? '输入连接密码' : title, text: text);
      lastError = text.isNotEmpty ? text : title;
      sessionStatus = text.isNotEmpty ? text : '需要输入连接密码';
    } else if (type == 'input-2fa') {
      pendingPrompt = EnginePrompt(type: '2fa', title: title.isEmpty ? '两步验证' : title, text: text);
      lastError = text.isNotEmpty ? text : title;
      sessionStatus = text.isNotEmpty ? text : '需要两步验证码';
    } else if (type.contains('error') || title == 'Connection Error' || type == 'restarting-show') {
      lastError = title.isNotEmpty ? '$title: $text' : text;
      sessionStatus = lastError ?? '连接失败';
      if (title == 'Connection Error' || type == 'error') {
        status = '连接失败';
      }
      if (_isOfflineError(lastError) && !_lanFallbackTried) {
        unawaited(_tryLanFallback());
      }
    } else if (title.isNotEmpty || text.isNotEmpty) {
      sessionStatus = [title, text].where((s) => s.isNotEmpty).join(' · ');
    }
    notifyListeners();
  }

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  void _handleRgba(int display) {
    final bind = _bind;
    final sid = _sessionId;
    final getRgba = _sessionGetRgba;
    if (bind == null || sid == null || getRgba == null) return;
    try {
      final size = bind.sessionGetRgbaSize(sessionId: sid, display: display);
      if (size <= 0) {
        bind.sessionNextRgba(sessionId: sid, display: display);
        return;
      }
      final sidPtr = sid.toString().toNativeUtf8();
      ffi.Pointer<ffi.Uint8> ptr;
      try {
        ptr = getRgba(sidPtr, display);
      } finally {
        malloc.free(sidPtr);
      }
      if (ptr == ffi.nullptr) {
        bind.sessionNextRgba(sessionId: sid, display: display);
        return;
      }
      final bytes = Uint8List.fromList(ptr.asTypedList(size));
      bind.sessionNextRgba(sessionId: sid, display: display);

      var width = frameWidth;
      var height = frameHeight;
      if (display >= 0 && display < _displays.length) {
        final d = _displays[display];
        width = _asInt(d['width']);
        height = _asInt(d['height']);
      }
      if (width <= 0 || height <= 0) {
        return;
      }
      if (width * height * 4 != size) {
        // 尺寸不一致时按已知宽度重算高度（部分缩放下宽高取整会有 1 像素差异）。
        final computed = size ~/ (width * 4);
        if (computed > 0) {
          height = computed;
        } else {
          return;
        }
      }
      activeDisplay = display;
      _decodeFrame(bytes, width, height, display);
    } catch (e) {
      _log('rgba error: $e');
    }
  }

  void _decodeFrame(Uint8List bytes, int width, int height, int display) {
    final seq = ++_frameSeq;
    final format = (Platform.isWindows || Platform.isLinux) ? ui.PixelFormat.rgba8888 : ui.PixelFormat.bgra8888;
    ui.decodeImageFromPixels(bytes, width, height, format, (ui.Image image) {
      if (seq < _lastAppliedSeq) {
        image.dispose();
        return;
      }
      _lastAppliedSeq = seq;
      final old = frameImage;
      frameImage = image;
      frameWidth = width;
      frameHeight = height;
      activeDisplay = display;
      if (!_loggedFirstFrame) {
        _loggedFirstFrame = true;
        _log('first frame ${width}x$height display=$display');
      }
      notifyListeners();
      if (old != null) {
        _disposeImageLater(old);
      }
    }, rowBytes: width * 4);
  }

  @override
  Future<void> updateTemporaryPassword() async {}

  @override
  Future<void> sendMouseMove(int x, int y, {String? buttons}) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    final msg = <String, String>{'x': '$x', 'y': '$y'};
    if (buttons != null && buttons.isNotEmpty) msg['buttons'] = buttons;
    await bind.sessionSendMouse(sessionId: sid, msg: jsonEncode(msg));
  }

  @override
  Future<void> sendMouseButton(String type, String button, {int x = 0, int y = 0}) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    if (type == 'down') {
      // 先把光标移动到点击位置，等 Rust 侧处理完成后再发按下事件，避免并发导致顺序错乱。
      await bind.sessionSendMouse(sessionId: sid, msg: jsonEncode({'x': '$x', 'y': '$y'}));
    }
    await bind.sessionSendMouse(sessionId: sid, msg: jsonEncode({'type': type, 'buttons': button}));
  }

  @override
  Future<void> sendMouseButtonRaw(String type, String button) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionSendMouse(sessionId: sid, msg: jsonEncode({'type': type, 'buttons': button}));
  }

  @override
  Future<void> sendMouseRelative(int dx, int dy) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionSendMouse(sessionId: sid, msg: jsonEncode({'type': 'move_relative', 'x': '$dx', 'y': '$dy'}));
  }

  @override
  Future<void> sendMouseWheel(int dx, int dy) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionSendMouse(sessionId: sid, msg: jsonEncode({'type': 'wheel', 'x': '$dx', 'y': '$dy'}));
  }

  @override
  Future<void> sendKey(
    String name, {
    required bool down,
    bool press = false,
    bool alt = false,
    bool ctrl = false,
    bool shift = false,
    bool command = false,
  }) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionInputKey(
      sessionId: sid,
      name: name,
      down: down,
      press: press,
      alt: alt,
      ctrl: ctrl,
      shift: shift,
      command: command,
    );
  }

  @override
  Future<void> sendText(String text) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null || text.isEmpty) return;
    await bind.sessionInputString(sessionId: sid, value: text);
  }

  @override
  Future<void> submitPrompt(String value, {bool trustThisDevice = false}) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    final prompt = pendingPrompt;
    pendingPrompt = null;
    if (prompt?.type == '2fa') {
      await bind.sessionSend2Fa(sessionId: sid, code: value, trustThisDevice: trustThisDevice);
    } else {
      await bind.sessionLogin(
        sessionId: sid,
        osUsername: '',
        osPassword: '',
        password: value,
        remember: false,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> refreshDisplay([int display = 0]) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionRefresh(sessionId: sid, display: display);
  }

  @override
  Future<void> switchDisplay(int display) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    if (display < 0 || display >= _displays.length) return;
    activeDisplay = display;
    final d = _displays[display];
    frameWidth = _asInt(d['width']);
    frameHeight = _asInt(d['height']);
    notifyListeners();
    await bind.sessionSwitchDisplay(isDesktop: true, sessionId: sid, value: Int32List.fromList([display]));
    await bind.sessionRefresh(sessionId: sid, display: display);
  }

  @override
  Future<void> reconnect() async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    lastError = null;
    status = '连接中';
    sessionStatus = '正在重连…';
    notifyListeners();
    await bind.sessionReconnect(sessionId: sid, forceRelay: false);
  }

  @override
  Future<void> sendPointer(String msg) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionSendPointer(sessionId: sid, msg: msg);
  }

  @override
  Future<void> openTerminal(int terminalId, {int rows = 30, int cols = 100}) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionOpenTerminal(sessionId: sid, terminalId: terminalId, rows: rows, cols: cols);
  }

  @override
  Future<void> sendTerminalInput(int terminalId, String data) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null || data.isEmpty) return;
    await bind.sessionSendTerminalInput(sessionId: sid, terminalId: terminalId, data: data);
  }

  @override
  Future<void> resizeTerminal(int terminalId, int rows, int cols) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionResizeTerminal(sessionId: sid, terminalId: terminalId, rows: rows, cols: cols);
  }

  @override
  Future<void> closeTerminal(int terminalId) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionCloseTerminal(sessionId: sid, terminalId: terminalId);
  }

  @override
  Future<void> readRemoteDir(String path, {bool includeHidden = false}) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionReadRemoteDir(sessionId: sid, path: path, includeHidden: includeHidden);
  }

  @override
  Future<String?> defaultDownloadDir() async {
    try {
      String? base;
      if (Platform.isAndroid || Platform.isIOS) {
        base = Directory.systemTemp.parent.path;
      } else if (Platform.isMacOS || Platform.isLinux) {
        final home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) base = '$home/Downloads';
      } else if (Platform.isWindows) {
        final profile = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
        if (profile != null && profile.isNotEmpty) base = '$profile\\Downloads';
      }
      if (base == null || base.isEmpty) return null;
      final dir = Directory('$base${Platform.pathSeparator}WhaleLink');
      await dir.create(recursive: true);
      return dir.path;
    } catch (e) {
      _log('defaultDownloadDir failed: $e');
      return null;
    }
  }

  @override
  Future<int> downloadFile(String remotePath, String localPath, {bool includeHidden = false, bool isDir = false}) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return -1;
    final actId = _nextActId++;
    await bind.sessionSendFiles(
      sessionId: sid,
      actId: actId,
      path: remotePath,
      to: localPath,
      fileNum: 0,
      includeHidden: includeHidden,
      isRemote: true,
      isDir: isDir,
    );
    return actId;
  }

  @override
  Future<int> uploadFile(String localPath, String remoteDir, {bool includeHidden = false}) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return -1;
    final actId = _nextActId++;
    final sep = remoteDir.contains('\\') && !remoteDir.contains('/') ? '\\' : '/';
    final parts = localPath.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
    final name = parts.isEmpty ? localPath : parts.last;
    final to = remoteDir.isEmpty
        ? name
        : (remoteDir.endsWith('/') || remoteDir.endsWith('\\') ? '$remoteDir$name' : '$remoteDir$sep$name');
    await bind.sessionSendFiles(
      sessionId: sid,
      actId: actId,
      path: localPath,
      to: to,
      fileNum: 0,
      includeHidden: includeHidden,
      isRemote: false,
      isDir: false,
    );
    return actId;
  }

  @override
  Future<void> addPortForward(int localPort, String remoteHost, int remotePort) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionAddPortForward(
      sessionId: sid,
      localPort: localPort,
      remoteHost: remoteHost,
      remotePort: remotePort,
    );
  }

  @override
  Future<void> removePortForward(int localPort) async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    await bind.sessionRemovePortForward(sessionId: sid, localPort: localPort);
  }

  Future<void> _applyViewOnly() async {
    final bind = _bind;
    final sid = _sessionId;
    if (bind == null || sid == null) return;
    try {
      final current = bind.sessionGetToggleOptionSync(sessionId: sid, arg: 'view-only');
      if (!current) {
        await bind.sessionToggleOption(sessionId: sid, value: 'view-only');
      }
    } catch (e) {
      _log('apply view-only failed: $e');
    }
  }

  void _log(String message) {
    debugPrint('[WhaleLinkEngine] $message');
    if (Platform.isMacOS) {
      try {
        final home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) {
          final dir = Directory('$home/Library/Logs/WhaleLink');
          if (!dir.existsSync()) dir.createSync(recursive: true);
          File('${dir.path}/engine.log').writeAsStringSync(
            '${DateTime.now().toIso8601String()} $message\n',
            mode: FileMode.append,
            flush: true,
          );
        }
      } catch (_) {}
    }
  }
}
