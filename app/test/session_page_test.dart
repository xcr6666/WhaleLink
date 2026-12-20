// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/engine_api.dart';
import 'package:whalelink_app/engine/rustdesk_engine_stub.dart';
import 'package:whalelink_app/models.dart';
import 'package:whalelink_app/session_page.dart';

class _RecordingEngine extends RustDeskEngineStub {
  final List<String> calls = <String>[];
  final StreamController<EngineEvent> _controller = StreamController<EngineEvent>.broadcast();

  @override
  Stream<EngineEvent> get events => _controller.stream;

  void emit(EngineEvent event) => _controller.add(event);

  @override
  Future<void> openTerminal(int terminalId, {int rows = 30, int cols = 100}) async {
    calls.add('openTerminal:$terminalId');
  }

  @override
  Future<void> sendTerminalInput(int terminalId, String data) async {
    calls.add('terminalInput:$terminalId:$data');
  }

  @override
  Future<void> readRemoteDir(String path, {bool includeHidden = false}) async {
    calls.add('readRemoteDir:$path');
  }

  @override
  Future<String?> defaultDownloadDir() async => '/tmp/wl_downloads';

  @override
  Future<int> downloadFile(String remotePath, String localPath, {bool includeHidden = false, bool isDir = false}) async {
    calls.add('download:$remotePath->$localPath');
    return 77;
  }

  @override
  Future<int> uploadFile(String localPath, String remoteDir, {bool includeHidden = false}) async {
    calls.add('upload:$localPath->$remoteDir');
    return 78;
  }

  @override
  Future<void> addPortForward(int localPort, String remoteHost, int remotePort) async {
    calls.add('addPortForward:$localPort:$remoteHost:$remotePort');
  }

  @override
  Future<void> removePortForward(int localPort) async {
    calls.add('removePortForward:$localPort');
  }

  @override
  Future<void> setTrackpadSpeed(int speed) async {
    calls.add('trackpad:$speed');
  }

  @override
  Future<void> setImageQuality(String quality) async {
    calls.add('quality:$quality');
  }

  @override
  Future<void> setCustomFps(int fps) async {
    calls.add('fps:$fps');
  }

  @override
  Future<void> changeResolution(int width, int height) async {
    calls.add('resolution:$width:$height');
  }

  @override
  Future<void> sendMouseButtonRaw(String type, String button) async {
    calls.add('raw:$type:$button');
  }

  @override
  Future<void> sendMouseRelative(int dx, int dy) async {
    calls.add('relative:$dx:$dy');
  }

  @override
  Future<void> sendMouseMove(int x, int y, {String? buttons}) async {
    calls.add('move:$x:$y');
  }

  @override
  Future<void> sendMouseButton(String type, String button, {int x = 0, int y = 0}) async {
    if (type == 'down') calls.add('move:$x:$y');
    calls.add('$type:$button');
  }

  @override
  Future<void> sendMouseWheel(int dx, int dy) async {
    calls.add('wheel:$dx:$dy');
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
    calls.add('key:$name:down=$down');
  }
}

void main() {
  testWidgets('session page renders frame and maps pointer/keyboard input', (tester) async {
    final engine = _RecordingEngine()
      ..connected = true
      ..sessionStatus = '已连接'
      ..frameWidth = 200
      ..frameHeight = 100
      ..displayScale = 2.0;
    late ui.Image image;
    await tester.runAsync(() async {
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        Uint8List.fromList(List<int>.filled(2 * 2 * 4, 255)),
        2,
        2,
        ui.PixelFormat.rgba8888,
        completer.complete,
      );
      image = await completer.future;
    });
    engine.frameImage = image;

    await tester.pumpWidget(MaterialApp(home: SessionPage(engine: engine, peerId: '123456782')));
    await tester.pump();

    expect(find.byType(RawImage), findsOneWidget);
    expect(find.text('123456782'), findsOneWidget);

    // 手机端默认虚拟鼠标；切回直接触控再验证绝对坐标点击。
    await tester.tap(find.text('虚拟鼠标'));
    await tester.pump(const Duration(milliseconds: 100));
    final rawCenter = tester.getCenter(find.byType(RawImage));
    await tester.tapAt(rawCenter);
    await tester.pump(const Duration(milliseconds: 120));
    expect(engine.calls, containsAllInOrder(['move:100:50', 'down:left', 'up:left']));

    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(engine.calls.any((c) => c.startsWith('key:VK_A:down=true')), isTrue);
    expect(engine.calls.any((c) => c.startsWith('key:VK_A:down=false')), isTrue);
  });

  testWidgets('terminal mode opens terminal, shows output and sends input', (tester) async {
    final engine = _RecordingEngine();
    await tester.pumpWidget(MaterialApp(home: SessionPage(engine: engine, peerId: '123', kind: LaunchKind.terminal)));
    engine.connected = true;
    engine.notifyListeners();
    await tester.pump();
    expect(engine.calls, contains('openTerminal:1'));

    engine.emit(EngineEvent('terminal_response', {
      'terminal_id': 1,
      'type': 'data',
      'data': base64Encode(utf8.encode('hello-term\r\n')),
    }, ''));
    await tester.pump();
    expect(find.textContaining('hello-term'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'echo hi');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(engine.calls, contains('terminalInput:1:echo hi\r'));
  });

  testWidgets('file mode lists remote directory and enters subfolder', (tester) async {
    final engine = _RecordingEngine();
    await tester.pumpWidget(MaterialApp(home: SessionPage(engine: engine, peerId: '123', kind: LaunchKind.file)));
    engine.connected = true;
    engine.notifyListeners();
    await tester.pump();
    expect(engine.calls, contains('readRemoteDir:'));

    engine.emit(EngineEvent('file_dir', {
      'value': jsonEncode({
        'path': '/Users/test',
        'entries': [
          {'entry_type': 1, 'name': 'Documents', 'size': 0},
          {'entry_type': 4, 'name': 'a.txt', 'size': 1234},
        ],
      }),
    }, ''));
    await tester.pump();
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('a.txt'), findsOneWidget);
    expect(find.text('1.2 KB'), findsOneWidget);

    // 下载文件
    await tester.tap(find.byIcon(Icons.download_rounded));
    await tester.pump();
    expect(engine.calls, contains('download:/Users/test/a.txt->/tmp/wl_downloads/a.txt'));
    expect(find.textContaining('准备下载 a.txt'), findsOneWidget);
    engine.emit(EngineEvent('job_progress', {
      'id': '77',
      'file_num': '0',
      'speed': '1024',
      'finished_size': '512',
    }, ''));
    await tester.pump();
    expect(find.textContaining('下载中 a.txt'), findsOneWidget);
    engine.emit(EngineEvent('job_done', {'id': '77', 'file_num': '0'}, ''));
    await tester.pump();
    expect(find.textContaining('下载完成：a.txt'), findsOneWidget);

    // 上传本机文件
    await tester.tap(find.byIcon(Icons.upload_file_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '/tmp/upload-src.txt');
    await tester.tap(find.text('上传'));
    await tester.pumpAndSettle();
    expect(engine.calls, contains('upload:/tmp/upload-src.txt->/Users/test'));
    expect(find.textContaining('准备上传 upload-src.txt'), findsOneWidget);
    engine.emit(EngineEvent('job_progress', {
      'id': '78',
      'file_num': '0',
      'speed': '2048',
      'finished_size': '1024',
    }, ''));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('上传中 upload-src.txt'), findsOneWidget);
    engine.emit(EngineEvent('job_done', {'id': '78', 'file_num': '0'}, ''));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('上传完成：upload-src.txt'), findsOneWidget);
    // 上传完成后自动刷新目录
    engine.emit(EngineEvent('file_dir', {
      'value': jsonEncode({
        'path': '/Users/test',
        'entries': [
          {'entry_type': 1, 'name': 'Documents', 'size': 0},
          {'entry_type': 4, 'name': 'a.txt', 'size': 1234},
        ],
      }),
    }, ''));
    await tester.pump();

    await tester.tap(find.text('Documents'));
    await tester.pump();
    expect(engine.calls, contains('readRemoteDir:/Users/test/Documents'));
    engine.emit(EngineEvent('file_dir', {
      'value': jsonEncode({'path': '/Users/test/Documents', 'entries': []}),
    }, ''));
    await tester.pump();
  });

  testWidgets('watch-only mode ignores pointer and keyboard input', (tester) async {
    final engine = _RecordingEngine()
      ..connected = true
      ..frameWidth = 200
      ..frameHeight = 100;
    late ui.Image image;
    await tester.runAsync(() async {
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        Uint8List.fromList(List<int>.filled(2 * 2 * 4, 255)),
        2,
        2,
        ui.PixelFormat.rgba8888,
        completer.complete,
      );
      image = await completer.future;
    });
    engine.frameImage = image;

    await tester.pumpWidget(MaterialApp(home: SessionPage(engine: engine, peerId: '123456782', watchOnly: true)));
    await tester.pump();
    expect(find.text('观看模式'), findsOneWidget);

    await tester.tapAt(tester.getCenter(find.byType(RawImage)));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(engine.calls.where((c) => c.startsWith('move:') || c.contains(':left') || c.startsWith('key:')), isEmpty);
  });

  testWidgets('port forward mode adds and removes forwarding rules', (tester) async {
    final engine = _RecordingEngine();
    await tester.pumpWidget(MaterialApp(home: SessionPage(engine: engine, peerId: '123', kind: LaunchKind.portForward)));
    engine.connected = true;
    engine.notifyListeners();
    await tester.pump();
    expect(find.text('端口转发'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(3));

    await tester.tap(find.text('添加转发'));
    await tester.pump();
    expect(engine.calls, contains('addPortForward:8080:127.0.0.1:80'));
    expect(find.textContaining('本机 8080 → 127.0.0.1:80'), findsOneWidget);

    await tester.tap(find.byTooltip('移除转发'));
    await tester.pump();
    expect(engine.calls, contains('removePortForward:8080'));
    expect(find.textContaining('本机 8080'), findsNothing);
  });

  testWidgets('session control panel exposes quality/fps/resolution/mouse modes', (tester) async {
    tester.view.physicalSize = const Size(390, 1700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final engine = _RecordingEngine();
    engine.connected = true;
    await tester.pumpWidget(MaterialApp(home: SessionPage(engine: engine, peerId: '123456782')));
    await tester.pump();

    expect(find.text('更多'), findsOneWidget);
    expect(find.text('显示桌面'), findsOneWidget);
    expect(find.text('虚拟鼠标'), findsOneWidget);

    await tester.tap(find.text('更多'));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('控制中心'), findsWidgets);
    expect(find.text('画质'), findsOneWidget);
    expect(find.text('帧率'), findsOneWidget);
    expect(find.text('分辨率'), findsOneWidget);
    expect(find.text('外设 / 鼠标'), findsOneWidget);

    await tester.ensureVisible(find.text('画质'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('画质'));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('高清（高画质）'), findsOneWidget);
    await tester.ensureVisible(find.text('高清（高画质）'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('高清（高画质）'));
    await tester.pump(const Duration(milliseconds: 450));
    expect(engine.calls, contains('quality:best'));

    await tester.tap(find.byIcon(Icons.arrow_back_rounded).last);
    await tester.pump(const Duration(milliseconds: 450));
    await tester.ensureVisible(find.text('外设 / 鼠标'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('外设 / 鼠标'));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.ensureVisible(find.text('虚拟鼠标（触控板）'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('虚拟鼠标（触控板）'));
    await tester.pump(const Duration(milliseconds: 450));
    expect(engine.calls, contains('trackpad:10'));
    expect(tester.takeException(), isNull);
  });
}

