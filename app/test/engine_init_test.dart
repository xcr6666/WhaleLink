import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/rustdesk_engine_io.dart';

void main() {
  test('initializes the real RustDesk engine and reads local id/version', () async {
    final engine = RustDeskNativeEngine.instance;
    await engine.initialize(deviceId: 'whalelink-test-guid', deviceName: 'WhaleLink Test');
    expect(engine.error, isNull);
    expect(engine.initialized, isTrue);
    expect(engine.version, isNotEmpty);
    expect(engine.localId, isNotEmpty);
    expect(engine.localName, 'WhaleLink Test');
  }, timeout: const Timeout(Duration(seconds: 30)));
}
