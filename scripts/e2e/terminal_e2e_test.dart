import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/engine.dart';
import 'package:whalelink_app/engine/engine_api.dart';
import 'package:whalelink_app/engine/rustdesk_engine_io.dart';
import 'package:whalelink_app/models.dart';

void main() {
  test('terminal session opens and echoes command', () async {
    final engine = RustDeskNativeEngine.instance;
    await engine.initialize();
    final events = <EngineEvent>[];
    final sub = engine.events.listen(events.add);
    final result = await engine.connect(const EngineConnectRequest(
      code: '123456784',
      kind: LaunchKind.terminal,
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
    await engine.openTerminal(1, rows: 30, cols: 100);
    var opened = false;
    var sent = false;
    var processed = 0;
    final decoded = StringBuffer();
    final t2 = DateTime.now().add(const Duration(seconds: 20));
    while (DateTime.now().isBefore(t2) && !decoded.toString().contains('WL_TERM_OK')) {
      await Future.delayed(const Duration(milliseconds: 200));
      while (processed < events.length) {
        final e = events[processed++];
        if (e.name == 'terminal_response') {
          final type = e.data['type'];
          if (type == 'opened' && !opened) {
            opened = true;
            print('terminal opened: ${e.data}');
            await Future.delayed(const Duration(milliseconds: 800));
            await engine.sendTerminalInput(1, 'echo WL_TERM_OK\r');
            sent = true;
          } else if (type == 'data') {
            final raw = e.data['data'];
            if (raw is String && raw.isNotEmpty) {
              try {
                decoded.write(utf8.decode(base64Decode(raw), allowMalformed: true));
              } catch (_) {
                decoded.write(raw);
              }
            }
          } else if (type == 'error') {
            print('terminal error: ${e.data}');
          }
        }
      }
    }
    final text = decoded.toString();
    print('opened=$opened sent=$sent decodedLen=${text.length} contains=${text.contains('WL_TERM_OK')}');
    final idx = text.indexOf('echo WL_TERM_OK');
    print('sample=${idx >= 0 ? text.substring(idx, (idx + 120).clamp(0, text.length)).replaceAll('\n', ' | ') : text.substring(text.length > 160 ? text.length - 160 : 0).replaceAll('\n', ' | ')}');
    await engine.disconnect();
    await sub.cancel();
    expect(text.contains('WL_TERM_OK'), isTrue);
  }, timeout: const Timeout(Duration(seconds: 50)));
}
