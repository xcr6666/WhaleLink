import 'dart:io';

import 'package:flutter/foundation.dart';

/// 开机自启动：macOS 用 LaunchAgent，Windows 用当前用户 Run 注册表项。
class AutostartService {
  static const String _label = 'com.whalelink.app';

  static bool get supported => !kIsWeb && (Platform.isMacOS || Platform.isWindows);

  static String get _macPlistPath {
    final home = Platform.environment['HOME'] ?? '';
    return '$home/Library/LaunchAgents/$_label.plist';
  }

  static String _appBundlePath() {
    final exe = Platform.resolvedExecutable;
    final idx = exe.indexOf('.app/Contents/MacOS');
    if (idx > 0) return exe.substring(0, idx + 4);
    return '/Applications/WhaleLink.app';
  }

  static Future<String> _uid() async {
    try {
      final r = await Process.run('id', ['-u']);
      return (r.stdout as String).trim();
    } catch (_) {
      return Platform.environment['UID'] ?? '501';
    }
  }

  static Future<bool> isEnabled() async {
    if (!supported) return false;
    try {
      if (Platform.isMacOS) {
        return File(_macPlistPath).existsSync();
      }
      final r = await Process.run('reg', [
        'query',
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
        '/v',
        'WhaleLink',
      ]);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setEnabled(bool enabled) async {
    if (!supported) return false;
    try {
      if (Platform.isMacOS) {
        final path = _macPlistPath;
        final uid = await _uid();
        if (enabled) {
          final app = _appBundlePath();
          final plist = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$_label</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/open</string>
    <string>-g</string>
    <string>-a</string>
    <string>$app</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><false/>
</dict>
</plist>
''';
          final file = File(path);
          await file.parent.create(recursive: true);
          await file.writeAsString(plist, flush: true);
          await Process.run('launchctl', ['bootout', 'gui/$uid/$_label']);
          final r = await Process.run('launchctl', ['bootstrap', 'gui/$uid', path]);
          return r.exitCode == 0 || file.existsSync();
        }
        await Process.run('launchctl', ['bootout', 'gui/$uid/$_label']);
        final file = File(path);
        if (file.existsSync()) file.deleteSync();
        return true;
      }
      if (enabled) {
        final exe = Platform.resolvedExecutable;
        final r = await Process.run('reg', [
          'add',
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
          '/v',
          'WhaleLink',
          '/t',
          'REG_SZ',
          '/d',
          '"$exe"',
          '/f',
        ]);
        return r.exitCode == 0;
      }
      final r = await Process.run('reg', [
        'delete',
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
        '/v',
        'WhaleLink',
        '/f',
      ]);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}
