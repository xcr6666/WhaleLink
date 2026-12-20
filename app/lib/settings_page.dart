// ignore_for_file: deprecated_member_use
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'engine/engine_settings.dart';
import 'models.dart';
import 'mac_permissions.dart';
import 'autostart.dart';
import 'whale_logo.dart';
import 'theme.dart';

/// Android / iOS 共用设置页（纯控制端，不包含被控端权限项）。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.state});
  final AppState state;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  AppState get app => widget.state;
  EngineSettingsState get s => app.settings;

  final TextEditingController _fixedPasswordController = TextEditingController();
  bool _showFixedPassword = false;
  bool _savingFixedPassword = false;
  bool _hasFixedPassword = false;
  MacPermissionStatus? _permStatus;
  bool _permLoading = false;
  bool _autoStart = false;

  bool get _isDesktopHost =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.windows);

  @override
  void initState() {
    super.initState();
    _fixedPasswordController.text = s.fixedPassword;
    _hasFixedPassword = s.fixedPassword.isNotEmpty;
    _loadFixedPasswordStatus();
    _refreshPermissions();
    _loadAutostart();
  }

  @override
  void dispose() {
    _fixedPasswordController.dispose();
    super.dispose();
  }

  Future<void> _loadFixedPasswordStatus() async {
    if (!_isDesktopHost) return;
    final has = await app.engine.hasPermanentPassword();
    if (!mounted) return;
    setState(() => _hasFixedPassword = has || s.fixedPassword.isNotEmpty);
  }

  Future<void> _saveFixedPassword() async {
    final password = _fixedPasswordController.text.trim();
    if (password.length < 6) {
      _toast('固定密码至少 6 位');
      return;
    }
    setState(() => _savingFixedPassword = true);
    final ok = await app.engine.setPermanentPassword(password);
    if (!mounted) return;
    setState(() {
      _savingFixedPassword = false;
      _hasFixedPassword = ok ? true : _hasFixedPassword;
    });
    if (ok) {
      await app.updateSettings((st) => st.fixedPassword = password);
      if (!mounted) return;
      _fixedPasswordController.text = password;
      _toast('固定密码已设置，点眼睛可查看');
    } else {
      _toast('固定密码设置失败');
    }
  }

  Future<void> _clearFixedPassword() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清除固定密码'),
        content: const Text('清除后，其他设备将不能用固定密码连接本机（临时密码仍可用）。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('清除')),
        ],
      ),
    );
    if (ok != true) return;
    final cleared = await app.engine.setPermanentPassword('');
    if (!mounted) return;
    if (cleared) {
      await app.updateSettings((st) => st.fixedPassword = '');
      if (!mounted) return;
      setState(() {
        _hasFixedPassword = false;
        _fixedPasswordController.clear();
        _showFixedPassword = false;
      });
      _toast('固定密码已清除');
    } else {
      _toast('清除固定密码失败');
    }
  }


  Future<void> _refreshPermissions() async {
    if (!MacPermissions.supported) return;
    setState(() => _permLoading = true);
    final st = await MacPermissions.status();
    if (!mounted) return;
    setState(() {
      _permStatus = st;
      _permLoading = false;
    });
  }

  Future<void> _grantPermission(bool screen) async {
    if (screen) {
      await MacPermissions.requestScreenRecording();
      await MacPermissions.openScreenRecordingSettings();
    } else {
      await MacPermissions.requestAccessibility();
      await MacPermissions.openAccessibilitySettings();
    }
    // 授权面板切走后回来需要手动刷新；同时延迟刷新一次。
    await Future.delayed(const Duration(milliseconds: 800));
    await _refreshPermissions();
  }

  Widget _permissionRow(String title, String detail, bool ok, bool screen) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: ok ? const Color(0xFF22C55E) : const Color(0xFFF97066), shape: BoxShape.circle),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WLColors.textPrimary)),
                Text(detail, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
              ],
            ),
          ),
          if (ok)
            const Text('已授权', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF16A34A)))
          else
            TextButton(
              onPressed: () => _grantPermission(screen),
              child: Text(screen ? '去开启屏幕录制' : '去开启辅助功能', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }

  Widget _macPermissionCard() {
    final st = _permStatus;
    final allOk = st?.allGranted ?? false;
    return _card(
      icon: Icons.verified_user_outlined,
      title: 'Mac 系统权限检测',
      subtitle: st == null
          ? '正在检测屏幕录制与辅助功能权限…'
          : (allOk ? '屏幕录制、辅助功能均已授权' : '有权限未授权，被控可能黑屏或键鼠无法操作'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _permissionRow('屏幕录制', '被控时采集屏幕画面，未授权会连上但看不到画面', st?.screenRecording ?? false, true),
          _permissionRow('辅助功能', '远程键鼠注入，未授权会导致点击/键盘无效', st?.accessibility ?? false, false),
          const SizedBox(height: 2),
          Row(
            children: [
              TextButton.icon(
                onPressed: _permLoading ? null : _refreshPermissions,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(_permLoading ? '检测中…' : '重新检测', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => MacPermissions.openScreenRecordingSettings(),
                child: const Text('打开系统设置', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const Text('授权后建议退出并重新打开鲸联；macOS 可能要求重启 App 才生效。', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary, height: 1.45)),
        ],
      ),
    );
  }

  Future<void> _loadAutostart() async {
    if (!AutostartService.supported) return;
    final enabled = await AutostartService.isEnabled();
    if (!mounted) return;
    setState(() => _autoStart = enabled);
  }

  Future<void> _toggleAutostart(bool value) async {
    setState(() => _autoStart = value);
    final ok = await AutostartService.setEnabled(value);
    if (!mounted) return;
    if (!ok) {
      setState(() => _autoStart = !value);
      _toast('开机自启动设置失败');
    } else {
      _toast(value ? '已开启开机自启动' : '已关闭开机自启动');
    }
  }

  Widget _desktopBackgroundCard() {
    return _card(
      icon: Icons.power_settings_new_rounded,
      title: '后台常驻与开机启动',
      subtitle: '关闭窗口后隐藏到${Platform.isMacOS ? '菜单栏' : '系统托盘'}，远程被控服务继续运行',
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('开机自启动', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WLColors.textPrimary)),
                    Text('登录系统后自动在后台启动鲸联', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
                  ],
                ),
              ),
              Switch(value: _autoStart, onChanged: _toggleAutostart),
            ],
          ),
          const SizedBox(height: 4),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('点窗口关闭按钮不会退出；要彻底退出请用菜单栏/托盘的「退出鲸联」。', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary, height: 1.45)),
          ),
        ],
      ),
    );
  }

  Future<void> _showOpenSourceNotice() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('开源许可与版权信息'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  WhaleLogo(size: 44),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('鲸联 WhaleLink', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
                        Text('基于 RustDesk 定制', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WLColors.blue)),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 14),
              Text('版权信息', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
              SizedBox(height: 4),
              Text(
                'Copyright © 2026 WhaleLink Contributors\n'
                'RustDesk Copyright © RustDesk Contributors (https://rustdesk.com)',
                style: TextStyle(fontSize: 11.5, height: 1.55, color: WLColors.textSecondary),
              ),
              SizedBox(height: 12),
              Text('开源许可', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
              SizedBox(height: 4),
              Text(
                '鲸联 WhaleLink 基于 RustDesk 定制，依据 GNU Affero General Public License v3.0（AGPL-3.0）发布。'
                '你可依据该许可证复制、修改和分发本软件；分发修改版本时需保留版权与许可声明，并按 AGPL-3.0 提供对应源代码。\n\n'
                'Flutter Copyright © 2014 The Flutter Authors，BSD-3-Clause 许可。',
                style: TextStyle(fontSize: 11.5, height: 1.55, color: WLColors.textSecondary),
              ),
              SizedBox(height: 10),
              Text(
                '完整许可证文本见项目根目录 LICENSE 与 NOTICE 文件；RustDesk 原始项目：https://github.com/rustdesk/rustdesk',
                style: TextStyle(fontSize: 11, height: 1.5, color: WLColors.textTertiary),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              showLicensePage(
                context: context,
                applicationName: '鲸联 WhaleLink',
                applicationVersion: '2.4.1',
                applicationLegalese: '基于 RustDesk 定制 · Copyright © 2026 WhaleLink Contributors · AGPL-3.0',
              );
            },
            child: const Text('查看第三方许可'),
          ),
        ],
      ),
    );
  }
  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _update(void Function(EngineSettingsState state) change) {
    change(s);
    setState(() {});
    app.saveSettings();
  }

  Future<void> _openProfileEditor([ServerProfile? original]) async {
    final result = await showDialog<ServerProfile>(
      context: context,
      builder: (_) => _ProfileEditorDialog(original: original),
    );
    if (result == null || !mounted) return;
    if (original == null) {
      await app.addProfile(result);
      _toast('已添加接口「${result.name}」');
    } else {
      await app.updateProfile(result);
      _toast('已保存接口「${result.name}」');
    }
    if (mounted) setState(() {});
  }

  Future<void> _selectProfile(ServerProfile profile) async {
    if (app.activeProfileId == profile.id) return;
    await app.selectProfile(profile.id);
    if (!mounted) return;
    setState(() {});
    _toast('已切换到「${profile.name}」');
  }

  Future<void> _deleteProfile(ServerProfile profile) async {
    if (app.profiles.length <= 1) {
      _toast('至少保留一个接口');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('删除接口', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
        content: Text(
          '确定删除「${profile.name}」吗？删除后需要重新添加或导入 JSON 才能恢复。',
          style: const TextStyle(fontSize: 13, height: 1.5, color: WLColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消', style: TextStyle(color: WLColors.textSecondary, fontWeight: FontWeight.w600)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE5484D),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: const Text('删除', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final removed = await app.deleteProfile(profile.id);
    if (!mounted) return;
    setState(() {});
    _toast(removed ? '已删除接口「${profile.name}」' : '至少保留一个接口');
  }

  Future<void> _exportProfiles() async {
    final json = app.exportProfilesJson();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('导出接口 JSON', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
        content: SizedBox(
          width: double.maxFinite,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 260),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: WLColors.bgSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: WLColors.border)),
            child: SingleChildScrollView(
              child: SelectableText(
                json,
                style: const TextStyle(fontSize: 11.5, height: 1.45, fontFamily: 'monospace', color: WLColors.textPrimary),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭', style: TextStyle(color: WLColors.textSecondary, fontWeight: FontWeight.w600)),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: json));
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) _toast('已复制接口 JSON');
            },
            style: FilledButton.styleFrom(
              backgroundColor: WLColors.blue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: const Text('复制', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Future<void> _importProfiles() async {
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportProfilesDialog(),
    );
    if (raw == null || !mounted) return;
    final error = app.importProfilesJson(raw);
    if (!mounted) return;
    if (error != null) {
      _toast(error);
      return;
    }
    setState(() {});
    _toast('已导入 ${app.profiles.length} 个接口');
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('恢复默认设置', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
        content: const Text(
          '将画质偏好、剪贴板同步、静音与隐私模式恢复为默认值，不影响已添加的接口和设备。',
          style: TextStyle(fontSize: 13, height: 1.5, color: WLColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消', style: TextStyle(color: WLColors.textSecondary, fontWeight: FontWeight.w600)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: WLColors.blue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: const Text('恢复默认', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await app.resetSettings();
    if (!mounted) return;
    setState(() {});
    _toast('已恢复默认设置');
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '设置',
            style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: WLColors.textPrimary, letterSpacing: -0.3),
          ),
          const SizedBox(height: 4),
          const Text(
            '画质、隐私与接口配置，修改自动保存',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary),
          ),
          const SizedBox(height: 18),
          _card(
            icon: Icons.hub_outlined,
            title: '接口',
            subtitle: 'RustDesk 接口配置，可添加、切换、编辑或删除',
            trailing: _miniAction(icon: Icons.add_rounded, label: '添加', onTap: () => _openProfileEditor()),
            child: Column(
              children: [
                for (final profile in app.profiles) _profileTile(profile),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Expanded(
                      child: _outlineAction(icon: Icons.file_download_outlined, label: '导入 JSON', onTap: _importProfiles),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _outlineAction(icon: Icons.file_upload_outlined, label: '导出 JSON', onTap: _exportProfiles),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_isDesktopHost) ...[
            const SizedBox(height: 12),
            if (MacPermissions.supported) ...[
              _macPermissionCard(),
              const SizedBox(height: 12),
            ],
            if (AutostartService.supported) ...[
              _desktopBackgroundCard(),
              const SizedBox(height: 12),
            ],
            _card(
              icon: Icons.lock_outline_rounded,
              title: '固定连接密码',
              subtitle: _hasFixedPassword
                  ? (s.fixedPassword.isNotEmpty ? '已设置固定密码，点右侧眼睛可查看' : '已设置固定密码（旧版密码需重新输入保存一次后才会回显）')
                  : '设置后，其他设备连接本机时可使用固定密码',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                  Expanded(
                    child: TextField(
                      controller: _fixedPasswordController,
                      obscureText: !_showFixedPassword,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
                      decoration: InputDecoration(
                        hintText: _hasFixedPassword && s.fixedPassword.isEmpty ? '已设置固定密码，输入新密码可更新' : '输入固定密码（至少 6 位）',
                        prefixIcon: const Icon(Icons.key_rounded, size: 17, color: WLColors.textTertiary),
                        prefixIconConstraints: const BoxConstraints(minWidth: 38),
                        suffixIcon: IconButton(
                          tooltip: _showFixedPassword ? '隐藏' : '显示',
                          icon: Icon(_showFixedPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                              size: 17, color: WLColors.textTertiary),
                          onPressed: () => setState(() => _showFixedPassword = !_showFixedPassword),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 42,
                    child: FilledButton(
                      onPressed: _savingFixedPassword ? null : _saveFixedPassword,
                      style: FilledButton.styleFrom(
                        backgroundColor: WLColors.blue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(_savingFixedPassword ? '保存中…' : '保存', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  ),
                    ],
                  ),
                  if (_hasFixedPassword)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _clearFixedPassword,
                        icon: const Icon(Icons.delete_outline_rounded, size: 16),
                        label: const Text('清除固定密码', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _card(
            icon: Icons.hd_outlined,
            title: '画质偏好',
            subtitle: '关闭易失败的硬件编码，改用稳定的软件编码',
            child: Container(
              height: 42,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: WLColors.fill, borderRadius: BorderRadius.circular(13)),
              child: Row(
                children: [
                  for (final p in QualityPreset.values)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _update((state) => state.quality = p),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: s.quality == p ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: s.quality == p
                                ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))]
                                : null,
                          ),
                          child: Text(
                            p.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: s.quality == p ? FontWeight.w700 : FontWeight.w500,
                              color: s.quality == p ? WLColors.blue : WLColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _card(
            icon: Icons.shield_outlined,
            title: '连接与隐私',
            subtitle: '控制会话中的剪贴板、声音与隐私行为',
            child: Column(
              children: [
                _switchRow(
                  '剪贴板同步',
                  '自动同步本机与远端的文本剪贴板',
                  s.clipboardSync,
                  (v) => _update((state) => state.clipboardSync = v),
                ),
                _switchRow(
                  '连接后静音',
                  '连接建立后不播放远端声音',
                  s.mute,
                  (v) => _update((state) => state.mute = v),
                ),
                _switchRow(
                  '隐私模式',
                  '远程操作时让被控端屏幕保持黑屏',
                  s.privacy,
                  (v) => _update((state) => state.privacy = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _card(
            icon: Icons.restart_alt_rounded,
            title: '默认与关于',
            subtitle: '鲸联 WhaleLink 2.4.1 · 基于 RustDesk 定制',
            child: Column(
              children: [
                _outlineAction(
                  icon: Icons.restore_rounded,
                  label: '恢复默认设置',
                  onTap: _confirmReset,
                  fullWidth: true,
                ),
                const SizedBox(height: 8),
                _outlineAction(
                  icon: Icons.gavel_rounded,
                  label: '开源许可与版权信息',
                  onTap: _showOpenSourceNotice,
                  fullWidth: true,
                ),
                const SizedBox(height: 10),
                const Row(
                  children: [
                    WhaleLogo(size: 34),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '基于 RustDesk 定制\nCopyright © 2026 WhaleLink Contributors\nAGPL-3.0 · 开源许可',
                        style: TextStyle(fontSize: 10.5, height: 1.45, fontWeight: FontWeight.w500, color: WLColors.textTertiary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _profileTile(ServerProfile profile) {
    final active = app.activeProfileId == profile.id;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => active ? _openProfileEditor(profile) : _selectProfile(profile),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 11, 4, 11),
        decoration: BoxDecoration(
          color: active ? WLColors.blueTint.withOpacity(0.6) : WLColors.bgSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? WLColors.blue.withOpacity(0.38) : WLColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: active ? WLColors.blue : Colors.white,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: active ? WLColors.blue : WLColors.border),
              ),
              child: Icon(Icons.dns_rounded, size: 18, color: active ? Colors.white : WLColors.textTertiary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          profile.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: WLColors.textPrimary),
                        ),
                      ),
                      if (active) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: WLColors.blue, borderRadius: BorderRadius.circular(20)),
                          child: const Text('使用中', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'ID ${profile.idServer.isEmpty ? '未设置' : profile.idServer}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '中继 ${profile.relayServer.isEmpty ? '未设置' : profile.relayServer}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_horiz_rounded, size: 20, color: WLColors.textSecondary),
              padding: EdgeInsets.zero,
              tooltip: '接口操作',
              color: Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              onSelected: (action) {
                if (action == 'switch') {
                  _selectProfile(profile);
                } else if (action == 'edit') {
                  _openProfileEditor(profile);
                } else if (action == 'delete') {
                  _deleteProfile(profile);
                }
              },
              itemBuilder: (ctx) => [
                if (!active)
                  const PopupMenuItem(
                    value: 'switch',
                    height: 40,
                    child: Text('切换使用', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WLColors.textPrimary)),
                  ),
                const PopupMenuItem(
                  value: 'edit',
                  height: 40,
                  child: Text('编辑', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WLColors.textPrimary)),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  height: 40,
                  child: Text('删除', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFE5484D))),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _card({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: WLColors.border),
        boxShadow: const [BoxShadow(color: Color(0x0A1B2A4A), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 17, color: WLColors.blue),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing],
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _miniAction({required IconData icon, required String label, required VoidCallback onTap}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(10)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: WLColors.blue),
            const SizedBox(width: 3),
            Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WLColors.blue)),
          ],
        ),
      ),
    );
  }

  Widget _outlineAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool fullWidth = false,
  }) {
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 38,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: WLColors.bgSoft,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: WLColors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: WLColors.textSecondary),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WLColors.textSecondary)),
          ],
        ),
      ),
    );
    return fullWidth ? SizedBox(width: double.infinity, child: button) : button;
  }

  Widget _switchRow(String label, String hint, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: WLColors.textPrimary)),
                const SizedBox(height: 2),
                Text(hint, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Transform.scale(
            scale: 0.88,
            child: Switch(value: value, activeColor: WLColors.blue, onChanged: onChanged),
          ),
        ],
      ),
    );
  }
}

class _ProfileEditorDialog extends StatefulWidget {
  const _ProfileEditorDialog({this.original});
  final ServerProfile? original;

  @override
  State<_ProfileEditorDialog> createState() => _ProfileEditorDialogState();
}

class _ProfileEditorDialogState extends State<_ProfileEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _idServerController;
  late final TextEditingController _relayServerController;
  late final TextEditingController _apiServerController;
  late final TextEditingController _keyController;
  String? _error;

  bool get isNew => widget.original == null;

  @override
  void initState() {
    super.initState();
    final p = widget.original;
    _nameController = TextEditingController(text: p?.name ?? '');
    _idServerController = TextEditingController(text: p?.idServer ?? '');
    _relayServerController = TextEditingController(text: p?.relayServer ?? '');
    _apiServerController = TextEditingController(text: p?.apiServer ?? '');
    _keyController = TextEditingController(text: p?.key ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _idServerController.dispose();
    _relayServerController.dispose();
    _apiServerController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  void _save() {
    final idServer = _idServerController.text.trim();
    if (idServer.isEmpty) {
      setState(() => _error = '请填写 ID 服务器（host:port）');
      return;
    }
    final name = _nameController.text.trim().isEmpty ? 'RustDesk' : _nameController.text.trim();
    final profile = ServerProfile(
      id: widget.original?.id ?? '',
      name: name,
      idServer: idServer,
      relayServer: _relayServerController.text.trim(),
      apiServer: _apiServerController.text.trim(),
      key: _keyController.text.trim(),
    );
    Navigator.pop(context, profile);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 4),
      contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      title: Text(
        isNew ? '添加 RustDesk 接口' : '编辑接口',
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _settingsField(label: '接口名称', hint: '例如：家里节点 / 公司节点', controller: _nameController),
              const SizedBox(height: 10),
              _settingsField(
                label: 'ID 服务器（host:port）',
                hint: '例如 id.example.com:21116',
                controller: _idServerController,
                mono: true,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              const SizedBox(height: 10),
              _settingsField(label: '中继服务器（host:port）', hint: '例如 relay.example.com:21117', controller: _relayServerController, mono: true),
              const SizedBox(height: 10),
              _settingsField(label: 'API 服务器（可留空）', hint: 'https://api.example.com', controller: _apiServerController, mono: true),
              const SizedBox(height: 10),
              _settingsField(label: 'Key（公钥，可留空）', hint: 'RustDesk 公钥', controller: _keyController, mono: true, maxLines: 2),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFE5484D))),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消', style: TextStyle(color: WLColors.textSecondary, fontWeight: FontWeight.w600)),
        ),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(
            backgroundColor: WLColors.blue,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          ),
          child: Text(isNew ? '添加接口' : '保存修改', style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class _ImportProfilesDialog extends StatefulWidget {
  const _ImportProfilesDialog();

  @override
  State<_ImportProfilesDialog> createState() => _ImportProfilesDialogState();
}

class _ImportProfilesDialogState extends State<_ImportProfilesDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      setState(() => _error = '剪贴板为空');
      return;
    }
    _controller.text = text;
    setState(() => _error = null);
  }

  void _submit() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = '请粘贴接口 JSON');
      return;
    }
    Navigator.pop(context, raw);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 4),
      contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 4),
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      title: const Text('导入接口 JSON', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '粘贴接口数组 JSON，导入后将替换当前接口列表。',
              style: TextStyle(fontSize: 11.5, height: 1.4, color: WLColors.textTertiary),
            ),
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(minHeight: 120, maxHeight: 220),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: WLColors.field, borderRadius: BorderRadius.circular(12), border: Border.all(color: WLColors.border)),
              child: TextField(
                controller: _controller,
                maxLines: null,
                minLines: 5,
                style: const TextStyle(fontSize: 11.5, height: 1.4, fontFamily: 'monospace', color: WLColors.textPrimary),
                decoration: const InputDecoration(
                  hintText: '[{"id":"...","name":"RustDesk","idServer":"host:port","relayServer":"host:port"}]',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFE5484D))),
            ],
            const SizedBox(height: 8),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _paste,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.content_paste_rounded, size: 14, color: WLColors.blue),
                  SizedBox(width: 4),
                  Text('从剪贴板粘贴', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WLColors.blue)),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消', style: TextStyle(color: WLColors.textSecondary, fontWeight: FontWeight.w600)),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: WLColors.blue,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          ),
          child: const Text('导入', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

Widget _settingsField({
  required String label,
  required String hint,
  required TextEditingController controller,
  bool mono = false,
  int maxLines = 1,
  ValueChanged<String>? onChanged,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WLColors.textSecondary)),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        maxLines: maxLines,
        onChanged: onChanged,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          fontFamily: mono ? 'monospace' : null,
          color: WLColors.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: hint,
          fillColor: WLColors.field,
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: WLColors.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: WLColors.blue, width: 1.3)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        ),
      ),
    ],
  );
}
