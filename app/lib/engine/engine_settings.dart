/// 画质预设与 RustDesk 引擎配置映射（与 macOS SwiftUI 版 EngineSettings 保持一致）。
enum QualityPreset {
  smart('智能'),
  smooth('流畅'),
  hd('高清'),
  ultra('超清'),
  original('原画');

  const QualityPreset(this.label);
  final String label;

  Map<String, String> get options {
    // 速度优先：默认开启硬件编解码，并优先 H.264（硬件/软件编码都更轻、延迟更低）。
    // AV1 软件编码非常吃 CPU，仅在用户明确选原画/超清时保留较高画质档位，但仍不强制 AV1。
    switch (this) {
      case QualityPreset.smart:
        return {'enable-hwcodec': 'Y', 'av1-test': 'N', 'codec-preference': 'vp8'};
      case QualityPreset.smooth:
        return {'enable-hwcodec': 'Y', 'av1-test': 'N', 'codec-preference': 'vp8'};
      case QualityPreset.hd:
        return {'enable-hwcodec': 'Y', 'av1-test': 'N', 'codec-preference': 'vp8'};
      case QualityPreset.ultra:
        return {'enable-hwcodec': 'Y', 'av1-test': 'N', 'codec-preference': 'auto'};
      case QualityPreset.original:
        return {'enable-hwcodec': 'Y', 'av1-test': 'N', 'codec-preference': 'auto'};
    }
  }
}

/// 鲸联设置层：所有字段最终都会写入 RustDesk 真实配置键。
class EngineSettingsState {
  QualityPreset quality = QualityPreset.smart;
  bool clipboardSync = true;
  bool mute = false;
  bool privacy = false;
  bool allowFileTransfer = true;
  bool allowTerminal = true;
  bool allowTunnel = true;
  bool allowRemoteRestart = true;
  String approveMode = 'password';
  String fixedPassword = '';

  static const approveModes = ['password', 'click', 'both'];

  Map<String, String> toEngineOptions({Map<String, String> serverOptions = const {}}) {
    final result = <String, String>{...quality.options};
    result['enable-clipboard'] = clipboardSync ? 'Y' : 'N';
    result['enable-audio'] = mute ? 'N' : 'Y';
    result['enable-privacy-mode'] = privacy ? 'Y' : 'N';
    result['enable-file-transfer'] = allowFileTransfer ? 'Y' : 'N';
    result['enable-terminal'] = allowTerminal ? 'Y' : 'N';
    result['enable-tunnel'] = allowTunnel ? 'Y' : 'N';
    result['enable-remote-restart'] = allowRemoteRestart ? 'Y' : 'N';
    result['approve-mode'] = approveModes.contains(approveMode) ? approveMode : 'password';
    result.addAll(serverOptions);
    return result;
  }

  Map<String, dynamic> toJson() => {
        'quality': quality.name,
        'clipboardSync': clipboardSync,
        'mute': mute,
        'privacy': privacy,
        'allowFileTransfer': allowFileTransfer,
        'allowTerminal': allowTerminal,
        'allowTunnel': allowTunnel,
        'allowRemoteRestart': allowRemoteRestart,
        'approveMode': approveMode,
        'fixedPassword': fixedPassword,
      };

  static EngineSettingsState fromJson(Map<String, dynamic> json) {
    final state = EngineSettingsState();
    final qualityName = json['quality'];
    if (qualityName is String) {
      for (final preset in QualityPreset.values) {
        if (preset.name == qualityName) {
          state.quality = preset;
          break;
        }
      }
    }
    state.clipboardSync = json['clipboardSync'] is bool ? json['clipboardSync'] as bool : true;
    state.mute = json['mute'] is bool ? json['mute'] as bool : false;
    state.privacy = json['privacy'] is bool ? json['privacy'] as bool : false;
    state.allowFileTransfer = json['allowFileTransfer'] is bool ? json['allowFileTransfer'] as bool : true;
    state.allowTerminal = json['allowTerminal'] is bool ? json['allowTerminal'] as bool : true;
    state.allowTunnel = json['allowTunnel'] is bool ? json['allowTunnel'] as bool : true;
    state.allowRemoteRestart = json['allowRemoteRestart'] is bool ? json['allowRemoteRestart'] as bool : true;
    final mode = json['approveMode'];
    state.approveMode = mode is String && approveModes.contains(mode) ? mode : 'password';
    state.fixedPassword = json['fixedPassword'] is String ? json['fixedPassword'] as String : '';
    return state;
  }

  void reset() {
    quality = QualityPreset.smart;
    clipboardSync = true;
    mute = false;
    privacy = false;
    allowFileTransfer = true;
    allowTerminal = true;
    allowTunnel = true;
    allowRemoteRestart = true;
    approveMode = 'password';
    fixedPassword = '';
  }

  void copyFrom(EngineSettingsState other) {
    quality = other.quality;
    clipboardSync = other.clipboardSync;
    mute = other.mute;
    privacy = other.privacy;
    allowFileTransfer = other.allowFileTransfer;
    allowTerminal = other.allowTerminal;
    allowTunnel = other.allowTunnel;
    allowRemoteRestart = other.allowRemoteRestart;
    approveMode = other.approveMode;
    fixedPassword = other.fixedPassword;
  }
}
