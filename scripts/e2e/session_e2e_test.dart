import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/engine.dart';
import 'package:whalelink_app/engine/rustdesk_engine_io.dart';
import 'package:whalelink_app/models.dart';

void main() {
  test('connects to local controlled host and receives frames', () async {
    final engine = RustDeskNativeEngine.instance;
    await engine.initialize();
    print('init: error=${engine.error} id=${engine.localId} version=${engine.version}');
    final bind = engine.binding!;
    const pwd = 'whalelink-test-123';
    final result = await engine.connect(EngineConnectRequest(
      code: '123456782',
      kind: LaunchKind.desktop,
      profile: ServerProfile.defaultRustDesk,
      password: pwd,
    ));
    print('connect: success=${result.success} msg=${result.message}');
    final deadline = DateTime.now().add(const Duration(seconds: 25));
    var lastLog = '';
    while (DateTime.now().isBefore(deadline)) {
      await Future.delayed(const Duration(milliseconds: 300));
      final log = 'status=${engine.status} session=${engine.sessionStatus} connected=${engine.connected} frame=${engine.frameWidth}x${engine.frameHeight} hasImage=${engine.frameImage != null} err=${engine.lastError} prompt=${engine.pendingPrompt?.type}';
      if (log != lastLog) {
        print(log);
        lastLog = log;
      }
      if (engine.frameImage != null) break;
    }
    print('final: connected=${engine.connected} frame=${engine.frameWidth}x${engine.frameHeight} hasImage=${engine.frameImage != null} err=${engine.lastError} session=${engine.sessionStatus}');
    expect(engine.frameImage, isNotNull);
    final png = await engine.frameImage!.toByteData(format: ui.ImageByteFormat.png);
    if (png != null) {
      await File('/tmp/wl_remote_frame.png').writeAsBytes(png.buffer.asUint8List());
      print('saved frame png bytes=${png.lengthInBytes}');
    }
    expect(engine.frameWidth, greaterThan(0));
    expect(engine.frameHeight, greaterThan(0));
    await engine.sendMouseMove(200, 200);
    await engine.sendMouseButton('down', 'left', x: 200, y: 200);
    await engine.sendMouseButton('up', 'left', x: 200, y: 200);
    await engine.sendKey('VK_A', down: true);
    await engine.sendKey('VK_A', down: false);
    await engine.sendText('hello');
    print('input calls dispatched');
    await engine.disconnect();
    expect(engine.frameImage, isNull);
  }, timeout: const Timeout(Duration(seconds: 45)));
}
