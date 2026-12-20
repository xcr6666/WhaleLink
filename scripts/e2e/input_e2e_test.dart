import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/engine.dart';
import 'package:whalelink_app/engine/rustdesk_engine_io.dart';
import 'package:whalelink_app/models.dart';

void main() {
  test('sends mouse click and text to controlled peer', () async {
    final engine = RustDeskNativeEngine.instance;
    await engine.initialize();
    final result = await engine.connect(const EngineConnectRequest(
      code: '123456782',
      kind: LaunchKind.desktop,
      profile: ServerProfile.defaultRustDesk,
      password: 'whalelink-test-123',
    ));
    print('connect: ${result.success} ${result.message}');
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(deadline) && (engine.frameImage == null || !engine.connected)) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
    final s = engine.displayScale;
    print('connected=${engine.connected} frame=${engine.frameWidth}x${engine.frameHeight} img=${engine.frameImage?.width}x${engine.frameImage?.height} scale=$s err=${engine.lastError}');
    await Future.delayed(const Duration(milliseconds: 400));
    final x = (400 * s).round();
    final y = (250 * s).round();
    await engine.sendMouseMove(x, y);
    await Future.delayed(const Duration(milliseconds: 120));
    await engine.sendMouseButton('down', 'left', x: x, y: y);
    await Future.delayed(const Duration(milliseconds: 60));
    await engine.sendMouseButton('up', 'left', x: x, y: y);
    await Future.delayed(const Duration(milliseconds: 300));
    await engine.sendText('HELLO-WL');
    await Future.delayed(const Duration(milliseconds: 900));
    await engine.disconnect();
  }, timeout: const Timeout(Duration(seconds: 40)));
}
