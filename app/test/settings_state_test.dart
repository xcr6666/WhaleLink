import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/engine_settings.dart';
import 'package:whalelink_app/engine/settings_store.dart';
import 'package:whalelink_app/models.dart';

void main() {
  test('engine settings survive json round-trip', () {
    final s = EngineSettingsState()
      ..quality = QualityPreset.ultra
      ..clipboardSync = false
      ..mute = true
      ..privacy = true
      ..approveMode = 'both';
    final restored = EngineSettingsState.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
    expect(restored.quality, QualityPreset.ultra);
    expect(restored.clipboardSync, isFalse);
    expect(restored.mute, isTrue);
    expect(restored.privacy, isTrue);
    expect(restored.approveMode, 'both');
  });

  test('settings, profiles and devices persist and reload', () async {
    final store = MemoryKeyValueStore();
    final state = AppState(store: store);
    await state.load();

    await state.updateSettings((s) {
      s.quality = QualityPreset.hd;
      s.clipboardSync = false;
      s.privacy = true;
    });
    await state.addProfile(const ServerProfile(
      id: 'home',
      name: '家里节点',
      idServer: '10.0.0.2:21116',
      relayServer: '10.0.0.2:21117',
    ));
    await state.selectProfile('home');
    await state.addDevice(RemoteDevice(name: '办公室', code: '123456789'));

    final restored = AppState(store: store);
    await restored.load();
    expect(restored.settings.quality, QualityPreset.hd);
    expect(restored.settings.clipboardSync, isFalse);
    expect(restored.settings.privacy, isTrue);
    expect(restored.profiles.length, 2);
    expect(restored.activeProfile.name, '家里节点');
    expect(restored.devices.single.name, '办公室');
    expect(restored.devices.single.code, '123456789');

    final exported = restored.exportProfilesJson();
    expect(jsonDecode(exported), isA<List<dynamic>>());
    expect(restored.importProfilesJson('not json'), isNotNull);
    expect(
      restored.importProfilesJson('[{"id":"a","name":"A","idServer":"1.2.3.4:21116","relayServer":""}]'),
      isNull,
    );
    expect(restored.profiles.single.name, 'A');
    expect(restored.activeProfile.name, 'A');
    expect(await restored.deleteProfile('a'), isFalse);

    await restored.removeDevice('123456789');
    expect(restored.devices, isEmpty);

    await restored.resetSettings();
    expect(restored.settings.quality, QualityPreset.smart);
    expect(restored.settings.clipboardSync, isTrue);
    expect(restored.settings.privacy, isFalse);
  });
}
