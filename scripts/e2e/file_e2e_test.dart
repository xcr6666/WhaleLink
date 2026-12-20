import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/engine.dart';
import 'package:whalelink_app/engine/engine_api.dart';
import 'package:whalelink_app/engine/rustdesk_engine_io.dart';
import 'package:whalelink_app/models.dart';

void main() {
  test('file session lists remote directory', () async {
    final engine = RustDeskNativeEngine.instance;
    await engine.initialize();
    final events = <EngineEvent>[];
    final sub = engine.events.listen(events.add);
    final result = await engine.connect(const EngineConnectRequest(
      code: '123456785',
      kind: LaunchKind.file,
      profile: ServerProfile.defaultRustDesk,
      password: 'whalelink-test-123',
    ));
    print('connect: ${result.success} ${result.message}');
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (DateTime.now().isBefore(deadline) && !engine.connected) {
      await Future.delayed(const Duration(milliseconds: 200));
      if (engine.lastError != null) break;
    }
    print('connected=${engine.connected} err=${engine.lastError} status=${engine.sessionStatus}');
    expect(engine.connected, isTrue);
    await engine.readRemoteDir('/home/user');
    var processed = 0;
    Map<String, dynamic>? dir;
    final t2 = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(t2) && dir == null) {
      await Future.delayed(const Duration(milliseconds: 200));
      while (processed < events.length) {
        final e = events[processed++];
        if (e.name == 'file_dir') {
          final raw = e.data['value'];
          final decoded = raw is String ? jsonDecode(raw) : raw;
          if (decoded is Map) dir = decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      }
    }
    print('dir path=${dir?['path']} entries=${(dir?['entries'] as List?)?.length}');
    final entries = (dir?['entries'] as List? ?? const []);
    for (final e in entries.take(8)) {
      print('entry: ${e['name']} type=${e['entry_type']} size=${e['size']}');
    }
    await engine.readRemoteDir('/home/user/Music');
    Map<String, dynamic>? subDir;
    final t3 = DateTime.now().add(const Duration(seconds: 8));
    while (DateTime.now().isBefore(t3) && subDir == null) {
      await Future.delayed(const Duration(milliseconds: 200));
      while (processed < events.length) {
        final e = events[processed++];
        if (e.name == 'file_dir') {
          final raw = e.data['value'];
          final decoded = raw is String ? jsonDecode(raw) : raw;
          if (decoded is Map && decoded['path'] == '/home/user/Music') {
            subDir = decoded.map((k, v) => MapEntry(k.toString(), v));
          }
        }
      }
    }
    print('subdir path=${subDir?['path']} entries=${(subDir?['entries'] as List?)?.length}');
    await engine.disconnect();
    await sub.cancel();
    expect(dir, isNotNull);
  }, timeout: const Timeout(Duration(seconds: 40)));
}
