import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/engine.dart';
import 'package:whalelink_app/engine/engine_api.dart';
import 'package:whalelink_app/engine/rustdesk_engine_io.dart';
import 'package:whalelink_app/models.dart';

void main() {
  test('downloads a file from remote file session', () async {
    final engine = RustDeskNativeEngine.instance;
    await engine.initialize();
    final events = <EngineEvent>[];
    final sub = engine.events.listen(events.add);
    final result = await engine.connect(const EngineConnectRequest(
      code: '123456787',
      kind: LaunchKind.file,
      profile: ServerProfile.defaultRustDesk,
      password: 'whalelink-test-123',
    ));
    print('connect: ${result.success} ${result.message}');
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(deadline) && !engine.connected) {
      await Future.delayed(const Duration(milliseconds: 200));
      if (engine.lastError != null) break;
    }
    print('connected=${engine.connected} err=${engine.lastError} status=${engine.sessionStatus}');
    expect(engine.connected, isTrue);
    final dst = File('/tmp/wl_download_dst.txt');
    if (dst.existsSync()) dst.deleteSync();
    final actId = await engine.downloadFile('/tmp/wl_download_src.txt', dst.path);
    print('download actId=$actId');
    var processed = 0;
    var done = false;
    var error = '';
    final t2 = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(t2) && !done) {
      await Future.delayed(const Duration(milliseconds: 200));
      while (processed < events.length) {
        final e = events[processed++];
        if (e.name == 'job_progress' || e.name == 'job_done' || e.name == 'job_error') {
          print('event ${e.name}: ${e.data}');
        }
        if (e.name == 'job_done' && e.data['id']?.toString() == '$actId') done = true;
        if (e.name == 'job_error' && e.data['id']?.toString() == '$actId') { error = e.data['err']?.toString() ?? 'err'; done = true; }
      }
    }
    await Future.delayed(const Duration(milliseconds: 300));
    final exists = dst.existsSync();
    final content = exists ? dst.readAsStringSync() : '';
    print('done=$done error=$error exists=$exists content=$content');
    await engine.disconnect();
    await sub.cancel();
    expect(error, isEmpty);
    expect(content, 'WHALELINK-DOWNLOAD-OK');
  }, timeout: const Timeout(Duration(seconds: 40)));
}
