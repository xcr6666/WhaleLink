import 'dart:convert';

import 'engine/engine_api.dart';
import 'engine/engine_factory.dart';
import 'engine/engine_settings.dart';
import 'engine/settings_store.dart';

enum LaunchKind { desktop, file, terminal, portForward }

class RemoteDevice {
  RemoteDevice({required this.name, required this.code, this.note = '', this.favorite = true});

  final String name;
  final String code;
  final String note;
  bool favorite;

  Map<String, dynamic> toJson() => {
        'name': name,
        'code': code,
        'note': note,
        'favorite': favorite,
      };

  static RemoteDevice? fromJson(Map<String, dynamic> json) {
    final code = json['code'];
    if (code is! String || code.trim().isEmpty) return null;
    final name = json['name'];
    final note = json['note'];
    return RemoteDevice(
      name: name is String && name.trim().isNotEmpty ? name : '远程设备',
      code: code.trim(),
      note: note is String ? note : '',
      favorite: json['favorite'] is bool ? json['favorite'] as bool : true,
    );
  }
}

/// RustDesk 接口配置（与 SwiftUI 版 ServerProfile 字段一致）。
class ServerProfile {
  const ServerProfile({
    required this.id,
    required this.name,
    required this.idServer,
    required this.relayServer,
    this.apiServer = '',
    this.key = '',
  });

  final String id;
  final String name;
  final String idServer;
  final String relayServer;
  final String apiServer;
  final String key;

  /// 开源默认配置：使用 RustDesk 官方公共服务器；不包含任何私有接口/中继/Key。
  /// 私有服务器请在应用「设置 → 接口」里由用户自行填写，或使用本地私有配置导入。
  static const ServerProfile defaultRustDesk = ServerProfile(
    id: 'rustdesk-default',
    name: 'RustDesk 公共服务器',
    idServer: 'rs-ny.rustdesk.com',
    relayServer: '',
    key: '',
  );

  ServerProfile copyWith({
    String? id,
    String? name,
    String? idServer,
    String? relayServer,
    String? apiServer,
    String? key,
  }) {
    return ServerProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      idServer: idServer ?? this.idServer,
      relayServer: relayServer ?? this.relayServer,
      apiServer: apiServer ?? this.apiServer,
      key: key ?? this.key,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'idServer': idServer,
        'relayServer': relayServer,
        'apiServer': apiServer,
        'key': key,
      };

  static ServerProfile? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final idServer = json['idServer'];
    final relayServer = json['relayServer'];
    if (id is! String || id.trim().isEmpty) return null;
    if (idServer is! String || idServer.trim().isEmpty) return null;
    return ServerProfile(
      id: id.trim(),
      name: name is String && name.trim().isNotEmpty ? name.trim() : 'RustDesk',
      idServer: idServer.trim(),
      relayServer: relayServer is String ? relayServer.trim() : '',
      apiServer: json['apiServer'] is String ? (json['apiServer'] as String).trim() : '',
      key: json['key'] is String ? (json['key'] as String).trim() : '',
    );
  }
}

/// 应用状态：设备、接口、设置统一在这里修改并持久化。
class AppState {
  AppState({KeyValueStore? store, this.persistenceEnabled = true})
      : _store = store ?? createKeyValueStore();

  final KeyValueStore _store;
  final bool persistenceEnabled;

  static const _settingsKey = 'whalelink.settings';
  static const _profilesKey = 'whalelink.profiles';
  static const _activeProfileKey = 'whalelink.activeProfileId';
  static const _devicesKey = 'whalelink.devices';
  static const _passwordsKey = 'whalelink.savedPasswords';
  static const _recentKey = 'whalelink.recent';

  String localId = '';
  String localName = '';
  String quickCode = '';
  String quickPassword = '';
  LaunchKind quickKind = LaunchKind.desktop;
  bool quickWatchOnly = false;
  bool forceRelay = false;
  bool online = true;
  int latencyMs = 84;
  final List<RemoteDevice> devices = <RemoteDevice>[];
  final Map<String, String> savedPasswords = <String, String>{};
  final List<Map<String, dynamic>> recentConnections = <Map<String, dynamic>>[];
  final RustDeskEngineBase engine = sharedRustDeskEngine;
  final List<ServerProfile> profiles = <ServerProfile>[ServerProfile.defaultRustDesk];
  String activeProfileId = ServerProfile.defaultRustDesk.id;
  final EngineSettingsState settings = EngineSettingsState();

  ServerProfile get activeProfile {
    for (final profile in profiles) {
      if (profile.id == activeProfileId) return profile;
    }
    return profiles.first;
  }

  set activeProfile(ServerProfile profile) {
    if (!profiles.any((p) => p.id == profile.id)) {
      profiles.add(profile);
    }
    activeProfileId = profile.id;
    _persistProfiles();
  }

  String get activeProfileName => activeProfile.name;

  String get latencyText => '$latencyMs ms';

  List<RemoteDevice> get favorites => devices.where((d) => d.favorite).toList();

  String passwordFor(String code) => savedPasswords[code.trim()] ?? '';

  Future<void> rememberPassword(String code, String password) async {
    final key = code.trim();
    if (key.isEmpty || password.isEmpty) return;
    savedPasswords[key] = password;
    if (!persistenceEnabled) return;
    try {
      await _store.write(_passwordsKey, jsonEncode(savedPasswords));
    } catch (_) {
      // 保存失败不影响本次连接。
    }
  }

  Future<void> load() async {
    if (!persistenceEnabled) return;
    try {
      final rawSettings = await _store.read(_settingsKey);
      if (rawSettings != null && rawSettings.isNotEmpty) {
        final decoded = jsonDecode(rawSettings);
        if (decoded is Map) {
          settings.copyFrom(EngineSettingsState.fromJson(decoded.cast<String, dynamic>()));
        }
      }
    } catch (_) {
      // 损坏的设置按默认值启动。
    }
    try {
      final rawProfiles = await _store.read(_profilesKey);
      if (rawProfiles != null && rawProfiles.isNotEmpty) {
        final decoded = jsonDecode(rawProfiles);
        if (decoded is List) {
          final loaded = <ServerProfile>[];
          for (final item in decoded) {
            if (item is Map) {
              final profile = ServerProfile.fromJson(item.cast<String, dynamic>());
              if (profile != null) loaded.add(profile);
            }
          }
          if (loaded.isNotEmpty) {
            profiles
              ..clear()
              ..addAll(loaded);
          }
        }
      }
      final activeId = await _store.read(_activeProfileKey);
      if (activeId != null && profiles.any((p) => p.id == activeId)) {
        activeProfileId = activeId;
      } else {
        activeProfileId = profiles.first.id;
      }
    } catch (_) {
      profiles
        ..clear()
        ..add(ServerProfile.defaultRustDesk);
      activeProfileId = ServerProfile.defaultRustDesk.id;
    }
    try {
      final rawDevices = await _store.read(_devicesKey);
      if (rawDevices != null && rawDevices.isNotEmpty) {
        final decoded = jsonDecode(rawDevices);
        if (decoded is List) {
          devices.clear();
          for (final item in decoded) {
            if (item is Map) {
              final device = RemoteDevice.fromJson(item.cast<String, dynamic>());
              if (device != null) devices.add(device);
            }
          }
        }
      }
    } catch (_) {
      devices.clear();
    }
    try {
      final rawRecent = await _store.read(_recentKey);
      if (rawRecent != null && rawRecent.isNotEmpty) {
        final decoded = jsonDecode(rawRecent);
        if (decoded is List) {
          recentConnections.clear();
          for (final item in decoded) {
            if (item is Map) recentConnections.add(item.cast<String, dynamic>());
          }
        }
      }
    } catch (_) {
      recentConnections.clear();
    }
    try {
      final rawPasswords = await _store.read(_passwordsKey);
      if (rawPasswords != null && rawPasswords.isNotEmpty) {
        final decoded = jsonDecode(rawPasswords);
        if (decoded is Map) {
          savedPasswords.clear();
          decoded.forEach((k, v) {
            if (k is String && v is String && k.trim().isNotEmpty && v.isNotEmpty) {
              savedPasswords[k.trim()] = v;
            }
          });
        }
      }
    } catch (_) {
      savedPasswords.clear();
    }
  }

  Future<void> updateSettings(void Function(EngineSettingsState state) change) async {
    change(settings);
    await saveSettings();
  }

  Future<void> saveSettings() async {
    if (!persistenceEnabled) return;
    try {
      await _store.write(_settingsKey, jsonEncode(settings.toJson()));
    } catch (_) {
      // 忽略持久化失败，保留内存中的设置。
    }
  }

  Future<void> resetSettings() async {
    settings.reset();
    await saveSettings();
  }

  Future<void> selectProfile(String id) async {
    if (!profiles.any((p) => p.id == id)) return;
    activeProfileId = id;
    await _persistProfiles();
  }

  Future<void> addProfile(ServerProfile profile) async {
    var next = profile;
    if (next.id.trim().isEmpty || profiles.any((p) => p.id == next.id)) {
      next = next.copyWith(id: 'profile-${DateTime.now().microsecondsSinceEpoch}');
    }
    profiles.add(next);
    await _persistProfiles();
  }

  Future<void> updateProfile(ServerProfile profile) async {
    final index = profiles.indexWhere((p) => p.id == profile.id);
    if (index < 0) return;
    profiles[index] = profile;
    await _persistProfiles();
  }

  Future<bool> deleteProfile(String id) async {
    if (profiles.length <= 1) return false;
    final index = profiles.indexWhere((p) => p.id == id);
    if (index < 0) return false;
    profiles.removeAt(index);
    if (activeProfileId == id) {
      activeProfileId = profiles.first.id;
    }
    await _persistProfiles();
    return true;
  }

  String exportProfilesJson() {
    return const JsonEncoder.withIndent('  ').convert(profiles.map((p) => p.toJson()).toList());
  }

  /// 导入接口 JSON；成功返回 null，失败返回可直接展示的错误文案。
  String? importProfilesJson(String raw) {
    try {
      final decoded = jsonDecode(raw.trim());
      if (decoded is! List) return '接口 JSON 需要是数组格式';
      final imported = <ServerProfile>[];
      for (final item in decoded) {
        if (item is Map) {
          final profile = ServerProfile.fromJson(item.cast<String, dynamic>());
          if (profile != null) imported.add(profile);
        }
      }
      if (imported.isEmpty) return '没有可导入的接口（需要 id 与 idServer）';
      final unique = <String, ServerProfile>{};
      for (final profile in imported) {
        unique[profile.id] = profile;
      }
      profiles
        ..clear()
        ..addAll(unique.values);
      if (!profiles.any((p) => p.id == activeProfileId)) {
        activeProfileId = profiles.first.id;
      }
      _persistProfiles();
      return null;
    } catch (_) {
      return 'JSON 格式无效';
    }
  }

  Future<void> addDevice(RemoteDevice device) async {
    final code = device.code.trim();
    if (code.isEmpty) return;
    final index = devices.indexWhere((d) => d.code == code);
    if (index >= 0) {
      devices[index] = RemoteDevice(
        name: device.name.trim().isEmpty ? devices[index].name : device.name.trim(),
        code: code,
        note: device.note,
        favorite: device.favorite,
      );
    } else {
      devices.add(RemoteDevice(
        name: device.name.trim().isEmpty ? '远程设备' : device.name.trim(),
        code: code,
        note: device.note,
        favorite: device.favorite,
      ));
    }
    await _persistDevices();
  }

  Future<void> removeDevice(String code) async {
    devices.removeWhere((d) => d.code == code);
    await _persistDevices();
  }

  Future<void> addRecentConnection(String code, {String name = '', LaunchKind kind = LaunchKind.desktop}) async {
    final c = code.trim();
    if (c.isEmpty) return;
    recentConnections.removeWhere((e) => (e['code'] ?? '').toString() == c);
    recentConnections.insert(0, {
      'code': c,
      'name': name.trim().isEmpty ? c : name.trim(),
      'kind': kind.name,
      'time': DateTime.now().millisecondsSinceEpoch,
    });
    if (recentConnections.length > 20) recentConnections.removeRange(20, recentConnections.length);
    if (!persistenceEnabled) return;
    try {
      await _store.write(_recentKey, jsonEncode(recentConnections));
    } catch (_) {}
  }

  Future<void> removeRecentConnection(String code) async {
    recentConnections.removeWhere((e) => (e['code'] ?? '').toString() == code);
    if (!persistenceEnabled) return;
    try {
      await _store.write(_recentKey, jsonEncode(recentConnections));
    } catch (_) {}
  }

  Future<void> _persistProfiles() async {
    if (!persistenceEnabled) return;
    try {
      await _store.write(_profilesKey, jsonEncode(profiles.map((p) => p.toJson()).toList()));
      await _store.write(_activeProfileKey, activeProfileId);
    } catch (_) {
      // 忽略持久化失败。
    }
  }

  Future<void> _persistDevices() async {
    if (!persistenceEnabled) return;
    try {
      await _store.write(_devicesKey, jsonEncode(devices.map((d) => d.toJson()).toList()));
    } catch (_) {
      // 忽略持久化失败。
    }
  }
}
