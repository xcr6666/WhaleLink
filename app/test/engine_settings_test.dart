import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/engine/engine_settings.dart';

void main() {
  test('quality presets map to the same RustDesk options as macOS', () {
    expect(QualityPreset.smart.options, {'enable-hwcodec': 'Y', 'av1-test': 'N', 'codec-preference': 'vp8'});
    expect(QualityPreset.smooth.options['codec-preference'], 'vp8');
    expect(QualityPreset.hd.options['codec-preference'], 'vp8');
    expect(QualityPreset.ultra.options, {'enable-hwcodec': 'Y', 'av1-test': 'N', 'codec-preference': 'auto'});
    expect(QualityPreset.values.length, 5);
  });

  test('permissions, privacy and approve-mode map to engine keys', () {
    final s = EngineSettingsState()
      ..quality = QualityPreset.hd
      ..clipboardSync = false
      ..mute = true
      ..privacy = true
      ..allowFileTransfer = false
      ..allowTerminal = false
      ..allowTunnel = false
      ..allowRemoteRestart = false
      ..approveMode = 'click';
    final o = s.toEngineOptions(serverOptions: {'custom-rendezvous-server': 'a:1', 'relay-server': 'b:2'});
    expect(o['codec-preference'], 'vp8');
    expect(o['enable-clipboard'], 'N');
    expect(o['enable-audio'], 'N');
    expect(o['enable-privacy-mode'], 'Y');
    expect(o['enable-file-transfer'], 'N');
    expect(o['enable-terminal'], 'N');
    expect(o['enable-tunnel'], 'N');
    expect(o['enable-remote-restart'], 'N');
    expect(o['approve-mode'], 'click');
    expect(o['custom-rendezvous-server'], 'a:1');
    expect(o['relay-server'], 'b:2');
    // 非法 approve-mode 回退 password
    expect((EngineSettingsState()..approveMode = 'bad').toEngineOptions()['approve-mode'], 'password');
  });
}
