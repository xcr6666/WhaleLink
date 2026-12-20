// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'engine/engine_api.dart';
import 'mac_permissions.dart';
import 'window_control.dart';
import 'virtual_mouse_cursor.dart';
import 'engine/settings_store.dart';
import 'models.dart';
import 'theme.dart';

/// 远程会话页：显示远端 RGBA 画面，捕获鼠标/键盘/触控并转发给 RustDesk 引擎。
class SessionPage extends StatefulWidget {
  const SessionPage({
    super.key,
    required this.engine,
    required this.peerId,
    this.kind = LaunchKind.desktop,
    this.watchOnly = false,
  });
  final RustDeskEngineBase engine;
  final String peerId;
  final LaunchKind kind;
  final bool watchOnly;

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'remote-session');
  bool _dialogShowing = false;
  bool _disconnecting = false;
  String? _pressedButton;
  Offset? _lastRemotePoint;
  StreamSubscription<EngineEvent>? _eventSub;
  final TextEditingController _terminalInputController = TextEditingController();
  final ScrollController _terminalScrollController = ScrollController();
  final StringBuffer _terminalBuffer = StringBuffer();
  bool _terminalOpenRequested = false;
  bool _terminalClosed = false;
  final List<Map<String, dynamic>> _fileEntries = <Map<String, dynamic>>[];
  String _filePath = '';
  bool _fileLoading = false;
  bool _fileRequested = false;
  String? _fileError;
  int _fileLoadSeq = 0;
  Timer? _fileTimeoutTimer;
  int? _downloadJobId;
  String? _downloadName;
  int _downloadTotal = 0;
  int _downloadFinished = 0;
  String? _downloadStatus;
  bool _transferIsUpload = false;
  final TextEditingController _pfLocalController = TextEditingController(text: '8080');
  final TextEditingController _pfRemoteHostController = TextEditingController(text: '127.0.0.1');
  final TextEditingController _pfRemotePortController = TextEditingController(text: '80');
  final List<Map<String, dynamic>> _portForwards = <Map<String, dynamic>>[];
  String? _pfError;

  // 触摸手势状态（手机端远控）。
  final Map<int, Offset> _touchPoints = <int, Offset>{};
  int? _singleTouchId;
  Offset? _singleTouchStart;
  Offset? _singleTouchLast;
  bool _singleTouchMoved = false;
  bool _singleTouchLongPress = false;
  Timer? _longPressTimer;
  bool _twoFingerGesture = false;
  String _twoFingerMode = 'none'; // none / undecided / scroll / pinch / pan / three
  bool _singleTouchDragging = false;
  bool _threeFingerHandled = false;
  Offset? _threeFingerStartCenter;
  Offset _twoFingerCenter = Offset.zero;
  double _twoFingerMoved = 0;
  Offset _twoFingerScrollAccum = Offset.zero;
  DateTime? _lastTapTime;
  Offset? _lastTapLocal;

  // 手机端 RustDesk 风格控制栏状态。
  bool _stickyCtrl = false;
  bool _stickyAlt = false;
  bool _stickyShift = false;
  bool _stickyCmd = false;
  bool _landscape = false;
  bool _fullscreen = false;
  bool _trackpadMode = false;
  Offset? _virtualCursor;
  String _quality = 'balanced';
  int _fps = 0;
  bool _screenshotBusy = false;
  bool _clipboardEnabled = true;
  bool _pinStatusInfo = false;
  int _latencyMs = 0;
  int _latencyTick = 0;
  bool _measuringLatency = false;
  String _selectedResolution = 'follow';
  int _sessionSeconds = 0;
  int _currentFps = 0;
  bool _appliedAutoFps = false;
  int _frameCounter = 0;
  Timer? _infoTimer;
  bool _barsVisible = true;
  Timer? _barsHideTimer;
  double _zoom = 1.0;
  Offset _pan = Offset.zero;
  double _pinchStartDist = 0;
  double _pinchStartZoom = 1;
  Offset _pinchStartPan = Offset.zero;
  Offset _pinchStartCenter = Offset.zero;
  final TextEditingController _mobileTextController = TextEditingController();

  bool get _isTerminal => widget.kind == LaunchKind.terminal;
  bool get _isFile => widget.kind == LaunchKind.file;
  bool get _isMobilePlatform => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    _fullscreen = false;
    _barsVisible = true;
    // 手机端默认直接触屏操作；需要相对移动/可见光标时再手动切到「虚拟鼠标」。
    _trackpadMode = false;
    _dropChannel.setMethodCallHandler(_onDropCall);
    widget.engine.addListener(_onEngineChanged);
    _eventSub = widget.engine.events.listen(_onEngineEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      if (widget.engine.connected) _scheduleBarsHide();
    });
    _infoTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (widget.engine.connected) _sessionSeconds++;
        _currentFps = _frameCounter;
        _frameCounter = 0;
        _latencyTick++;
      });
      if (widget.engine.connected && _latencyTick % 4 == 0 && !_measuringLatency) {
        _measureLatency();
      }
    });
  }

  @override
  void dispose() {
    if (!_isMobilePlatform) unawaited(WindowControl.restoreWindowed());
    if (_isMobilePlatform) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _dropChannel.setMethodCallHandler(null);
    widget.engine.removeListener(_onEngineChanged);
    _eventSub?.cancel();
    _focusNode.dispose();
    _terminalInputController.dispose();
    _mobileTextController.dispose();
    _longPressTimer?.cancel();
    _barsHideTimer?.cancel();
    _infoTimer?.cancel();
    _terminalScrollController.dispose();
    _pfLocalController.dispose();
    _pfRemoteHostController.dispose();
    _pfRemotePortController.dispose();
    _fileTimeoutTimer?.cancel();
    super.dispose();
  }

  void _onEngineEvent(EngineEvent event) {
    if (event.name == 'clipboard') {
      final content = event.data['content'];
      if (content is String && content.isNotEmpty) {
        Clipboard.setData(ClipboardData(text: content));
      }
    } else if (_isTerminal && event.name == 'terminal_response') {
      _handleTerminalEvent(event.data);
    } else if (_isFile && event.name == 'file_dir') {
      _handleFileDir(event.data);
    } else if (_isFile && (event.name == 'job_progress' || event.name == 'job_done' || event.name == 'job_error')) {
      _handleJobEvent(event);
    }
  }

  void _handleJobEvent(EngineEvent event) {
    final id = int.tryParse(event.data['id']?.toString() ?? '');
    if (id == null || id != _downloadJobId) return;
    final verb = _transferIsUpload ? '上传' : '下载';
    if (event.name == 'job_progress') {
      final finished = int.tryParse(event.data['finished_size']?.toString() ?? '') ?? _downloadFinished;
      final speed = double.tryParse(event.data['speed']?.toString() ?? '') ?? 0;
      if (!mounted) return;
      setState(() {
        _downloadFinished = finished;
        _downloadStatus = '$verb中 ${_downloadName ?? ''} · ${_formatSize(finished)}${speed > 0 ? ' · ${_formatSize(speed.round())}/s' : ''}';
      });
    } else if (event.name == 'job_done') {
      if (!mounted) return;
      setState(() {
        _downloadStatus = '$verb完成：${_downloadName ?? ''}';
        _downloadFinished = _downloadTotal > 0 ? _downloadTotal : _downloadFinished;
      });
      if (_transferIsUpload) {
        _loadRemoteDir(_filePath);
      }
    } else if (event.name == 'job_error') {
      if (!mounted) return;
      setState(() => _downloadStatus = '$verb失败：${event.data['err'] ?? '未知错误'}');
    }
  }

  void _onEngineChanged() {
    if (!mounted) return;
    final e = widget.engine;
    if (e.connected) _frameCounter++;
    if (e.connected && !_appliedAutoFps) {
      _appliedAutoFps = true;
      // RustDesk 默认 custom_fps=None 会被当成 30 上限；连接建立后主动请求高上限，由引擎自动按解码能力调节（跟随被控端）。
      Future.microtask(() async {
        try {
          await e.setImageQuality(_quality);
          if (_quality == 'custom') await e.setCustomImageQuality(100);
          await e.setCustomFps(_fps == 0 ? 60 : _fps);
        } catch (_) {}
      });
    }
    setState(() {});
    if (e.connected) {
      if (_barsVisible && _barsHideTimer == null) _scheduleBarsHide();
    } else {
      _barsHideTimer?.cancel();
      _barsHideTimer = null;
      if (!_barsVisible) setState(() => _barsVisible = true);
    }
    if (_isTerminal && e.connected && !_terminalOpenRequested) {
      _terminalOpenRequested = true;
      e.openTerminal(1, rows: 30, cols: 100);
    }
    if (_isFile && e.connected && !_fileRequested) {
      _fileRequested = true;
      _loadRemoteDir('');
    }
    final prompt = widget.engine.pendingPrompt;
    if (prompt != null && !_dialogShowing) {
      _showPrompt(prompt);
    }
  }

  void _handleTerminalEvent(Map<String, dynamic> evt) {
    final tid = int.tryParse(evt['terminal_id']?.toString() ?? '1') ?? 1;
    if (tid != 1) return;
    final type = evt['type']?.toString();
    if (type == 'opened') {
      final success = evt['success'] == true || evt['success'] == 'true';
      if (!success) {
        _appendTerminal('\r\n[终端打开失败] ${evt['message'] ?? ''}\r\n');
      }
      if (mounted) setState(() {});
    } else if (type == 'data') {
      final raw = evt['data'];
      var text = '';
      if (raw is String) {
        try {
          text = utf8.decode(base64Decode(raw), allowMalformed: true);
        } catch (_) {
          text = raw;
        }
      }
      _appendTerminal(text);
    } else if (type == 'closed') {
      _terminalClosed = true;
      _appendTerminal('\r\n[终端已关闭]\r\n');
    } else if (type == 'error') {
      _appendTerminal('\r\n[错误] ${evt['message'] ?? ''}\r\n');
    }
  }

  void _appendTerminal(String text) {
    if (text.isEmpty) return;
    _terminalBuffer.write(text);
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_terminalScrollController.hasClients) {
        _terminalScrollController.jumpTo(_terminalScrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _sendTerminalLine() async {
    if (widget.watchOnly) return;
    final text = _terminalInputController.text;
    _terminalInputController.clear();
    await widget.engine.sendTerminalInput(1, '$text\r');
    if (mounted) setState(() {});
  }

  Future<void> _loadRemoteDir(String path) async {
    final seq = ++_fileLoadSeq;
    if (mounted) {
      setState(() {
        _fileLoading = true;
        _fileError = null;
      });
    }
    _fileTimeoutTimer?.cancel();
    _fileTimeoutTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && seq == _fileLoadSeq && _fileLoading) {
        setState(() {
          _fileLoading = false;
          _fileError = '读取远程目录超时，请检查被控端文件传输服务';
        });
      }
    });
    try {
      await widget.engine.readRemoteDir(path, includeHidden: false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _fileLoading = false;
          _fileError = e.toString();
        });
      }
    }
  }

  void _handleFileDir(Map<String, dynamic> evt) {
    try {
      final raw = evt['value'];
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is Map) {
        _fileTimeoutTimer?.cancel();
        final path = decoded['path']?.toString() ?? '';
        final entries = (decoded['entries'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
            .toList();
        if (!mounted) return;
        setState(() {
          _filePath = path;
          _fileEntries
            ..clear()
            ..addAll(entries);
          _fileLoading = false;
          _fileError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _fileLoading = false;
          _fileError = '目录解析失败: $e';
        });
      }
    }
  }

  Future<void> _downloadEntry(Map<String, dynamic> entry) async {
    final name = entry['name']?.toString() ?? '';
    if (name.isEmpty) return;
    final dir = await widget.engine.defaultDownloadDir();
    if (!mounted) return;
    if (dir == null) {
      setState(() => _downloadStatus = '当前平台不支持保存下载文件');
      return;
    }
    final remotePath = _joinPath(_filePath, name);
    final localPath = _joinPath(dir, name);
    final size = entry['size'];
    try {
      final id = await widget.engine.downloadFile(remotePath, localPath);
      if (!mounted) return;
      setState(() {
        _transferIsUpload = false;
        _downloadJobId = id;
        _downloadName = name;
        _downloadTotal = size is num ? size.toInt() : 0;
        _downloadFinished = 0;
        _downloadStatus = '准备下载 $name…';
      });
    } catch (e) {
      if (mounted) setState(() => _downloadStatus = '下载失败：$e');
    }
  }

  Future<void> _addPortForward() async {
    final local = int.tryParse(_pfLocalController.text.trim());
    final host = _pfRemoteHostController.text.trim();
    final remote = int.tryParse(_pfRemotePortController.text.trim());
    if (local == null || local < 1 || local > 65535 || remote == null || remote < 1 || remote > 65535 || host.isEmpty) {
      setState(() => _pfError = '请输入有效的本机端口、远程主机和远程端口（1-65535）');
      return;
    }
    if (_portForwards.any((f) => f['local'] == local)) {
      setState(() => _pfError = '本机端口 $local 已存在转发规则');
      return;
    }
    try {
      await widget.engine.addPortForward(local, host, remote);
      if (!mounted) return;
      setState(() {
        _portForwards.add({'local': local, 'host': host, 'remote': remote});
        _pfError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _pfError = '添加转发失败：$e');
    }
  }

  Future<void> _removePortForward(int local) async {
    try {
      await widget.engine.removePortForward(local);
      if (!mounted) return;
      setState(() {
        _portForwards.removeWhere((f) => f['local'] == local);
        _pfError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _pfError = '移除转发失败：$e');
    }
  }

  static const MethodChannel _dropChannel = MethodChannel('whalelink/drop');

  Future<dynamic> _onDropCall(MethodCall call) async {
    if (call.method == 'filesDropped') {
      final args = call.arguments;
      final paths = <String>[];
      if (args is List) {
        for (final a in args) {
          final p = a.toString();
          if (p.isNotEmpty) paths.add(p);
        }
      }
      await _handleDroppedPaths(paths);
    }
    return null;
  }

  Future<void> _handleDroppedPaths(List<String> paths) async {
    if (!mounted || paths.isEmpty) return;
    final targetLabel = _filePath.isEmpty ? '远程桌面' : _filePath;
    setState(() {
      _transferIsUpload = true;
      _downloadStatus = '正在上传 ${paths.length} 个文件到 $targetLabel…';
      _downloadTotal = 0;
      _downloadFinished = 0;
    });
    var ok = 0;
    var fail = 0;
    for (final path in paths) {
      try {
        final name = path.split(RegExp(r'[\\/]')).where((x) => x.isNotEmpty).last;
        setState(() => _downloadStatus = '正在上传 $name → $targetLabel');
        await widget.engine.uploadFile(path, _filePath);
        ok++;
      } catch (_) {
        fail++;
      }
    }
    if (!mounted) return;
    setState(() {
      _downloadStatus = '拖入上传完成：成功 $ok 个${fail > 0 ? '，失败 $fail 个' : ''} → $targetLabel';
    });
    await _loadRemoteDir(_filePath);
  }

  Future<void> _showUploadDialog() async {
    final path = await showDialog<String>(
      context: context,
      builder: (_) => _UploadDialog(remoteDir: _filePath),
    );
    if (path == null || path.isEmpty || !mounted) return;
    try {
      final id = await widget.engine.uploadFile(path, _filePath);
      if (!mounted) return;
      final parts = path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
      final name = parts.isEmpty ? path : parts.last;
      setState(() {
        _transferIsUpload = true;
        _downloadJobId = id;
        _downloadName = name;
        _downloadTotal = 0;
        _downloadFinished = 0;
        _downloadStatus = '准备上传 $name…';
      });
    } catch (e) {
      if (mounted) setState(() => _downloadStatus = '上传失败：$e');
    }
  }

  Future<void> _showPrompt(EnginePrompt prompt) async {
    _dialogShowing = true;
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          prompt.type == '2fa' ? '两步验证' : '需要连接密码',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (prompt.text.isNotEmpty) ...[
              Text(prompt.text, style: const TextStyle(fontSize: 12.5, height: 1.45, color: WLColors.textSecondary)),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: controller,
              autofocus: true,
              obscureText: prompt.type != '2fa',
              textInputAction: TextInputAction.done,
              onSubmitted: (v) => Navigator.pop(ctx, v),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
              decoration: InputDecoration(
                hintText: prompt.type == '2fa' ? '验证码' : '连接密码',
                fillColor: WLColors.field,
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: WLColors.border)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: WLColors.blue, width: 1.4)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消', style: TextStyle(color: WLColors.textSecondary, fontWeight: FontWeight.w600)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            style: FilledButton.styleFrom(
              backgroundColor: WLColors.blue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: const Text('确定', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    _dialogShowing = false;
    if (value != null && value.isNotEmpty) {
      await widget.engine.submitPrompt(value, trustThisDevice: prompt.type == '2fa');
    }
  }

  Future<void> _disconnectAndPop() async {
    if (_disconnecting) return;
    if (!_isMobilePlatform && widget.engine.connected) {
      final store = createKeyValueStore();
      final saved = await store.read('whalelink.exitAction') ?? '';
      if (saved == 'minimize') {
        await WindowControl.minimize();
        return;
      }
      if (saved == 'disconnect') {
        await _forceDisconnectAndPop();
        return;
      }
      if (!mounted) return;
      var remember = false;
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('退出远程连接'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('确定要退出与【${widget.peerId}】的远程连接吗？\n也可以最小化窗口，让远控继续在后台运行。'),
                const SizedBox(height: 6),
                Row(
                  children: [
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: Checkbox(value: remember, onChanged: (v) => setDialogState(() => remember = v ?? false)),
                    ),
                    const SizedBox(width: 6),
                    const Text('下次默认选择', style: TextStyle(fontSize: 12.5)),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
              TextButton(onPressed: () => Navigator.pop(ctx, 'minimize'), child: const Text('最小化窗口')),
              FilledButton(onPressed: () => Navigator.pop(ctx, 'disconnect'), child: const Text('退出连接')),
            ],
          ),
        ),
      );
      if (action == null || !mounted) return;
      if (remember) await store.write('whalelink.exitAction', action);
      if (action == 'minimize') {
        await WindowControl.minimize();
        return;
      }
      await _forceDisconnectAndPop();
      return;
    }
    await _forceDisconnectAndPop();
  }

  Future<void> _forceDisconnectAndPop() async {
    if (_disconnecting) return;
    _disconnecting = true;
    // 先强制退出页面（PopScope 会拦截 maybePop），再异步断开连接。
    if (mounted) Navigator.of(context).pop();
    try {
      await widget.engine.disconnect().timeout(const Duration(seconds: 2));
    } catch (_) {}
    _disconnecting = false;
  }

  Future<void> _showTextInput() async {
    if (widget.watchOnly) return;
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('发送文本', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.send,
          onSubmitted: (v) => Navigator.pop(ctx, v),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
          decoration: InputDecoration(
            hintText: '输入要发送到远端的文本',
            fillColor: WLColors.field,
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: WLColors.border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: WLColors.blue, width: 1.4)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消', style: TextStyle(color: WLColors.textSecondary, fontWeight: FontWeight.w600)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            style: FilledButton.styleFrom(
              backgroundColor: WLColors.blue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: const Text('发送', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (text != null && text.isNotEmpty) {
      await widget.engine.sendText(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.engine;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _disconnectAndPop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0E1116),
        body: SafeArea(
          top: !(_fullscreen && widget.kind == LaunchKind.desktop),
          bottom: !(_fullscreen && widget.kind == LaunchKind.desktop),
          child: widget.kind == LaunchKind.desktop
              ? Stack(
                  children: [
                    Positioned.fill(child: _remoteView(e)),
                    if (!_fullscreen && _barsVisible) Positioned(top: 0, left: 0, right: 0, child: _topBar(e)),
                    if (!_fullscreen && _barsVisible && _isMobilePlatform) Positioned(left: 0, right: 0, bottom: 0, child: _mobileBottomBar(e)),
                    if (_fullscreen) Positioned(top: 8, right: 8, child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _floatingCircleButton(icon: Icons.link_off_rounded, tooltip: '退出连接', onTap: _disconnectAndPop),
                      const SizedBox(width: 8),
                      _floatingCircleButton(icon: Icons.fullscreen_exit_rounded, tooltip: '退出全屏', onTap: _toggleFullscreen),
                    ])),
                    if (!_fullscreen && !_barsVisible) Positioned(top: 8, right: 8, child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _floatingCircleButton(icon: Icons.link_off_rounded, tooltip: '退出连接', onTap: _disconnectAndPop),
                      const SizedBox(width: 8),
                      _floatingCircleButton(icon: Icons.tune_rounded, tooltip: '显示菜单', onTap: _toggleBars),
                    ])),
                  ],
                )
              : Column(
                  children: [
                    _topBar(e),
                    Expanded(child: _isTerminal ? _terminalView(e) : (_isFile ? _fileView(e) : _portForwardView(e))),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _terminalView(RustDeskEngineBase e) {
    final text = _terminalBuffer.toString();
    return Container(
      color: const Color(0xFF0B0E13),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _terminalScrollController,
              child: SizedBox(
                width: double.infinity,
                child: SelectableText(
                  text.isEmpty
                      ? (e.connected
                          ? (_terminalOpenRequested ? '正在打开终端…' : '等待终端会话…')
                          : (e.error ?? e.lastError ?? '正在连接 ${widget.peerId}…'))
                      : text,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    fontFamily: 'monospace',
                    color: Color(0xFFD7DEEA),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _terminalInputController,
                  enabled: !_terminalClosed,
                  autofocus: true,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendTerminalLine(),
                  style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace', color: Color(0xFFD7DEEA)),
                  decoration: InputDecoration(
                    hintText: _terminalClosed ? '终端已关闭' : '输入命令后回车发送',
                    hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF6B768A)),
                    fillColor: const Color(0xFF161A22),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFF2A3140)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: WLColors.blue, width: 1.2),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFF2A3140)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _terminalClosed ? null : _sendTerminalLine,
                tooltip: '发送',
                icon: const Icon(Icons.send_rounded, size: 18, color: WLColors.blueLight),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fileView(RustDeskEngineBase e) {
    final entries = _fileEntries;
    return Material(
      color: const Color(0xFFF8FAFD),
      child: Column(
        children: [
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: WLColors.border)),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: _filePath.isEmpty || _fileLoading ? null : () => _loadRemoteDir(''),
                  tooltip: '根目录',
                  icon: const Icon(Icons.home_outlined, size: 19, color: WLColors.textSecondary),
                ),
                IconButton(
                  onPressed: _fileLoading ? null : () => _loadRemoteDir(_filePath),
                  tooltip: '刷新',
                  icon: const Icon(Icons.refresh_rounded, size: 19, color: WLColors.textSecondary),
                ),
                IconButton(
                  onPressed: _fileLoading ? null : _showUploadDialog,
                  tooltip: '上传本机文件',
                  icon: const Icon(Icons.upload_file_rounded, size: 19, color: WLColors.textSecondary),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    _filePath.isEmpty ? '远程文件' : _filePath,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WLColors.textPrimary),
                  ),
                ),
                if (e.displays.isNotEmpty || e.connected)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      '${entries.length} 项',
                      style: const TextStyle(fontSize: 11, color: WLColors.textTertiary),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _fileLoading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2.4, color: WLColors.blue))
                : (_fileError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_fileError!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: WLColors.textSecondary)),
                        ),
                      )
                    : (entries.isEmpty
                        ? Center(
                            child: Text(
                              e.connected ? '目录为空' : (e.error ?? e.lastError ?? '正在连接 ${widget.peerId}…'),
                              style: const TextStyle(fontSize: 12.5, color: WLColors.textTertiary),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: entries.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: WLColors.border),
                            itemBuilder: (ctx, i) {
                              final entry = entries[i];
                              final name = entry['name']?.toString() ?? '';
                              final type = entry['entry_type'];
                              final isDir = type is int ? type < 3 : false;
                              final isDrive = type is int && type == 3;
                              final size = entry['size'];
                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                                leading: Icon(
                                  isDir || isDrive ? Icons.folder_rounded : Icons.insert_drive_file_outlined,
                                  size: 20,
                                  color: isDir || isDrive ? WLColors.blue : WLColors.textTertiary,
                                ),
                                title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WLColors.textPrimary)),
                                subtitle: isDir || isDrive
                                    ? null
                                    : Text(
                                        size is num ? _formatSize(size.toInt()) : '',
                                        style: const TextStyle(fontSize: 10.5, color: WLColors.textTertiary),
                                      ),
                                onTap: isDir
                                    ? () => _loadRemoteDir(_joinPath(_filePath, name))
                                    : null,
                                trailing: isDir || isDrive
                                    ? null
                                    : IconButton(
                                        onPressed: () => _downloadEntry(entry),
                                        tooltip: '下载到本机',
                                        icon: const Icon(Icons.download_rounded, size: 19, color: WLColors.blue),
                                      ),
                              );
                            },
                          ))),
          ),
          if (_downloadStatus != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: WLColors.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.download_rounded, size: 15, color: WLColors.blue),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _downloadStatus!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WLColors.textSecondary),
                        ),
                      ),
                      if (_downloadTotal > 0)
                        Text(
                          '${((_downloadFinished / _downloadTotal) * 100).clamp(0, 100).toStringAsFixed(0)}%',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WLColors.blue),
                        ),
                    ],
                  ),
                  if (_downloadTotal > 0) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (_downloadFinished / _downloadTotal).clamp(0.0, 1.0).toDouble(),
                        minHeight: 4,
                        backgroundColor: WLColors.fill,
                        valueColor: const AlwaysStoppedAnimation<Color>(WLColors.blue),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
  String _joinPath(String parent, String name) {
    if (parent.isEmpty) return name;
    final sep = parent.contains('\\') && !parent.contains('/') ? '\\' : '/';
    if (parent.endsWith('/') || parent.endsWith('\\')) return '$parent$name';
    return '$parent$sep$name';
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Widget _topBar(RustDeskEngineBase e) {
    final connected = e.connected;
    final statusColor = connected
        ? const Color(0xFF22C55E)
        : (e.error != null || e.lastError != null)
            ? const Color(0xFFF97066)
            : Colors.white70;
    final statusText = e.error ?? e.lastError ?? (e.sessionStatus.isNotEmpty ? e.sessionStatus : '正在连接…');
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        color: Color(0xFF161A22),
        border: Border(bottom: BorderSide(color: Color(0xFF242A36), width: 1)),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _disconnectAndPop,
            tooltip: '断开连接',
            icon: const Icon(Icons.arrow_back_rounded, size: 20, color: Colors.white),
          ),
          const SizedBox(width: 2),
          Text(
            widget.peerId,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white, fontFamily: 'monospace'),
          ),
          if (widget.watchOnly) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: WLColors.blue.withOpacity(0.25), borderRadius: BorderRadius.circular(10)),
              child: const Text('观看模式', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: WLColors.blueLight)),
            ),
          ],
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: statusColor),
            ),
          ),
          if (e.displays.length > 1)
            PopupMenuButton<int>(
              tooltip: '切换显示器',
              padding: EdgeInsets.zero,
              color: const Color(0xFF1B2029),
              surfaceTintColor: Colors.transparent,
              onSelected: (index) => e.switchDisplay(index),
              itemBuilder: (ctx) => [
                for (final d in e.displays)
                  PopupMenuItem<int>(
                    value: d.index,
                    height: 38,
                    child: Text(
                      d.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: d.index == e.activeDisplay ? FontWeight.w700 : FontWeight.w500,
                        color: d.index == e.activeDisplay ? WLColors.blueLight : Colors.white,
                      ),
                    ),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.monitor_rounded, size: 17, color: Colors.white70),
                    const SizedBox(width: 3),
                    Text(
                      '${e.activeDisplay + 1}/${e.displays.length}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          if (!widget.watchOnly && widget.kind == LaunchKind.desktop)
            IconButton(
              onPressed: _showTextInput,
              tooltip: '发送文本',
              icon: const Icon(Icons.keyboard_alt_outlined, size: 20, color: Colors.white70),
            ),
          if (!_isMobilePlatform && widget.kind == LaunchKind.desktop)
            IconButton(
              onPressed: () => _showControlPanel(e),
              tooltip: '控制',
              icon: const Icon(Icons.tune_rounded, size: 20, color: Colors.white70),
            ),
        ],
      ),
    );
  }

  void _sendSpecialKey(String name) {
    if (widget.watchOnly) return;
    final e = widget.engine;
    final alt = _stickyAlt;
    final ctrl = _stickyCtrl;
    final shift = _stickyShift;
    final cmd = _stickyCmd;
    e.sendKey(name, down: true, press: false, alt: alt, ctrl: ctrl, shift: shift, command: cmd);
    Future.delayed(const Duration(milliseconds: 45), () {
      e.sendKey(name, down: false, press: false, alt: alt, ctrl: ctrl, shift: shift, command: cmd);
    });
    setState(() {
      _stickyAlt = false;
      _stickyCtrl = false;
      _stickyShift = false;
      _stickyCmd = false;
    });
    if (!_isMobilePlatform) _focusNode.requestFocus();
  }

  Future<void> _toggleOrientation() async {
    setState(() => _landscape = !_landscape);
    if (!_isMobilePlatform) return;
    await SystemChrome.setPreferredOrientations(
      _landscape
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp],
    );
  }

  Future<void> _toggleFullscreen() async {
    setState(() {
      _fullscreen = !_fullscreen;
      _barsVisible = !_fullscreen;
    });
    if (_fullscreen) {
      _barsHideTimer?.cancel();
    } else {
      _scheduleBarsHide();
    }
    if (_isMobilePlatform) {
      await SystemChrome.setEnabledSystemUIMode(_fullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    } else if (!_fullscreen) {
      // 桌面端退出全屏时恢复普通窗口大小/退出原生全屏。
      await WindowControl.restoreWindowed();
    }
  }

  void _scheduleBarsHide() {
    _barsHideTimer?.cancel();
    if (_fullscreen) return;
    _barsHideTimer = Timer(const Duration(seconds: 4), () {
      _barsHideTimer = null;
      if (mounted && !_fullscreen) setState(() => _barsVisible = false);
    });
  }

  void _toggleBars() {
    setState(() => _barsVisible = !_barsVisible);
    if (_barsVisible) _scheduleBarsHide();
  }

  void _zoomBy(double factor) {
    setState(() {
      _zoom = (_zoom * factor).clamp(1.0, 5.0);
      if (_zoom <= 1.01) {
        _zoom = 1.0;
        _pan = Offset.zero;
      }
    });
  }

  void _resetZoom() {
    setState(() {
      _zoom = 1.0;
      _pan = Offset.zero;
    });
  }

  Widget _mobileBottomBar(RustDeskEngineBase e) {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xE6161A22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x332A3140)),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 4))],
      ),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            _bottomAction(Icons.desktop_windows_rounded, '显示桌面', _showDesktop),
            _bottomAction(Icons.keyboard_rounded, '键盘', _showTextInput),
            _bottomAction(
              _trackpadMode ? Icons.mouse_rounded : Icons.touch_app_rounded,
              _trackpadMode ? '虚拟鼠标' : '触控',
              _toggleMouseMode,
              active: _trackpadMode,
            ),
            _bottomAction(Icons.grid_view_rounded, '更多', () => _showControlPanel(e)),
          ],
        ),
      ),
    );
  }

  Widget _floatingCircleButton({required IconData icon, required String tooltip, required VoidCallback onTap}) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0x66161A22),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0x88FFFFFF)),
          ),
          child: Icon(icon, size: 19, color: Colors.white),
        ),
      ),
    );
  }

  Widget _bottomAction(IconData icon, String label, VoidCallback onTap, {bool active = false}) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 21, color: active ? WLColors.blueLight : Colors.white70),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: active ? WLColors.blueLight : Colors.white60)),
          ],
        ),
      ),
    );
  }

  void _toggleMouseMode() {
    final size = MediaQuery.maybeOf(context)?.size ?? const Size(400, 800);
    setState(() {
      _trackpadMode = !_trackpadMode;
      if (_trackpadMode) {
        _virtualCursor ??= Offset(size.width / 2, size.height / 2);
      }
    });
    widget.engine.setTrackpadSpeed(10);
  }

  void _showDesktop() {
    if (widget.watchOnly) return;
    final e = widget.engine;
    e.sendKey('VK_D', down: true, press: false, command: true);
    Future.delayed(const Duration(milliseconds: 45), () {
      e.sendKey('VK_D', down: false, press: false, command: true);
    });
  }

  Future<void> _saveScreenshot(RustDeskEngineBase e) async {
    final image = e.frameImage;
    if (image == null) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('当前没有可保存的远端画面')));
      return;
    }
    if (_screenshotBusy) return;
    setState(() => _screenshotBusy = true);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('截图编码失败');
      final bytes = data.buffer.asUint8List();
      String? dirPath;
      try {
        dirPath = await e.defaultDownloadDir();
      } catch (_) {}
      dirPath ??= Directory.systemTemp.path;
      final dir = Directory(dirPath);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}whalelink_shot_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('截图已保存：${file.path}'), duration: const Duration(seconds: 2)),
        );
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('截图失败：$err')));
      }
    } finally {
      if (mounted) setState(() => _screenshotBusy = false);
    }
  }

  String _qualityLabel(String q) {
    switch (q) {
      case 'low':
        return '流畅';
      case 'best':
        return '高清';
      case 'custom':
        return '原画（最高码率）';
      default:
        return '均衡';
    }
  }

  String _fpsLabel(int fps) => fps == 0 ? '跟随被控端（自动）' : '$fps 帧';

  Future<void> _showControlPanel(RustDeskEngineBase e) async {
    if (!mounted) return;
    var page = 'main';
    var resolutionLabel = _selectedResolution == 'follow' ? '跟随被控端' : _selectedResolution;

    Widget buildPanel(BuildContext sheetCtx, StateSetter setSheetState) {
      void refresh() {
        if (mounted) setState(() {});
        setSheetState(() {});
      }

      Future<void> apply(Future<void> Function() action, {String? okText}) async {
        try {
          await action();
          if (okText != null && mounted) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(okText), duration: const Duration(milliseconds: 1100)));
          }
        } catch (err) {
          if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('操作失败：$err')));
        }
        refresh();
      }

      Future<void> applyQuality(String q, String label) async {
        await apply(() async {
          await e.setImageQuality(q);
          if (q == 'custom') await e.setCustomImageQuality(100);
          // 切换画质时 RustDesk 会把帧率重置为 30，这里恢复当前帧率设置。
          final target = _fps == 0 ? 60 : _fps;
          if (target > 30) await e.setCustomFps(target);
        }, okText: '画质已切换：$label');
      }

      Widget row({required IconData icon, required String title, String? subtitle, Widget? trailing, VoidCallback? onTap, Color? color}) {
        return ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          leading: Icon(icon, size: 20, color: color ?? Colors.white70),
          title: Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: color ?? Colors.white)),
          subtitle: subtitle == null ? null : Text(subtitle, style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
          trailing: trailing ?? (onTap != null ? const Icon(Icons.chevron_right_rounded, size: 19, color: Colors.white38) : null),
          onTap: onTap,
        );
      }

      Widget checkRow({required IconData icon, required String title, required bool selected, required VoidCallback onTap, String? subtitle}) {
        return row(
          icon: icon,
          title: title,
          subtitle: subtitle,
          onTap: onTap,
          trailing: selected ? const Icon(Icons.check_rounded, size: 19, color: WLColors.blueLight) : null,
        );
      }

      Widget subHeader(String title) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            children: [
              IconButton(onPressed: () => setSheetState(() => page = 'main'), icon: const Icon(Icons.arrow_back_rounded, size: 20, color: Colors.white70)),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white))),
              IconButton(onPressed: () => Navigator.pop(sheetCtx), icon: const Icon(Icons.close_rounded, color: Colors.white70)),
            ],
          ),
        );
      }

      List<Widget> rows;
      if (page == 'quality') {
        rows = [
          subHeader('画质'),
          checkRow(icon: Icons.auto_awesome_rounded, title: '自动 / 均衡（推荐）', subtitle: '由引擎自动平衡画质与流畅度（默认）', selected: _quality == 'balanced', onTap: () { _quality = 'balanced'; applyQuality('balanced', '均衡'); }),
          checkRow(icon: Icons.speed_rounded, title: '流畅（低画质）', subtitle: '降低画质，优先流畅度', selected: _quality == 'low', onTap: () { _quality = 'low'; applyQuality('low', '流畅'); }),
          checkRow(icon: Icons.hd_rounded, title: '高清（高画质）', subtitle: '画面更清晰，占用更高带宽与 CPU', selected: _quality == 'best', onTap: () { _quality = 'best'; applyQuality('best', '高清'); }),
          checkRow(icon: Icons.diamond_outlined, title: '原画（最高码率）', subtitle: '自定义最高画质/码率，适合高速网络', selected: _quality == 'custom', onTap: () { _quality = 'custom'; applyQuality('custom', '原画（最高码率）'); }),
        ];
      } else if (page == 'fps') {
        rows = [
          subHeader('帧率'),
          checkRow(icon: Icons.sync_rounded, title: '跟随被控端（自动）', subtitle: '按被控端与解码能力自动调节，最高 60 帧（推荐）', selected: _fps == 0, onTap: () { apply(() async { await e.setCustomFps(144); }, okText: '帧率：跟随被控端（自动）'); _fps = 0; refresh(); }),
          for (final fps in [30, 60, 90, 144])
            checkRow(icon: Icons.slow_motion_video_rounded, title: '$fps 帧', selected: _fps == fps, onTap: () { apply(() => e.setCustomFps(fps), okText: '帧率已切换：$fps'); _fps = fps; refresh(); }),
        ];
      } else if (page == 'resolution') {
        rows = [
          subHeader('分辨率'),
          checkRow(icon: Icons.aspect_ratio_rounded, title: '跟随被控端（默认）', subtitle: '不主动改变被控端分辨率', selected: resolutionLabel == '跟随被控端', onTap: () { resolutionLabel = '跟随被控端'; _selectedResolution = 'follow'; refresh(); }),
          for (final size in ['1280x720', '1600x900', '1920x1080', '2560x1440', '3840x2160'])
            checkRow(icon: Icons.aspect_ratio_rounded, title: size.replaceAll('x', ' × '), selected: resolutionLabel == size, onTap: () {
              final parts = size.split('x');
              resolutionLabel = size;
              _selectedResolution = size;
              apply(() => e.changeResolution(int.parse(parts[0]), int.parse(parts[1])), okText: '已请求分辨率 ${size.replaceAll('x', '×')}');
            }),
        ];
      } else if (page == 'window') {
        rows = [
          subHeader('窗口'),
          checkRow(icon: Icons.fit_screen_rounded, title: '自适应（适应窗口）', selected: _zoom <= 1.01, onTap: () { _resetZoom(); refresh(); }),
          checkRow(icon: Icons.crop_free_rounded, title: '实际大小 1:1', subtitle: '重置为适应画面', selected: false, onTap: () { _resetZoom(); refresh(); }),
          if (_isMobilePlatform) row(icon: Icons.screen_rotation_rounded, title: _landscape ? '切换竖屏' : '切换横屏', onTap: () async { await _toggleOrientation(); refresh(); }),
          row(icon: Icons.fullscreen_rounded, title: _fullscreen ? '退出全屏' : '进入全屏（隐藏菜单）', onTap: () { Navigator.pop(sheetCtx); _toggleFullscreen(); }),
          row(icon: Icons.zoom_in_rounded, title: '放大', onTap: () { _zoomBy(1.25); refresh(); }),
          row(icon: Icons.zoom_out_rounded, title: '缩小', onTap: () { _zoomBy(0.8); refresh(); }),
        ];
      } else if (page == 'mouse') {
        rows = [
          subHeader('外设 · 鼠标模式'),
          checkRow(icon: Icons.touch_app_rounded, title: '触控（绝对坐标）', subtitle: '直接点击远端位置', selected: !_trackpadMode, onTap: () { setState(() { _trackpadMode = false; }); refresh(); }),
          checkRow(icon: Icons.mouse_rounded, title: '虚拟鼠标（触控板）', subtitle: '显示可见光标，相对移动', selected: _trackpadMode, onTap: () { final sz = MediaQuery.maybeOf(context)?.size ?? const Size(400, 800); setState(() { _trackpadMode = true; _virtualCursor ??= Offset(sz.width / 2, sz.height / 2); }); e.setTrackpadSpeed(10); refresh(); }),
        ];
      } else if (page == 'security') {
        rows = [
          subHeader('安全'),
          row(icon: Icons.content_paste_rounded, title: '共享剪贴板', subtitle: '默认开启；同步本机与远端文本剪贴板', trailing: Switch(value: _clipboardEnabled, onChanged: (v) async { setState(() => _clipboardEnabled = v); await e.toggleSessionOption('disable-clipboard'); refresh(); })),
          row(icon: Icons.push_pin_outlined, title: '常驻显示连接状态', subtitle: '开启后顶部状态信息一直显示，不随菜单隐藏（默认关闭）', trailing: Switch(value: _pinStatusInfo, onChanged: (v) { setState(() => _pinStatusInfo = v); refresh(); })),
          row(icon: Icons.visibility_outlined, title: widget.watchOnly ? '观看模式：只看不操作' : '当前为可操作模式'),
        ];
      } else if (page == 'tools') {
        rows = [
          subHeader('工具'),
          row(icon: Icons.photo_camera_outlined, title: '截图', subtitle: '保存当前远端画面为 PNG', onTap: () { Navigator.pop(sheetCtx); _saveScreenshot(e); }),
          row(icon: Icons.keyboard_alt_outlined, title: '发送文本', onTap: () { Navigator.pop(sheetCtx); _showTextInput(); }),
          row(icon: Icons.desktop_windows_rounded, title: '显示桌面', onTap: () { Navigator.pop(sheetCtx); _showDesktop(); }),
          row(icon: Icons.link_off_rounded, title: '退出远控', color: const Color(0xFFF97066), onTap: () { Navigator.pop(sheetCtx); _disconnectAndPop(); }),
        ];
      } else if (page == 'keys') {
        rows = [
          subHeader('快捷键'),
          row(icon: Icons.keyboard_return_rounded, title: 'Esc', onTap: () { _sendSpecialKey('VK_ESCAPE'); refresh(); }),
          row(icon: Icons.keyboard_tab_rounded, title: 'Tab', onTap: () { _sendSpecialKey('VK_TAB'); refresh(); }),
          row(icon: Icons.subdirectory_arrow_left_rounded, title: '回车', onTap: () { _sendSpecialKey('VK_RETURN'); refresh(); }),
          row(icon: Icons.backspace_outlined, title: '退格', onTap: () { _sendSpecialKey('VK_BACK'); refresh(); }),
          row(icon: Icons.keyboard_command_key_rounded, title: 'Ctrl', trailing: Icon(_stickyCtrl ? Icons.check_circle_rounded : Icons.circle_outlined, size: 18, color: _stickyCtrl ? WLColors.blueLight : Colors.white38), onTap: () { setState(() => _stickyCtrl = !_stickyCtrl); refresh(); }),
          row(icon: Icons.alt_route_rounded, title: 'Alt', trailing: Icon(_stickyAlt ? Icons.check_circle_rounded : Icons.circle_outlined, size: 18, color: _stickyAlt ? WLColors.blueLight : Colors.white38), onTap: () { setState(() => _stickyAlt = !_stickyAlt); refresh(); }),
          row(icon: Icons.keyboard_arrow_up_rounded, title: 'Shift', trailing: Icon(_stickyShift ? Icons.check_circle_rounded : Icons.circle_outlined, size: 18, color: _stickyShift ? WLColors.blueLight : Colors.white38), onTap: () { setState(() => _stickyShift = !_stickyShift); refresh(); }),
          row(icon: Icons.window_rounded, title: 'Win / Cmd', trailing: Icon(_stickyCmd ? Icons.check_circle_rounded : Icons.circle_outlined, size: 18, color: _stickyCmd ? WLColors.blueLight : Colors.white38), onTap: () { setState(() => _stickyCmd = !_stickyCmd); refresh(); }),
        ];
      } else if (page == 'display') {
        rows = [
          subHeader('显示屏'),
          for (final d in e.displays)
            checkRow(icon: Icons.monitor_rounded, title: d.label, selected: d.index == e.activeDisplay, onTap: () { apply(() => e.switchDisplay(d.index)); }),
        ];
      } else {
        rows = [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 4),
            child: Row(children: [
              const Text('控制中心', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
              const Spacer(),
              IconButton(onPressed: () => Navigator.pop(sheetCtx), icon: const Icon(Icons.close_rounded, color: Colors.white70)),
            ]),
          ),
          row(icon: Icons.monitor_rounded, title: e.displays.isNotEmpty ? e.displays[e.activeDisplay.clamp(0, e.displays.length - 1)].label : '显示屏', subtitle: '切换显示屏', onTap: () => setSheetState(() => page = 'display')),
          row(icon: Icons.hd_outlined, title: '画质', subtitle: _qualityLabel(_quality), onTap: () => setSheetState(() => page = 'quality')),
          row(icon: Icons.speed_rounded, title: '帧率', subtitle: _fpsLabel(_fps), onTap: () => setSheetState(() => page = 'fps')),
          row(icon: Icons.aspect_ratio_rounded, title: '分辨率', subtitle: resolutionLabel, onTap: () => setSheetState(() => page = 'resolution')),
          row(icon: Icons.crop_free_rounded, title: '窗口', onTap: () => setSheetState(() => page = 'window')),
          row(icon: Icons.mouse_rounded, title: '外设 / 鼠标', subtitle: _trackpadMode ? '虚拟鼠标' : '触控', onTap: () => setSheetState(() => page = 'mouse')),
          row(icon: Icons.shield_outlined, title: '安全', subtitle: '共享剪贴板：${_clipboardEnabled ? '已开启' : '已关闭'}', onTap: () => setSheetState(() => page = 'security')),
          row(icon: Icons.build_outlined, title: '工具', subtitle: '截图 / 发送文本 / 显示桌面', onTap: () => setSheetState(() => page = 'tools')),
          row(icon: Icons.keyboard_outlined, title: '快捷键', onTap: () => setSheetState(() => page = 'keys')),
          row(icon: Icons.link_off_rounded, title: '退出远控', color: const Color(0xFFF97066), onTap: () { Navigator.pop(sheetCtx); _disconnectAndPop(); }),
        ];
      }

      return Material(
        color: const Color(0xFF1B2029),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: _isMobilePlatform ? MediaQuery.of(context).size.height * 0.78 : 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: SingleChildScrollView(padding: const EdgeInsets.only(bottom: 10), child: Column(mainAxisSize: MainAxisSize.min, children: rows))),
            ],
          ),
        ),
      );
    }

    if (_isMobilePlatform) {
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
        builder: (sheetCtx) => StatefulBuilder(builder: (ctx, setSheetState) => SafeArea(top: false, child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(18)), child: buildPanel(sheetCtx, setSheetState)))),
      );
    } else {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: '关闭控制中心',
        barrierColor: Colors.black38,
        transitionDuration: const Duration(milliseconds: 120),
        pageBuilder: (ctx, _, __) => SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 54, right: 12),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: 310,
                  child: StatefulBuilder(builder: (c, setSheetState) => buildPanel(c, setSheetState)),
                ),
              ),
            ),
          ),
        ),
      );
    }
  }

  Future<void> _measureLatency() async {
    if (_measuringLatency) return;
    _measuringLatency = true;
    try {
      final ms = await widget.engine.measureLatency();
      if (mounted) setState(() => _latencyMs = ms);
    } catch (_) {
      if (mounted) setState(() => _latencyMs = -1);
    } finally {
      _measuringLatency = false;
    }
  }

  String _fmtDuration(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '${two(h)}:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  Widget _sessionInfoPill({required IconData icon, required String text, Color? iconColor}) {
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0x1F161A22),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: icon == Icons.circle ? 7 : 12, color: iconColor ?? Colors.white70),
            const SizedBox(width: 4),
            Text(text, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: Color(0x99FFFFFF))),
          ],
        ),
      ),
    );
  }

  Widget _floatingMouseBall(RustDeskEngineBase e) {
    return GestureDetector(
      onTap: _toggleMouseMode,
      onPanUpdate: (details) {
        if (!_trackpadMode || widget.watchOnly) return;
        final dx = (details.delta.dx * 1.6).round();
        final dy = (details.delta.dy * 1.6).round();
        if (dx != 0 || dy != 0) e.sendMouseRelative(dx, dy);
        final size = MediaQuery.maybeOf(context)?.size ?? const Size(400, 800);
        final cur = _virtualCursor ?? Offset(size.width / 2, size.height / 2);
        setState(() {
          _virtualCursor = Offset(
            (cur.dx + details.delta.dx).clamp(0.0, size.width),
            (cur.dy + details.delta.dy).clamp(0.0, size.height),
          );
        });
      },
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: const Color(0xCC161A22),
          shape: BoxShape.circle,
          border: Border.all(color: _trackpadMode ? WLColors.blueLight : const Color(0xFF3A4252), width: 1.4),
        ),
        child: _trackpadMode
            ? const Center(child: VirtualMouseCursor(size: 30))
            : const Icon(Icons.touch_app_rounded, size: 22, color: Colors.white),
      ),
    );
  }

  Widget _portForwardView(RustDeskEngineBase e) {
    final connected = e.connected;
    return Material(
      color: const Color(0xFFF8FAFD),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: WLColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.alt_route_rounded, size: 20, color: WLColors.blue),
                    const SizedBox(width: 8),
                    const Text('端口转发', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
                    const Spacer(),
                    Text(
                      connected ? '已连接' : '连接中…',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: connected ? WLColors.green : WLColors.textTertiary),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '将本机端口通过远程设备转发到目标主机，例如 8080 → 127.0.0.1:80',
                  style: TextStyle(fontSize: 12, height: 1.45, color: WLColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _pfLocalController,
                        enabled: connected,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WLColors.textPrimary),
                        decoration: InputDecoration(
                          labelText: '本机端口',
                          isDense: true,
                          fillColor: WLColors.field,
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: WLColors.border)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: WLColors.blue, width: 1.3)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: TextField(
                        controller: _pfRemoteHostController,
                        enabled: connected,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WLColors.textPrimary),
                        decoration: InputDecoration(
                          labelText: '远程主机',
                          isDense: true,
                          fillColor: WLColors.field,
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: WLColors.border)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: WLColors.blue, width: 1.3)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _pfRemotePortController,
                        enabled: connected,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WLColors.textPrimary),
                        decoration: InputDecoration(
                          labelText: '远程端口',
                          isDense: true,
                          fillColor: WLColors.field,
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: WLColors.border)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: WLColors.blue, width: 1.3)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: connected ? _addPortForward : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: WLColors.blue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('添加转发', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                if (_pfError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_pfError!, style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
                  ),
              ],
            ),
          ),
          if (_portForwards.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: WLColors.border),
              ),
              child: Column(
                children: _portForwards
                    .map((f) => ListTile(
                          dense: true,
                          leading: const Icon(Icons.alt_route_rounded, size: 19, color: WLColors.blue),
                          title: Text(
                            '本机 ${f['local']} → ${f['host']}:${f['remote']}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WLColors.textPrimary),
                          ),
                          trailing: IconButton(
                            tooltip: '移除转发',
                            onPressed: () => _removePortForward(f['local'] as int),
                            icon: const Icon(Icons.delete_outline_rounded, size: 19, color: WLColors.textTertiary),
                          ),
                        ))
                    .toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _remoteView(RustDeskEngineBase e) {
    final image = e.frameImage;
    if (image == null) {
      final statusText = e.error ?? e.lastError ?? (e.sessionStatus.isNotEmpty ? e.sessionStatus : '正在连接 ${widget.peerId}…');
      final failed = e.error != null || e.lastError != null;
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!failed)
                const SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 2.5, color: WLColors.blue))
              else
                const Icon(Icons.error_outline_rounded, size: 36, color: Color(0xFFF97066)),
              const SizedBox(height: 14),
              Text(
                statusText,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, height: 1.5, fontWeight: FontWeight.w500, color: Colors.white70),
              ),
              if (failed) ...[
                const SizedBox(height: 14),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => e.reconnect(),
                      child: const Text('重连', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: _disconnectAndPop,
                      child: const Text('返回', style: TextStyle(color: WLColors.blueLight, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                if (MacPermissions.supported) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Mac 被控端连不上？请检查「屏幕录制」和「辅助功能」权限',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: Colors.white60, height: 1.4),
                  ),
                  TextButton(
                    onPressed: () => MacPermissions.openScreenRecordingSettings(),
                    child: const Text('打开 Mac 权限设置', style: TextStyle(color: WLColors.blueLight, fontWeight: FontWeight.w700)),
                  ),
                ],
              ],
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final iw = (e.frameWidth > 0 ? e.frameWidth : image.width).toDouble();
        final ih = (e.frameHeight > 0 ? e.frameHeight : image.height).toDouble();
        final baseScale = math.min(constraints.maxWidth / iw, constraints.maxHeight / ih);
        final scale = baseScale * _zoom;
        final dw = iw * scale;
        final dh = ih * scale;
        var left = (constraints.maxWidth - dw) / 2 + _pan.dx;
        var top = (constraints.maxHeight - dh) / 2 + _pan.dy;
        if (dw > constraints.maxWidth) {
          left = left.clamp(constraints.maxWidth - dw, 0.0);
        } else {
          left = (constraints.maxWidth - dw) / 2;
        }
        if (dh > constraints.maxHeight) {
          top = top.clamp(constraints.maxHeight - dh, 0.0);
        } else {
          top = (constraints.maxHeight - dh) / 2;
        }
        final rect = Rect.fromLTWH(left, top, dw, dh);

        final content = Focus(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: (node, event) => _handleKeyEvent(event),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerHover: (ev) => _sendMove(ev.localPosition, rect, scale, e),
            onPointerMove: (ev) {
              if (ev.kind == PointerDeviceKind.touch || ev.kind == PointerDeviceKind.stylus) {
                _handleTouchMove(ev, rect, scale, e);
              } else {
                _sendMove(ev.localPosition, rect, scale, e, buttons: _pressedButton);
              }
            },
            onPointerDown: (ev) {
              if (ev.kind == PointerDeviceKind.touch || ev.kind == PointerDeviceKind.stylus) {
                _handleTouchDown(ev, rect, scale, e);
              } else {
                _handlePointerDown(ev, rect, scale, e);
              }
            },
            onPointerUp: (ev) {
              if (ev.kind == PointerDeviceKind.touch || ev.kind == PointerDeviceKind.stylus) {
                _handleTouchUp(ev, rect, scale, e);
              } else {
                _handlePointerUp(ev, rect, scale, e);
              }
            },
            onPointerCancel: (ev) {
              if (ev.kind == PointerDeviceKind.touch || ev.kind == PointerDeviceKind.stylus) {
                _handleTouchCancel(e);
              } else {
                _handlePointerCancel(e);
              }
            },
            onPointerSignal: (ev) => _handlePointerSignal(ev, e),
            child: Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  width: dw,
                  height: dh,
                  child: RawImage(
                    image: image,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.low,
                  ),
                ),
              ],
            ),
          ),
        );
        Widget base = content;
        if (!e.connected) {
          base = Stack(
            children: [
              Positioned.fill(child: content),
              Positioned(
                left: 0,
                right: 0,
                bottom: 24,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xDD161A22),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF2A3140)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('连接已断开', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _disconnectAndPop,
                          child: const Text('返回首页', style: TextStyle(fontWeight: FontWeight.w800, color: WLColors.blueLight)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        if (e.connected) {
          final cur = _virtualCursor ?? Offset(constraints.maxWidth / 2, constraints.maxHeight / 2);
                  final direct = widget.engine.connectionDirect;
          final isIp = RegExp(r'^\d{1,3}(\.\d{1,3}){3}').hasMatch(widget.peerId) || widget.peerId.contains(':21118');
          final connLabel = direct ? (isIp ? '局域网直连' : '直连（P2P）') : '服务器中继';
          return Stack(
            children: [
              Positioned.fill(child: base),
              if (_isMobilePlatform && _trackpadMode)
                Positioned(
                  left: cur.dx - 4,
                  top: cur.dy - 3,
                  child: const VirtualMouseCursor(size: 36),
                ),
              if (_pinStatusInfo || (_barsVisible && !_fullscreen))
                Positioned(
                  top: 54,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _sessionInfoPill(
                      icon: Icons.circle,
                      iconColor: const Color(0xCC22C55E),
                      text: '已连接 ${_fmtDuration(_sessionSeconds)} · $_currentFps FPS · 延迟 ${_latencyMs > 0 ? '${_latencyMs}ms' : (_latencyMs < 0 ? '>2s' : '--')} · $connLabel',
                    ),
                  ),
                ),
              if (_isMobilePlatform) Positioned(right: 12, bottom: 16, child: _floatingMouseBall(e)),
            ],
          );
        }
        return base;
      },
    );
  }

  Offset _mapPoint(Offset local, Rect rect, double scale, RustDeskEngineBase e) {
    final iw = rect.width / scale;
    final ih = rect.height / scale;
    // RustDesk 服务端（尤其 macOS Retina）会把物理像素坐标按 display.scale 折算为逻辑坐标，
    // 因此客户端必须发送画面物理像素坐标，不能预先除以 displayScale。
    final rx = ((local.dx - rect.left) / scale + e.displayOffsetX).clamp(0.0, math.max(0.0, iw - 1.0)).toDouble();
    final ry = ((local.dy - rect.top) / scale + e.displayOffsetY).clamp(0.0, math.max(0.0, ih - 1.0)).toDouble();
    return Offset(rx, ry);
  }

  void _sendMove(Offset local, Rect rect, double scale, RustDeskEngineBase e, {String? buttons}) {
    if (widget.watchOnly) return;
    final p = _mapPoint(local, rect, scale, e);
    if (_lastRemotePoint != null && (_lastRemotePoint!.dx - p.dx).abs() < 0.5 && (_lastRemotePoint!.dy - p.dy).abs() < 0.5 && buttons == null) {
      return;
    }
    _lastRemotePoint = p;
    e.sendMouseMove(p.dx.round(), p.dy.round(), buttons: buttons);
  }

  String? _buttonName(int buttons) {
    if (buttons & kPrimaryButton != 0) return 'left';
    if (buttons & kSecondaryButton != 0) return 'right';
    if (buttons & kMiddleMouseButton != 0) return 'wheel';
    if (buttons & kBackMouseButton != 0) return 'back';
    if (buttons & kForwardMouseButton != 0) return 'forward';
    return null;
  }

  double _twoFingerDistance() {
    final pts = _touchPoints.values.take(2).toList();
    if (pts.length < 2) return 0;
    return (pts[0] - pts[1]).distance;
  }

  Offset _touchCenter() {
    if (_touchPoints.isEmpty) return Offset.zero;
    var sum = Offset.zero;
    for (final p in _touchPoints.values) {
      sum += p;
    }
    return sum / _touchPoints.length.toDouble();
  }

  Future<void> _clickAt(Offset local, Rect rect, double scale, RustDeskEngineBase e, {String button = 'left'}) async {
    if (widget.watchOnly) return;
    final p = _mapPoint(local, rect, scale, e);
    final x = p.dx.round();
    final y = p.dy.round();
    await e.sendMouseButton('down', button, x: x, y: y);
    await Future.delayed(const Duration(milliseconds: 55));
    await e.sendMouseButton('up', button, x: x, y: y);
  }

  Future<void> _doubleClickAt(Offset local, Rect rect, double scale, RustDeskEngineBase e) async {
    await _clickAt(local, rect, scale, e);
    await Future.delayed(const Duration(milliseconds: 110));
    await _clickAt(local, rect, scale, e);
  }

  void _handleTouchDown(PointerDownEvent ev, Rect rect, double scale, RustDeskEngineBase e) {
    if (widget.watchOnly) return;
    _touchPoints[ev.pointer] = ev.localPosition;
    if (_touchPoints.length == 1) {
      _singleTouchId = ev.pointer;
      _singleTouchStart = ev.localPosition;
      _singleTouchLast = ev.localPosition;
      _singleTouchMoved = false;
      _singleTouchLongPress = false;
      _singleTouchDragging = false;
      _twoFingerGesture = false;
      _twoFingerMode = 'none';
      _threeFingerHandled = false;
      _threeFingerStartCenter = null;
      _longPressTimer?.cancel();
      _longPressTimer = Timer(const Duration(milliseconds: 550), () {
        if (!mounted || widget.watchOnly) return;
        if (_touchPoints.length == 1 && !_singleTouchMoved && _singleTouchStart != null) {
          _singleTouchLongPress = true;
          if (_trackpadMode) {
            unawaited(_rawClick('right', e));
          } else {
            unawaited(_clickAt(_singleTouchStart!, rect, scale, e, button: 'right'));
          }
        }
      });
      if (!_trackpadMode) _sendMove(ev.localPosition, rect, scale, e);
    } else if (_touchPoints.length == 2) {
      _longPressTimer?.cancel();
      _releaseTouchDrag(rect, scale, e);
      _twoFingerGesture = true;
      _twoFingerMode = 'undecided';
      _twoFingerMoved = 0;
      _twoFingerScrollAccum = Offset.zero;
      _twoFingerCenter = _touchCenter();
      _pinchStartDist = _twoFingerDistance();
      _pinchStartZoom = _zoom;
      _pinchStartPan = _pan;
      _pinchStartCenter = _twoFingerCenter;
      _threeFingerHandled = false;
      _threeFingerStartCenter = null;
    } else if (_touchPoints.length == 3) {
      _longPressTimer?.cancel();
      _releaseTouchDrag(rect, scale, e);
      _twoFingerGesture = true;
      _twoFingerMode = 'three';
      _twoFingerMoved = 999;
      _threeFingerHandled = false;
      _threeFingerStartCenter = _touchCenter();
    }
  }

  void _releaseTouchDrag(Rect rect, double scale, RustDeskEngineBase e) {
    if (!_singleTouchDragging) return;
    _singleTouchDragging = false;
    final p = _mapPoint(_singleTouchLast ?? _singleTouchStart ?? rect.center, rect, scale, e);
    unawaited(e.sendMouseButton('up', 'left', x: p.dx.round(), y: p.dy.round()));
  }

  void _handleTouchMove(PointerMoveEvent ev, Rect rect, double scale, RustDeskEngineBase e) {
    if (widget.watchOnly) return;
    if (!_touchPoints.containsKey(ev.pointer)) return;
    _touchPoints[ev.pointer] = ev.localPosition;

    if (_touchPoints.length >= 3) {
      if (_twoFingerMode != 'three' || _threeFingerHandled) return;
      final center = _touchCenter();
      final start = _threeFingerStartCenter ?? center;
      final delta = center - start;
      if (delta.distance > 46) {
        _threeFingerHandled = true;
        _handleThreeFingerSwipe(delta, e);
      }
      return;
    }

    if (_touchPoints.length == 2) {
      final center = _touchCenter();
      final delta = center - _twoFingerCenter;
      _twoFingerCenter = center;
      _twoFingerMoved += delta.distance;
      final dist = _twoFingerDistance();
      final ratio = _pinchStartDist > 0 ? dist / _pinchStartDist : 1.0;

      if (_twoFingerMode == 'undecided') {
        if (_zoom > 1.01) {
          _twoFingerMode = 'pan';
        } else if ((ratio - 1.0).abs() > 0.16) {
          // 只有明显张合才进入捏合缩放，避免双指上下滑动时轻微距离变化误触发缩放。
          _twoFingerMode = 'pinch';
        } else if ((center - _pinchStartCenter).distance > 8) {
          // 双指平行滑动 → 远端滚轮（Mac 触控板 / Windows 滚轮）。
          _twoFingerMode = 'scroll';
        }
      }

      if (_twoFingerMode == 'pinch') {
        final newZoom = (_pinchStartZoom * ratio).clamp(1.0, 5.0).toDouble();
        setState(() {
          _zoom = newZoom;
          _pan = newZoom > 1.01 ? _pinchStartPan + (center - _pinchStartCenter) : Offset.zero;
        });
        return;
      }
      if (_twoFingerMode == 'pan') {
        setState(() {
          _pan = _pinchStartPan + (center - _pinchStartCenter);
        });
        return;
      }
      if (_twoFingerMode == 'scroll') {
        _twoFingerScrollAccum += delta;
        const threshold = 12.0;
        final stepsX = (_twoFingerScrollAccum.dx / threshold).truncate();
        final stepsY = (_twoFingerScrollAccum.dy / threshold).truncate();
        if (stepsX != 0 || stepsY != 0) {
          _twoFingerScrollAccum = Offset(_twoFingerScrollAccum.dx - stepsX * threshold, _twoFingerScrollAccum.dy - stepsY * threshold);
          // 自然触屏方向：手指上滑 = 内容向上滚（滚轮向下为正）。
          e.sendMouseWheel(-stepsX, -stepsY);
        }
      }
    } else if (_touchPoints.length == 1 && _singleTouchId == ev.pointer) {
      final start = _singleTouchStart ?? ev.localPosition;
      if (!_singleTouchMoved && (ev.localPosition - start).distance > 10) {
        _singleTouchMoved = true;
        _longPressTimer?.cancel();
      }
      if (_singleTouchMoved) {
        final last = _singleTouchLast ?? ev.localPosition;
        final delta = ev.localPosition - last;
        if (_zoom > 1.01) {
          // 放大后单指拖动平移画面（左右/上下都可以）。
          setState(() => _pan += delta);
        } else if (_trackpadMode) {
          if (!_singleTouchLongPress) {
            final dx = (delta.dx * 1.8).round();
            final dy = (delta.dy * 1.8).round();
            if (dx != 0 || dy != 0) e.sendMouseRelative(dx, dy);
            final cur = _virtualCursor ?? Offset(rect.center.dx, rect.center.dy);
            setState(() {
              _virtualCursor = Offset(
                (cur.dx + delta.dx).clamp(rect.left, rect.right),
                (cur.dy + delta.dy).clamp(rect.top, rect.bottom),
              );
            });
          }
        } else if (!_singleTouchLongPress) {
          // 触屏模式下单指拖动 = 按住左键拖拽（选择文本/拖窗口/拖滚动条）。
          if (!_singleTouchDragging) {
            _singleTouchDragging = true;
            final p0 = _mapPoint(start, rect, scale, e);
            _lastRemotePoint = p0;
            unawaited(e.sendMouseButton('down', 'left', x: p0.dx.round(), y: p0.dy.round()));
          }
          _sendMove(ev.localPosition, rect, scale, e, buttons: 'left');
        }
      }
      _singleTouchLast = ev.localPosition;
    }
  }

  void _handleTouchUp(PointerUpEvent ev, Rect rect, double scale, RustDeskEngineBase e) {
    if (widget.watchOnly) return;
    final had = _touchPoints.remove(ev.pointer);
    if (had == null) return;
    if (_touchPoints.isNotEmpty) {
      if (_touchPoints.length == 1) {
        _twoFingerGesture = false;
        _twoFingerMode = 'none';
        if (_singleTouchDragging) {
          _releaseTouchDrag(rect, scale, e);
        }
        _singleTouchId = _touchPoints.keys.first;
        _singleTouchStart = _touchPoints[_singleTouchId];
        _singleTouchLast = _singleTouchStart;
        _singleTouchMoved = true;
        _longPressTimer?.cancel();
      }
      return;
    }
    _longPressTimer?.cancel();
    if (_singleTouchDragging) {
      _releaseTouchDrag(rect, scale, e);
      _singleTouchId = null;
      _singleTouchMoved = false;
      _singleTouchLongPress = false;
      _singleTouchStart = null;
      _singleTouchLast = null;
      _twoFingerGesture = false;
      _twoFingerMode = 'none';
      return;
    }
    if (_twoFingerGesture) {
      if (_twoFingerMode != 'three') {
        final center = _twoFingerCenter;
        if (_twoFingerMoved < 18) {
          if (_trackpadMode) {
            unawaited(_rawClick('right', e));
          } else {
            unawaited(_clickAt(center, rect, scale, e, button: 'right'));
          }
        }
      }
      _twoFingerGesture = false;
      _twoFingerMode = 'none';
      _twoFingerScrollAccum = Offset.zero;
      _threeFingerHandled = false;
      _threeFingerStartCenter = null;
      _singleTouchId = null;
      return;
    }
    if (_singleTouchId == ev.pointer) {
      final point = _singleTouchLast ?? ev.localPosition;
      if (!_singleTouchMoved && !_singleTouchLongPress) {
        final now = DateTime.now();
        final lastTime = _lastTapTime;
        final lastPos = _lastTapLocal;
        if (lastTime != null &&
            lastPos != null &&
            now.difference(lastTime) < const Duration(milliseconds: 350) &&
            (point - lastPos).distance < 24) {
          _lastTapTime = null;
          _lastTapLocal = null;
          if (_trackpadMode) {
            unawaited(_rawDoubleClick(e));
          } else {
            unawaited(_doubleClickAt(point, rect, scale, e));
          }
        } else {
          _lastTapTime = now;
          _lastTapLocal = point;
          if (_trackpadMode) {
            unawaited(_rawClick('left', e));
          } else {
            unawaited(_clickAt(point, rect, scale, e));
          }
        }
      }
    }
    _singleTouchId = null;
    _singleTouchMoved = false;
    _singleTouchLongPress = false;
    _singleTouchStart = null;
    _singleTouchLast = null;
  }

  void _handleTouchCancel(RustDeskEngineBase e) {
    _longPressTimer?.cancel();
    if (_singleTouchDragging) {
      _singleTouchDragging = false;
      unawaited(e.sendMouseButton('up', 'left'));
    }
    _touchPoints.clear();
    _singleTouchId = null;
    _singleTouchMoved = false;
    _singleTouchLongPress = false;
    _twoFingerGesture = false;
    _twoFingerMode = 'none';
    _twoFingerScrollAccum = Offset.zero;
    _threeFingerHandled = false;
    _threeFingerStartCenter = null;
    _handlePointerCancel(e);
  }

  void _handleThreeFingerSwipe(Offset delta, RustDeskEngineBase e) {
    final platform = widget.engine.peerPlatform.toLowerCase();
    final isMac = platform.contains('mac') || platform.contains('darwin') || platform.contains('osx');
    final isWin = platform.contains('windows');
    if (isMac) {
      String? key;
      if (delta.dy < -40) {
        key = 'VK_UP'; // Mission Control
      } else if (delta.dy > 40) {
        key = 'VK_DOWN'; // App Exposé
      } else if (delta.dx > 40) {
        key = 'VK_LEFT'; // 上一个桌面
      } else if (delta.dx < -40) {
        key = 'VK_RIGHT'; // 下一个桌面
      }
      if (key != null) {
        e.sendKey(key, down: true, press: true, ctrl: true);
        e.sendKey(key, down: false, press: false, ctrl: true);
      }
    } else if (isWin) {
      if (delta.dy > 40) {
        // 三指下滑 → 显示桌面（Win+D）
        e.sendKey('VK_D', down: true, press: true, command: true);
        e.sendKey('VK_D', down: false, press: false, command: true);
      } else if (delta.dy < -40) {
        // 三指上滑 → 任务视图（Win+Tab）
        e.sendKey('VK_TAB', down: true, press: true, command: true);
        e.sendKey('VK_TAB', down: false, press: false, command: true);
      } else if (delta.dx.abs() > 40) {
        // 三指左右滑 → 切换窗口（Alt+Tab）
        e.sendKey('VK_TAB', down: true, press: true, alt: true);
        e.sendKey('VK_TAB', down: false, press: false, alt: true);
      }
    }
  }

  Future<void> _rawClick(String button, RustDeskEngineBase e) async {
    if (widget.watchOnly) return;
    await e.sendMouseButtonRaw('down', button);
    await Future.delayed(const Duration(milliseconds: 55));
    await e.sendMouseButtonRaw('up', button);
  }

  Future<void> _rawDoubleClick(RustDeskEngineBase e) async {
    await _rawClick('left', e);
    await Future.delayed(const Duration(milliseconds: 70));
    await _rawClick('left', e);
  }

  void _handlePointerDown(PointerDownEvent ev, Rect rect, double scale, RustDeskEngineBase e) {
    if (widget.watchOnly) return;
    _focusNode.requestFocus();
    final p = _mapPoint(ev.localPosition, rect, scale, e);
    _lastRemotePoint = p;
    final button = _buttonName(ev.buttons) ?? (ev.kind == PointerDeviceKind.touch ? 'left' : null);
    if (button == null) return;
    _pressedButton = button;
    e.sendMouseButton('down', button, x: p.dx.round(), y: p.dy.round());
  }

  void _handlePointerUp(PointerUpEvent ev, Rect rect, double scale, RustDeskEngineBase e) {
    if (widget.watchOnly) return;
    final button = _pressedButton ?? _buttonName(ev.buttons) ?? (ev.kind == PointerDeviceKind.touch ? 'left' : null);
    if (button == null) return;
    final p = _mapPoint(ev.localPosition, rect, scale, e);
    e.sendMouseButton('up', button, x: p.dx.round(), y: p.dy.round());
    _pressedButton = null;
  }

  void _handlePointerCancel(RustDeskEngineBase e) {
    final button = _pressedButton;
    _pressedButton = null;
    if (button != null) {
      e.sendMouseButton('up', button);
    }
  }

  void _handlePointerSignal(PointerSignalEvent ev, RustDeskEngineBase e) {
    if (widget.watchOnly) return;
    if (ev is PointerScrollEvent) {
      final dy = ev.scrollDelta.dy == 0 ? 0 : (ev.scrollDelta.dy > 0 ? 1 : -1);
      final dx = ev.scrollDelta.dx == 0 ? 0 : (ev.scrollDelta.dx > 0 ? 1 : -1);
      if (dx != 0 || dy != 0) {
        e.sendMouseWheel(dx, dy);
      }
    }
  }

  KeyEventResult _handleKeyEvent(KeyEvent event) {
    if (widget.watchOnly) return KeyEventResult.ignored;
    final name = _rustKeyName(event.logicalKey);
    if (name == null) return KeyEventResult.ignored;
    final hk = HardwareKeyboard.instance;
    final alt = hk.isAltPressed;
    final ctrl = hk.isControlPressed;
    final shift = hk.isShiftPressed;
    final command = hk.isMetaPressed;
    if (event is KeyDownEvent) {
      widget.engine.sendKey(name, down: true, press: false, alt: alt, ctrl: ctrl, shift: shift, command: command);
      return KeyEventResult.handled;
    } else if (event is KeyRepeatEvent) {
      widget.engine.sendKey(name, down: true, press: true, alt: alt, ctrl: ctrl, shift: shift, command: command);
      return KeyEventResult.handled;
    } else if (event is KeyUpEvent) {
      widget.engine.sendKey(name, down: false, press: false, alt: alt, ctrl: ctrl, shift: shift, command: command);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  static const Map<int, String> _specialKeys = {
    0x00100000008: 'VK_BACK',
    0x00100000009: 'VK_TAB',
    0x0010000000d: 'VK_ENTER',
    0x0010000001b: 'VK_ESCAPE',
    0x0010000007f: 'VK_DELETE',
    0x00100000104: 'VK_CAPITAL',
    0x00100000301: 'VK_DOWN',
    0x00100000302: 'VK_LEFT',
    0x00100000303: 'VK_RIGHT',
    0x00100000304: 'VK_UP',
    0x00100000305: 'VK_END',
    0x00100000306: 'VK_HOME',
    0x00100000307: 'VK_NEXT',
    0x00100000308: 'VK_PRIOR',
    0x00100000407: 'VK_INSERT',
    0x00100000801: 'VK_F1',
    0x00100000802: 'VK_F2',
    0x00100000803: 'VK_F3',
    0x00100000804: 'VK_F4',
    0x00100000805: 'VK_F5',
    0x00100000806: 'VK_F6',
    0x00100000807: 'VK_F7',
    0x00100000808: 'VK_F8',
    0x00100000809: 'VK_F9',
    0x0010000080a: 'VK_F10',
    0x0010000080b: 'VK_F11',
    0x0010000080c: 'VK_F12',
    0x00200000100: 'VK_CONTROL',
    0x00200000101: 'RControl',
    0x00200000102: 'VK_SHIFT',
    0x00200000103: 'RShift',
    0x00200000104: 'VK_MENU',
    0x00200000105: 'RAlt',
    0x002000001f6: 'Meta',
  };

  static const Map<int, String> _punctuationKeys = {
    0x20: 'VK_SPACE',
    0x2d: 'VK_MINUS',
    0x3d: 'VK_PLUS',
    0x5b: 'VK_LBRACKET',
    0x5d: 'VK_RBRACKET',
    0x5c: 'VK_BACKSLASH',
    0x3b: 'VK_SEMICOLON',
    0x27: 'VK_QUOTE',
    0x2c: 'VK_COMMA',
    0x2f: 'VK_SLASH',
  };

  String? _rustKeyName(LogicalKeyboardKey key) {
    final id = key.keyId;
    if (id >= 0x61 && id <= 0x7a) {
      return 'VK_${String.fromCharCode(id - 0x20)}';
    }
    if (id >= 0x30 && id <= 0x39) {
      return 'VK_${String.fromCharCode(id)}';
    }
    final special = _specialKeys[id];
    if (special != null) return special;
    final punct = _punctuationKeys[id];
    if (punct != null) return punct;
    final label = key.keyLabel;
    if (label.length == 1) return label;
    return null;
  }
}


class _UploadDialog extends StatefulWidget {
  const _UploadDialog({required this.remoteDir});
  final String remoteDir;

  @override
  State<_UploadDialog> createState() => _UploadDialogState();
}

class _UploadDialogState extends State<_UploadDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('上传本机文件', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '将上传到远程目录：${widget.remoteDir.isEmpty ? '默认目录' : widget.remoteDir}',
            style: const TextStyle(fontSize: 11.5, height: 1.4, color: WLColors.textTertiary),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            autofocus: true,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
            decoration: InputDecoration(
              hintText: '本机文件绝对路径',
              fillColor: WLColors.field,
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: WLColors.border)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: WLColors.blue, width: 1.3)),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消', style: TextStyle(color: WLColors.textSecondary, fontWeight: FontWeight.w600)),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          style: FilledButton.styleFrom(
            backgroundColor: WLColors.blue,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          ),
          child: const Text('上传', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
