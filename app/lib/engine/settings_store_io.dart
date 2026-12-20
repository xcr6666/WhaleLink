import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'key_value_store.dart';

const MethodChannel _storageChannel = MethodChannel('whalelink/storage');

class _IoKeyValueStore implements KeyValueStore {
  Map<String, String>? _cache;

  File? get _file {
    if (Platform.isAndroid) return null;
    if (Platform.isIOS) {
      final root = Directory.systemTemp.parent.path;
      return File('$root/Library/Application Support/WhaleLink/store.json');
    }
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home == null || home.isEmpty) return null;
    return File('$home${Platform.pathSeparator}.whalelink${Platform.pathSeparator}store.json');
  }

  Future<Map<String, String>> _load() async {
    if (_cache != null) return _cache!;
    final file = _file;
    if (file != null && await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          _cache = decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
      } catch (_) {
        // 损坏的本地配置直接忽略，按默认值启动。
      }
    }
    return _cache ??= <String, String>{};
  }

  Future<void> _flush() async {
    final file = _file;
    if (file == null || _cache == null) return;
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(_cache));
    } catch (_) {
      // 持久化失败不阻塞 UI；下次修改会再次尝试写入。
    }
  }

  @override
  Future<String?> read(String key) async {
    if (Platform.isAndroid) {
      try {
        return await _storageChannel.invokeMethod<String>('getString', {'key': key});
      } catch (_) {
        return null;
      }
    }
    return (await _load())[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (Platform.isAndroid) {
      try {
        await _storageChannel.invokeMethod('setString', {'key': key, 'value': value});
      } catch (_) {
        // 原生存储不可用时退化为仅本次会话生效。
      }
      return;
    }
    final map = await _load();
    map[key] = value;
    await _flush();
  }
}

KeyValueStore createStore() => _IoKeyValueStore();
