// ignore_for_file: deprecated_member_use, prefer_const_constructors
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, exit;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'engine/engine.dart';
import 'session_page.dart';
import 'settings_page.dart';
import 'device_detail_page.dart';
import 'theme.dart';
import 'whale_logo.dart';
import 'lan_discovery_card.dart';

void main(List<String> args) {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(['RustDesk', 'WhaleLink'], '鲸联 WhaleLink 基于 RustDesk 定制。\nRustDesk Copyright © RustDesk Contributors (https://rustdesk.com)\nLicensed under the GNU Affero General Public License v3.0 (AGPL-3.0).\nhttps://github.com/rustdesk/rustdesk');
  });
  // 内嵌 server 会为连接管理拉起 `WhaleLink --cm` 辅助进程；
  // 当前 Flutter 壳不承载 CM，直接退出，避免它再启动一套引擎/覆盖日志。
  if (!kIsWeb && (args.contains('--cm') || Platform.executableArguments.contains('--cm'))) {
    exit(0);
  }
  // RustDesk 硬编检测会以 --check-hwcodec-config 拉起自身；这是 Rust 侧探测进程，不是 Flutter UI，
  // 必须直接退出，否则会再启动一套引擎/Flutter 造成端口冲突、CPU 100% 卡死。
  if (!kIsWeb && (args.contains('--check-hwcodec-config') || Platform.executableArguments.contains('--check-hwcodec-config'))) {
    exit(0);
  }
  runApp(const WhaleLinkApp());
}

class WhaleLinkApp extends StatefulWidget {
  const WhaleLinkApp({
    super.key,
    this.forceMobile,
    this.enablePersistence = true,
    this.enableEngine = true,
  });

  /// 测试用：强制桌面/移动套件；正式运行时按平台自动判断。
  final bool? forceMobile;

  /// 测试用：关闭本地持久化，避免读写真实用户配置。
  final bool enablePersistence;

  /// 测试用：关闭原生引擎初始化。
  final bool enableEngine;

  @override
  State<WhaleLinkApp> createState() => _WhaleLinkAppState();
}

class _WhaleLinkAppState extends State<WhaleLinkApp> {
  late final AppState state;

  @override
  void initState() {
    super.initState();
    state = AppState(persistenceEnabled: widget.enablePersistence);
    if (widget.enablePersistence) {
      state.load();
    }
    if (widget.enableEngine) {
      state.engine.initialize();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = widget.forceMobile ??
        (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
    return MaterialApp(
      title: '鲸联 WhaleLink',
      debugShowCheckedModeBanner: false,
      theme: whaleLinkTheme(),
      home: isMobile ? MobileShell(state: state) : DesktopShell(state: state),
    );
  }
}

/// macOS + Windows 共用一套桌面 UI。

/// 从设备详情直接发起连接并进入会话页（本地设备，不走账号/云同步）。
Future<void> launchSavedDeviceSession(
  BuildContext context,
  AppState state,
  String code,
  LaunchKind kind,
  bool watchOnly,
  String password,
) async {
  state.quickCode = code;
  state.quickPassword = password;
  state.quickKind = kind;
  state.quickWatchOnly = watchOnly;
  if (password.isNotEmpty) await state.rememberPassword(code, password);
  var recentName = code;
  for (final d in state.devices) {
    if (d.code == code) { recentName = d.name; break; }
  }
  await state.addRecentConnection(code, name: recentName, kind: kind);
  final request = EngineConnectRequest(
    code: code,
    kind: kind,
    profile: state.activeProfile,
    password: password,
    watchOnly: watchOnly,
    forceRelay: state.forceRelay,
    options: state.settings.toEngineOptions(),
  );
  final result = await state.engine.connect(request);
  if (!context.mounted) return;
  if (result.success) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionPage(
          engine: state.engine,
          peerId: code,
          kind: kind,
          watchOnly: watchOnly,
        ),
      ),
    );
  } else {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(result.message), behavior: SnackBarBehavior.floating),
    );
  }
}


class _BeingControlledBanner extends StatefulWidget {
  const _BeingControlledBanner({required this.state});
  final AppState state;

  @override
  State<_BeingControlledBanner> createState() => _BeingControlledBannerState();
}

class _BeingControlledBannerState extends State<_BeingControlledBanner> {
  int _count = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    var count = 0;
    try {
      final raw = await widget.state.engine.getControllingClients();
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final e in decoded) {
          if (e is Map && e['disconnected'] != true) count++;
        }
      }
    } catch (_) {}
    if (mounted && count != _count) setState(() => _count = count);
  }

  @override
  Widget build(BuildContext context) {
    if (_count <= 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(color: const Color(0xFFE8F3FF), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          const Icon(Icons.cast_connected_rounded, size: 18, color: WLColors.blue),
          const SizedBox(width: 8),
          const Text('被控中', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WLColors.blue)),
          const SizedBox(width: 10),
          Text('当前有 $_count 台设备正在控制此电脑', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: WLColors.textSecondary)),
        ],
      ),
    );
  }
}

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key, required this.state});
  final AppState state;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  int index = 0;

  AppState get state => widget.state;

  void _goConnect() => setState(() => index = 0);

  void _connectDevice(RemoteDevice device) {
    state.quickCode = device.code;
    state.quickPassword = state.passwordFor(device.code);
    setState(() => index = 0);
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (index) {
      case 1:
        body = _MobileDevicesPage(
          state: state,
          desktop: true,
          onGoConnect: _goConnect,
          onAddDevice: () async {
            final device = await showDialog<RemoteDevice>(
              context: context,
              builder: (_) => const _AddDeviceDialog(initialCode: ''),
            );
            if (device == null) return;
            await state.addDevice(device);
            if (mounted) setState(() {});
          },
          onConnectDevice: _connectDevice,
          onDeleteDevice: (device) {
            state.removeDevice(device.code);
            setState(() {});
          },
        );
        break;
      case 2:
        body = _DesktopRecentPage(
          state: state,
          onGoConnect: _goConnect,
          onConnectDevice: _connectDevice,
        );
        break;
      case 3:
        body = SettingsPage(state: state);
        break;
      default:
        body = HomePage(state: state, mobile: false, onOpenDevices: () => setState(() => index = 1));
    }
    return Scaffold(
      backgroundColor: Colors.white,
      body: Row(
        children: [
          SizedBox(
            width: 204,
            child: _Sidebar(
              state: state,
              index: index,
              onSelect: (i) => setState(() => index = i),
            ),
          ),
          Container(width: 1, color: WLColors.stroke),
          Expanded(child: Column(children: [_BeingControlledBanner(state: state), Expanded(child: body)])),
        ],
      ),
    );
  }
}

/// Android + iOS 共用一套移动 UI。
class MobileShell extends StatefulWidget {
  const MobileShell({super.key, required this.state});
  final AppState state;

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  int index = 1; // 默认打开「远程连接」

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: index,
            children: [
              _MobileDevicesPage(
                state: widget.state,
                onGoConnect: () => setState(() => index = 1),
                onAddDevice: () async {
                  final device = await showDialog<RemoteDevice>(
                    context: context,
                    builder: (_) => const _AddDeviceDialog(initialCode: ''),
                  );
                  if (device == null) return;
                  await widget.state.addDevice(device);
                  if (mounted) setState(() {});
                },
                onConnectDevice: (device) {
                  widget.state.quickCode = device.code;
                  setState(() => index = 1);
                },
                onDeleteDevice: (device) {
                  widget.state.removeDevice(device.code);
                  setState(() {});
                },
              ),
              HomePage(
                state: widget.state,
                mobile: true,
                onOpenDevices: () => setState(() => index = 0),
              ),
              SettingsPage(state: widget.state),
            ],
          ),
        ),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }

  Widget _bottomBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: WLColors.border, width: 1)),
        boxShadow: [BoxShadow(color: Color(0x08000000), blurRadius: 16, offset: Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              _navItem(0, Icons.devices_outlined, Icons.devices_rounded, '设备列表'),
              _navItem(1, Icons.swap_horiz_rounded, Icons.swap_horiz_rounded, '远程连接'),
              _navItem(2, Icons.person_outline_rounded, Icons.person_rounded, '我的'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, IconData selectedIcon, String label) {
    final selected = index == i;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => index = i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 52,
              height: 30,
              decoration: BoxDecoration(
                color: selected ? WLColors.blueTint : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(selected ? selectedIcon : icon, size: 21, color: selected ? WLColors.blue : WLColors.textTertiary),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? WLColors.blue : WLColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileDevicesPage extends StatelessWidget {
  const _MobileDevicesPage({
    required this.state,
    required this.onGoConnect,
    required this.onAddDevice,
    required this.onConnectDevice,
    required this.onDeleteDevice,
    this.desktop = false,
  });
  final AppState state;
  final VoidCallback onGoConnect;
  final VoidCallback onAddDevice;
  final ValueChanged<RemoteDevice> onConnectDevice;
  final ValueChanged<RemoteDevice> onDeleteDevice;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final devices = state.devices;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(desktop ? '设备' : '可控设备', style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: WLColors.textPrimary, letterSpacing: -0.3)),
                  const SizedBox(height: 4),
                  Text(desktop ? '管理常用设备，点击即可连接' : '仅作为控制端 · 不提供本机被控码', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
                ],
              ),
            ),
            if (devices.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(20)),
                child: Text('${devices.length} 台', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: WLColors.blue)),
              ),
            const SizedBox(width: 6),
            SizedBox(
              height: 34,
              child: OutlinedButton.icon(
                onPressed: onAddDevice,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('添加设备', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: WLColors.blue,
                  side: BorderSide(color: WLColors.blue.withOpacity(0.35)),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LanDiscoveryCard(state: state),
        const SizedBox(height: 16),
        if (devices.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
            decoration: BoxDecoration(
              color: WLColors.bgSoft,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: WLColors.border),
            ),
            child: Column(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(20)),
                  child: const Icon(Icons.devices_other_rounded, size: 30, color: WLColors.blue),
                ),
                const SizedBox(height: 14),
                const Text('暂无设备', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
                const SizedBox(height: 6),
                const Text(
                  '输入远程设备代码发起远控，常用设备会自动保存在这里',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, height: 1.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: onGoConnect,
                    icon: const Icon(Icons.add_link_rounded, size: 18),
                    label: const Text('去连接设备', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    style: FilledButton.styleFrom(
                      backgroundColor: WLColors.blue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ...devices.map(
            (d) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DeviceDetailPage(
                    state: state,
                    device: d,
                    onChanged: () {},
                    onDeleted: () => onDeleteDevice(d),
                    onLaunch: (kind, watchOnly, password) => launchSavedDeviceSession(context, state, d.code, kind, watchOnly, password),
                  ),
                ),
              ),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: WLColors.border),
                  boxShadow: const [BoxShadow(color: Color(0x0A1B2A4A), blurRadius: 14, offset: Offset(0, 4))],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.desktop_windows_rounded, size: 19, color: WLColors.blue),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: WLColors.textPrimary)),
                          const SizedBox(height: 2),
                          Text(d.code, style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: WLColors.textTertiary)),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => onDeleteDevice(d),
                      tooltip: '删除设备',
                      icon: const Icon(Icons.delete_outline_rounded, size: 19, color: WLColors.textTertiary),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 20, color: WLColors.textTertiary),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DesktopRecentPage extends StatefulWidget {
  const _DesktopRecentPage({
    required this.state,
    required this.onGoConnect,
    required this.onConnectDevice,
  });
  final AppState state;
  final VoidCallback onGoConnect;
  final ValueChanged<RemoteDevice> onConnectDevice;

  @override
  State<_DesktopRecentPage> createState() => _DesktopRecentPageState();
}

class _DesktopRecentPageState extends State<_DesktopRecentPage> {
  AppState get state => widget.state;

  String _fmtTime(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _open(Map<String, dynamic> entry) async {
    final code = (entry['code'] ?? '').toString().trim();
    if (code.isEmpty) return;
    final kindName = (entry['kind'] ?? 'desktop').toString();
    final kind = LaunchKind.values.firstWhere((k) => k.name == kindName, orElse: () => LaunchKind.desktop);
    var pwd = state.passwordFor(code);
    if (pwd.isEmpty) {
      final controller = TextEditingController();
      final result = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('输入连接密码'),
          content: TextField(
            controller: controller,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(hintText: '连接密码（可留空）'),
            onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('连接')),
          ],
        ),
      );
      controller.dispose();
      if (result == null || !mounted) return;
      pwd = result;
    }
    if (!mounted) return;
    await launchSavedDeviceSession(context, state, code, kind, false, pwd);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final entries = state.recentConnections;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
      children: [
        const Text('最近', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
        const SizedBox(height: 4),
        const Text('最近连接过的设备（含单次连接），点击即可重新连接', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
        const SizedBox(height: 18),
        if (entries.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
            decoration: BoxDecoration(
              color: WLColors.bgSoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: WLColors.border),
            ),
            child: Column(
              children: [
                const Icon(Icons.history_rounded, size: 34, color: WLColors.textTertiary),
                const SizedBox(height: 10),
                const Text('暂无最近连接', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: WLColors.textPrimary)),
                const SizedBox(height: 14),
                SizedBox(
                  height: 38,
                  child: FilledButton(
                    onPressed: widget.onGoConnect,
                    style: FilledButton.styleFrom(
                      backgroundColor: WLColors.blue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    ),
                    child: const Text('去连接', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          )
        else
          ...entries.map((e) {
            final code = (e['code'] ?? '').toString();
            final name = (e['name'] ?? code).toString();
            final kindName = (e['kind'] ?? 'desktop').toString();
            final icon = kindName == 'file'
                ? Icons.folder_outlined
                : kindName == 'terminal'
                    ? Icons.terminal_rounded
                    : kindName == 'portForward'
                        ? Icons.language_rounded
                        : Icons.desktop_windows_rounded;
            final time = int.tryParse((e['time'] ?? '').toString()) ?? 0;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(e),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: WLColors.bgSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(11)),
                      child: Icon(icon, size: 18, color: WLColors.blue),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WLColors.textPrimary)),
                          const SizedBox(height: 2),
                          Text('$code${time > 0 ? ' · ${_fmtTime(time)}' : ''}', style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: WLColors.textTertiary)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '删除记录',
                      onPressed: () async {
                        await state.removeRecentConnection(code);
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18, color: WLColors.textTertiary),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 20, color: WLColors.textTertiary),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.state, required this.index, required this.onSelect});
  final AppState state;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 24, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: const [
                  WhaleLogo(size: 40),
                  SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('鲸联', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
                      Text('WhaleLink', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: WLColors.textTertiary)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            _navItem(0, Icons.home_outlined, '首页'),
            const SizedBox(height: 4),
            _navItem(1, Icons.desktop_windows_outlined, '设备'),
            const SizedBox(height: 4),
            _navItem(2, Icons.history_rounded, '最近'),
            const SizedBox(height: 4),
            _navItem(3, Icons.settings_outlined, '设置'),
            const Spacer(),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text('基于 RustDesk 定制\n© 2026 WhaleLink Contributors · AGPL-3.0', style: TextStyle(fontSize: 9.5, height: 1.45, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
            ),
            AnimatedBuilder(
              animation: state.engine,
              builder: (context, _) {
                final e = state.engine;
                final ok = e.initialized;
                final failed = e.error != null;
                final label = ok
                    ? '引擎就绪 · v${e.version}'
                    : failed
                        ? '引擎异常'
                        : (e.status.isNotEmpty ? e.status : '初始化中');
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: ok
                              ? WLColors.green
                              : failed
                                  ? const Color(0xFFE5484D)
                                  : WLColors.textTertiary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WLColors.textTertiary),
                        ),
                      ),
                      const Icon(Icons.signal_cellular_alt_rounded, size: 14, color: Color(0xFF21C7A8)),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, String label) {
    final selected = index == i;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelect(i),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? WLColors.blue : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: selected ? Colors.white : WLColors.textSecondary),
              const SizedBox(width: 9),
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? Colors.white : WLColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 桌面/移动共用的首页内容。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.state, required this.mobile, this.onOpenDevices});
  final AppState state;
  final bool mobile;
  final VoidCallback? onOpenDevices;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final TextEditingController _codeController = TextEditingController(text: widget.state.quickCode);
  late final TextEditingController _passwordController = TextEditingController(
    text: widget.state.quickPassword.isNotEmpty ? widget.state.quickPassword : widget.state.passwordFor(widget.state.quickCode),
  );
  bool _showAdvanced = false;
  bool _showLocalPassword = false;
  bool _loadingLocalPassword = false;
  String _localPassword = '';

  @override
  void initState() {
    super.initState();
    widget.state.engine.addListener(_onEngineChanged);
  }

  void _onEngineChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final code = widget.state.quickCode;
    if (code.isNotEmpty && code != _codeController.text) {
      _codeController.text = code;
    }
  }

  @override
  void dispose() {
    widget.state.engine.removeListener(_onEngineChanged);
    _codeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  AppState get state => widget.state;
  bool get canConnect => _codeController.text.trim().isNotEmpty;

  String get _realLocalId => state.engine.localId.isNotEmpty ? state.engine.localId : state.localId;

  Future<void> _toggleLocalPassword() async {
    if (_showLocalPassword) {
      setState(() => _showLocalPassword = false);
      return;
    }
    setState(() {
      _showLocalPassword = true;
      _loadingLocalPassword = true;
    });
    final pwd = await state.engine.getTemporaryPassword();
    if (!mounted) return;
    setState(() {
      _localPassword = pwd;
      _loadingLocalPassword = false;
    });
    if (pwd.isEmpty) _toast('暂时无法获取密码，请稍后重试');
  }

  Future<void> _refreshLocalPassword() async {
    setState(() => _loadingLocalPassword = true);
    await state.engine.refreshTemporaryPassword();
    final pwd = await state.engine.getTemporaryPassword();
    if (!mounted) return;
    setState(() {
      _localPassword = pwd;
      _loadingLocalPassword = false;
      _showLocalPassword = true;
    });
    _toast(pwd.isEmpty ? '临时密码刷新失败' : '临时密码已刷新');
  }

  Future<void> _copyLocalId() async {
    final id = _realLocalId;
    if (id.isEmpty) {
      _toast('设备代码尚未就绪');
      return;
    }
    await Clipboard.setData(ClipboardData(text: id));
    if (mounted) _toast('已复制设备代码');
  }

  Future<void> _showLocalQr() async {
    final id = _realLocalId;
    if (id.isEmpty) {
      _toast('设备代码尚未就绪');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('本机设备代码', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_2_rounded, size: 110, color: WLColors.textPrimary),
            const SizedBox(height: 10),
            SelectableText(
              _formattedId(id),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: WLColors.textPrimary, letterSpacing: 1),
            ),
            const SizedBox(height: 8),
            const Text('在另一台设备的鲸联中输入此代码即可连接本机',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.5, color: WLColors.textTertiary)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: id));
              Navigator.pop(ctx);
              _toast('已复制设备代码');
            },
            child: const Text('复制代码', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  bool get _engineReady => state.engine.initialized;
  bool get _engineFailed => state.engine.error != null;

  String get _engineLabel {
    final e = state.engine;
    if (e.initialized) return '引擎就绪';
    if (e.error != null) return '引擎异常';
    if (e.status.isNotEmpty) return e.status;
    return '初始化中';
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

  @override
  Widget build(BuildContext context) {
    if (widget.mobile) return _buildMobile();
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(),
              if (_engineFailed) ...[
                const SizedBox(height: 10),
                _engineErrorBanner(),
              ],
              const SizedBox(height: 14),
              _localPanel(),
              const SizedBox(height: 16),
              _connectSection(),
              const SizedBox(height: 16),
              _favoritesCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobile() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _mobileHeader(),
          if (_engineFailed) ...[
            const SizedBox(height: 10),
            _engineErrorBanner(),
          ],
          const SizedBox(height: 18),
          _mobileConnectCard(),
          const SizedBox(height: 16),
          _mobileFavoritesCard(),
        ],
      ),
    );
  }

  Widget _mobileHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Expanded(
          child: Text(
            '远程连接',
            style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: WLColors.textPrimary, letterSpacing: -0.3),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _engineReady
                ? const Color(0xFFEAF8F0)
                : _engineFailed
                    ? const Color(0xFFFDECEC)
                    : WLColors.fill,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _engineReady
                      ? WLColors.green
                      : _engineFailed
                          ? const Color(0xFFE5484D)
                          : WLColors.textTertiary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                _engineLabel,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: _engineReady
                      ? const Color(0xFF1B9C62)
                      : _engineFailed
                          ? const Color(0xFFC93B40)
                          : WLColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _mobileConnectCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: WLColors.border),
        boxShadow: const [BoxShadow(color: Color(0x0D1B2A4A), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Text('远程控制设备', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
              Spacer(),
              Icon(Icons.lock_rounded, size: 12, color: WLColors.green),
              SizedBox(width: 3),
              Text('端到端加密', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: WLColors.textTertiary)),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: TextField(
              controller: _codeController,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.go,
              onSubmitted: (_) {
                if (canConnect) _connectMobile();
              },
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
              decoration: InputDecoration(
                hintText: '输入设备代码 / IP（如 192.168.1.10:21118）',
                fillColor: WLColors.field,
                prefixIcon: const Icon(Icons.desktop_windows_outlined, size: 18, color: WLColors.textTertiary),
                prefixIconConstraints: const BoxConstraints(minWidth: 42),
                suffixIcon: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _onCodeSuffixTap,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12, left: 8, top: 12, bottom: 12),
                    child: Icon(
                      _codeController.text.isEmpty ? Icons.content_paste_rounded : Icons.cancel_rounded,
                      size: 18,
                      color: WLColors.textTertiary,
                    ),
                  ),
                ),
                suffixIconConstraints: const BoxConstraints(minWidth: 38),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: WLColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: WLColors.blue, width: 1.4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _mobileConnectButton(),
          const SizedBox(height: 20),
          const Divider(height: 1, color: WLColors.border),
          const SizedBox(height: 16),
          const Text('连接方式', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WLColors.textSecondary)),
          const SizedBox(height: 10),
          _mobileModeSelector(),
        ],
      ),
    );
  }

  Widget _mobileConnectButton() {
    final enabled = canConnect;
    return Container(
      height: 50,
      decoration: BoxDecoration(
        gradient: enabled ? const LinearGradient(colors: [WLColors.blue, WLColors.blueLight]) : null,
        color: enabled ? null : WLColors.blue.withOpacity(0.35),
        borderRadius: BorderRadius.circular(14),
        boxShadow: enabled ? [BoxShadow(color: WLColors.blue.withOpacity(0.28), blurRadius: 14, offset: const Offset(0, 6))] : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? _connectMobile : null,
          child: const Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('连接', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 1)),
                SizedBox(width: 4),
                Icon(Icons.arrow_forward_rounded, size: 17, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mobileModeSelector() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _mobileModeChip(LaunchKind.desktop, '远程控制', Icons.play_circle_outline_rounded),
        _mobileModeChip(LaunchKind.file, '文件传输', Icons.folder_outlined),
        _mobileModeChip(LaunchKind.terminal, '终端', Icons.terminal_rounded),
        _mobileModeChip(LaunchKind.portForward, '端口转发', Icons.language_rounded),
        _mobileWatchChip(),
      ],
    );
  }

  Widget _mobileModeChip(LaunchKind kind, String label, IconData icon) {
    final selected = state.quickKind == kind && !(kind == LaunchKind.desktop && state.quickWatchOnly);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        state.quickKind = kind;
        if (kind != LaunchKind.desktop) state.quickWatchOnly = false;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        decoration: BoxDecoration(
          color: selected ? WLColors.blueTint : WLColors.fill,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: selected ? WLColors.blue.withOpacity(0.55) : Colors.transparent, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: selected ? WLColors.blue : WLColors.textTertiary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? WLColors.blue : WLColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileWatchChip() {
    final selected = state.quickWatchOnly;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        state.quickWatchOnly = !selected;
        if (state.quickWatchOnly) state.quickKind = LaunchKind.desktop;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        decoration: BoxDecoration(
          color: selected ? WLColors.blueTint : WLColors.fill,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: selected ? WLColors.blue.withOpacity(0.55) : Colors.transparent, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.visibility_outlined, size: 16, color: selected ? WLColors.blue : WLColors.textTertiary),
            const SizedBox(width: 6),
            Text(
              '观看模式',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? WLColors.blue : WLColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileFavoritesCard() {
    final favs = state.favorites;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: WLColors.border),
        boxShadow: const [BoxShadow(color: Color(0x0A1B2A4A), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('常用设备', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
              if (favs.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(10)),
                  child: Text('${favs.length}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: WLColors.blue)),
                ),
              ],
              const Spacer(),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _showAddDeviceDialog,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text('＋ 添加', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WLColors.blue)),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onOpenDevices,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('全部设备', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WLColors.textSecondary)),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, size: 18, color: WLColors.textTertiary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (favs.isEmpty) _mobileEmptyFavorites() else ...favs.map(_mobileDeviceTile),
        ],
      ),
    );
  }

  Widget _mobileEmptyFavorites() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      decoration: BoxDecoration(color: WLColors.bgSoft, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(15)),
            child: const Icon(Icons.add_rounded, size: 24, color: WLColors.blue),
          ),
          const SizedBox(height: 10),
          const Text('暂无常用设备', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WLColors.textPrimary)),
          const SizedBox(height: 4),
          const Text(
            '添加后可在首页一键发起远程连接',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 36,
            child: OutlinedButton(
              onPressed: _showAddDeviceDialog,
              style: OutlinedButton.styleFrom(
                foregroundColor: WLColors.blue,
                side: BorderSide(color: WLColors.blue.withOpacity(0.35)),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              child: const Text('添加设备'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mobileDeviceTile(RemoteDevice d) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: WLColors.bgSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(11)),
            child: const Icon(Icons.desktop_windows_rounded, size: 18, color: WLColors.blue),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WLColors.textPrimary)),
                const SizedBox(height: 2),
                Text(d.code, style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: WLColors.textTertiary)),
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _connectWithCode(d.code),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: WLColors.blue, borderRadius: BorderRadius.circular(10)),
              child: const Text('连接', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.mobile ? '远程连接' : '远程控制', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
              const SizedBox(height: 3),
              Text(widget.mobile ? '连接其他设备，安卓端仅作为控制端' : '管理本机，或连接另一台设备',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
            ],
          ),
        ),
        if (!widget.mobile) Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _engineReady
                ? const Color(0xFFEAF8F0)
                : _engineFailed
                    ? const Color(0xFFFDECEC)
                    : WLColors.fill,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _engineReady
                      ? WLColors.green
                      : _engineFailed
                          ? const Color(0xFFE5484D)
                          : WLColors.textTertiary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                _engineReady ? '$_engineLabel · v${state.engine.version}' : _engineLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: _engineReady
                      ? const Color(0xFF1B9C62)
                      : _engineFailed
                          ? const Color(0xFFC93B40)
                          : WLColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _engineErrorBanner() {
    final err = state.engine.error ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF5C2C2)),
      ),
      child: Text(
        '引擎错误：$err',
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11, height: 1.4, color: Color(0xFF9F2D33)),
      ),
    );
  }

  Widget _localPanel() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7FA),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: WLColors.stroke),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < 440;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _codeBlock(),
                const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: WLColors.stroke)),
                _passwordBlock(),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: _codeBlock()),
              Container(width: 1, height: 48, margin: const EdgeInsets.symmetric(horizontal: 16), color: WLColors.stroke),
              SizedBox(width: 200, child: _passwordBlock()),
            ],
          );
        },
      ),
    );
  }

  Widget _codeBlock() {
    final realName = state.engine.localName.isNotEmpty ? state.engine.localName : state.localName;
    final realId = state.engine.localId.isNotEmpty ? state.engine.localId : state.localId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('设备代码', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WLColors.textSecondary)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(realName.isEmpty ? '本机' : realName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(realId.isEmpty ? '获取中…' : _formattedId(realId),
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: WLColors.textPrimary, letterSpacing: 0.2)),
              ),
            ),
            const SizedBox(width: 8),
            _circleIcon(Icons.copy_rounded, onTap: _copyLocalId, tooltip: '复制设备代码'),
            const SizedBox(width: 6),
            _circleIcon(Icons.qr_code_rounded, onTap: _showLocalQr, tooltip: '查看设备代码'),
          ],
        ),
      ],
    );
  }

  Widget _passwordBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Text('连接密码', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WLColors.textSecondary)),
            SizedBox(width: 6),
            Icon(Icons.shield_outlined, size: 12, color: WLColors.blue),
            Spacer(),
            Text('临时密码', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _showLocalPassword ? (_loadingLocalPassword ? '获取中…' : (_localPassword.isEmpty ? '••••••••' : _localPassword)) : '••••••••',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: WLColors.textPrimary, letterSpacing: 1.4),
                ),
              ),
            ),
            _circleIcon(
              _showLocalPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              onTap: _toggleLocalPassword,
              tooltip: _showLocalPassword ? '隐藏密码' : '查看密码',
            ),
            const SizedBox(width: 6),
            _circleIcon(Icons.refresh_rounded, onTap: _refreshLocalPassword, tooltip: '刷新临时密码'),
          ],
        ),
        const SizedBox(height: 6),
        const Text('由 RustDesk 管理 · 点击眼睛查看',
            overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
      ],
    );
  }

  Widget _circleIcon(IconData icon, {VoidCallback? onTap, String? tooltip}) {
    final circle = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: WLColors.stroke)),
      child: Icon(icon, size: 14, color: WLColors.textSecondary),
    );
    if (onTap == null) return circle;
    return Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: MouseRegion(cursor: SystemMouseCursors.click, child: circle),
      ),
    );
  }

  String _formattedId(String id) {
    if (id.length <= 3 || !RegExp(r'^\d+$').hasMatch(id)) return id;
    final buffer = StringBuffer();
    for (var i = 0; i < id.length; i++) {
      if (i > 0 && i % 3 == 0) buffer.write(' ');
      buffer.write(id[i]);
    }
    return buffer.toString();
  }

  Widget _connectSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: const [
            Text('远程控制设备', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_rounded, size: 12, color: WLColors.green),
                SizedBox(width: 4),
                Text('已准备好连接（端到端加密已启用）',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _codeController,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: '请输入远程设备代码 / 设备别名',
                    prefixIcon: const Icon(Icons.desktop_windows_outlined, size: 16, color: WLColors.textTertiary),
                    prefixIconConstraints: const BoxConstraints(minWidth: 38),
                    suffixIcon: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _onCodeSuffixTap,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 10, left: 6, top: 10, bottom: 10),
                        child: Icon(_codeController.text.isEmpty ? Icons.content_paste_rounded : Icons.cancel_rounded,
                            size: 16, color: WLColors.textTertiary),
                      ),
                    ),
                    suffixIconConstraints: const BoxConstraints(minWidth: 36),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: widget.mobile ? 96 : 104,
              height: 40,
              child: ElevatedButton(
                onPressed: canConnect ? _connect : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: WLColors.blue,
                  disabledBackgroundColor: WLColors.blue.withOpacity(0.42),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('连接', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          runSpacing: 8,
          children: [
            _modeChip(LaunchKind.desktop, '远程控制', Icons.play_circle_outline_rounded),
            _modeChip(LaunchKind.file, '文件传输', Icons.folder_outlined),
            _modeChip(LaunchKind.terminal, '终端', Icons.terminal_rounded),
            _modeChip(LaunchKind.portForward, '端口转发', Icons.language_rounded),
            _watchChip(),
            _advancedButton(),
          ],
        ),
        if (_showAdvanced) ...[
          const SizedBox(height: 8),
          Flex(
            direction: widget.mobile ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: widget.mobile ? 0 : 1,
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _passwordController,
                    obscureText: true,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
                    decoration: const InputDecoration(
                      hintText: '连接密码 / 临时验证码（可选，不保存）',
                      prefixIcon: Icon(Icons.lock_rounded, size: 14, color: WLColors.textTertiary),
                      prefixIconConstraints: BoxConstraints(minWidth: 34),
                    ),
                  ),
                ),
              ),
              if (!widget.mobile) const SizedBox(width: 10),
              if (widget.mobile) const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => state.forceRelay = !state.forceRelay),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: WLColors.field,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: WLColors.stroke),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(state.forceRelay ? Icons.check_circle_rounded : Icons.circle_outlined, size: 12, color: state.forceRelay ? WLColors.blue : WLColors.textTertiary),
                      const SizedBox(width: 4),
                      Text('强制中继', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: state.forceRelay ? WLColors.blue : WLColors.textTertiary)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _modeChip(LaunchKind kind, String label, IconData icon) {
    final selected = state.quickKind == kind;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() {
        state.quickKind = kind;
        if (kind != LaunchKind.desktop) state.quickWatchOnly = false;
      }),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, size: 12, color: selected ? WLColors.blue : WLColors.textTertiary),
          const SizedBox(width: 4),
          Icon(icon, size: 11, color: selected ? WLColors.blue : WLColors.textTertiary),
          const SizedBox(width: 3),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? WLColors.blue : WLColors.textTertiary)),
        ],
      ),
    );
  }

  Widget _watchChip() {
    final selected = state.quickWatchOnly;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() {
        state.quickWatchOnly = !selected;
        if (state.quickWatchOnly) state.quickKind = LaunchKind.desktop;
      }),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, size: 12, color: selected ? WLColors.blue : WLColors.textTertiary),
          const SizedBox(width: 4),
          Icon(Icons.visibility_outlined, size: 11, color: selected ? WLColors.blue : WLColors.textTertiary),
          const SizedBox(width: 3),
          Text('观看模式', style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? WLColors.blue : WLColors.textTertiary)),
        ],
      ),
    );
  }

  Widget _advancedButton() {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _showAdvanced = !_showAdvanced),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.tune_rounded, size: 11, color: _showAdvanced ? WLColors.blue : WLColors.textTertiary),
          const SizedBox(width: 4),
          Text(_showAdvanced ? '收起选项' : '密码 / 高级',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _showAdvanced ? WLColors.blue : WLColors.textTertiary)),
        ],
      ),
    );
  }

  Future<void> _onCodeSuffixTap() async {
    if (_codeController.text.isNotEmpty) {
      _codeController.clear();
      _passwordController.clear();
      state.quickCode = '';
      state.quickPassword = '';
      setState(() {});
      return;
    }
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      _toast('剪贴板为空');
      return;
    }
    _codeController.text = text;
    setState(() {});
  }

  void _connectWithCode(String code) {
    _codeController.text = code;
    state.quickCode = code;
    setState(() {});
    _connectMobile();
  }

  Future<void> _showAddDeviceDialog() async {
    final device = await showDialog<RemoteDevice>(
      context: context,
      builder: (_) => _AddDeviceDialog(initialCode: _codeController.text.trim()),
    );
    if (device == null || !mounted) return;
    await state.addDevice(device);
    if (!mounted) return;
    setState(() {});
    _toast('已添加常用设备');
  }

  void _connect() {
    final code = _codeController.text.trim();
    if (code.isEmpty) return;
    var password = _passwordController.text;
    if (password.isEmpty) {
      password = state.passwordFor(code);
      if (password.isNotEmpty) _passwordController.text = password;
    }
    _startConnect(code, password);
  }

  Future<void> _connectMobile() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) return;
    final password = await showDialog<String>(
      context: context,
      builder: (_) => _ConnectPasswordDialog(code: code, initialPassword: state.passwordFor(code)),
    );
    if (password == null || !mounted) return;
    await _startConnect(code, password);
  }

  Future<void> _startConnect(String code, String password) async {
    state.quickCode = code;
    state.quickPassword = password;
    if (password.isNotEmpty) {
      await state.rememberPassword(code, password);
    }
    var recentName = code;
    for (final d in state.devices) {
      if (d.code == code) { recentName = d.name; break; }
    }
    await state.addRecentConnection(code, name: recentName, kind: state.quickKind);
    final request = EngineConnectRequest(
      code: code,
      kind: state.quickKind,
      profile: state.activeProfile,
      password: password,
      watchOnly: state.quickWatchOnly,
      forceRelay: state.forceRelay,
      options: state.settings.toEngineOptions(),
    );
    final result = await state.engine.connect(request);
    if (!mounted) return;
    if (result.success) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SessionPage(
            engine: state.engine,
            peerId: code,
            kind: state.quickKind,
            watchOnly: state.quickWatchOnly,
          ),
        ),
      );
      if (mounted) setState(() {});
    } else {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(result.message), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Widget _favoritesCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('常用设备', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
              const Spacer(),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _showAddDeviceDialog,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Text('＋ 添加', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WLColors.blue)),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onOpenDevices,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text('全部设备  ›', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WLColors.textSecondary)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (state.favorites.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: WLColors.fill, borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: WLColors.blue.withOpacity(0.10), borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.add_rounded, size: 18, color: WLColors.blue),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('暂无常用设备，添加后在首页一键连接',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _showAddDeviceDialog,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: WLColors.blue, borderRadius: BorderRadius.circular(10)),
                        child: const Text('添加设备', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ...state.favorites.map(
              (d) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  tileColor: WLColors.fill,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onTap: () => _connectWithCode(d.code),
                  leading: CircleAvatar(backgroundColor: WLColors.blue.withOpacity(0.12), child: Text(d.name.characters.first)),
                  title: Text(d.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  subtitle: Text(d.code, style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
                  trailing: const Text('连接', style: TextStyle(color: WLColors.blue, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddDeviceDialog extends StatefulWidget {
  const _AddDeviceDialog({required this.initialCode});
  final String initialCode;

  @override
  State<_AddDeviceDialog> createState() => _AddDeviceDialogState();
}

class _AddDeviceDialogState extends State<_AddDeviceDialog> {
  late final TextEditingController _nameController = TextEditingController();
  late final TextEditingController _codeController = TextEditingController(text: widget.initialCode);
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _submit() {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = '请填写设备代码');
      return;
    }
    Navigator.pop(
      context,
      RemoteDevice(
        name: _nameController.text.trim().isEmpty ? '远程设备' : _nameController.text.trim(),
        code: code,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 6),
      contentPadding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      title: const Text('添加常用设备', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _dialogField(label: '设备名称', hint: '例如：办公室 Mac', controller: _nameController),
          const SizedBox(height: 12),
          _dialogField(
            label: '设备代码',
            hint: '输入远程设备代码',
            controller: _codeController,
            keyboardType: TextInputType.number,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFE5484D))),
          ],
        ],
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
          child: const Text('添加', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

Widget _dialogField({
  required String label,
  required String hint,
  required TextEditingController controller,
  TextInputType? keyboardType,
  ValueChanged<String>? onChanged,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WLColors.textSecondary)),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        keyboardType: keyboardType,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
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

class _ConnectPasswordDialog extends StatefulWidget {
  const _ConnectPasswordDialog({required this.code, this.initialPassword = ''});
  final String code;
  final String initialPassword;

  @override
  State<_ConnectPasswordDialog> createState() => _ConnectPasswordDialogState();
}

class _ConnectPasswordDialogState extends State<_ConnectPasswordDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialPassword);
  bool _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.pop(context, _controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 4),
      contentPadding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      title: const Text('连接远程设备', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: WLColors.bgSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: WLColors.border)),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.desktop_windows_rounded, size: 18, color: WLColors.blue),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('目标设备代码', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: WLColors.textTertiary)),
                      const SizedBox(height: 2),
                      Text(
                        widget.code,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, fontFamily: 'monospace', color: WLColors.textPrimary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: WLColors.textPrimary),
            decoration: InputDecoration(
              hintText: '连接密码 / 临时验证码',
              fillColor: WLColors.field,
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 17, color: WLColors.textTertiary),
              prefixIconConstraints: const BoxConstraints(minWidth: 40),
              suffixIcon: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _obscure = !_obscure),
                child: Padding(
                  padding: const EdgeInsets.only(right: 12, left: 8, top: 12, bottom: 12),
                  child: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18, color: WLColors.textTertiary),
                ),
              ),
              suffixIconConstraints: const BoxConstraints(minWidth: 38),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: WLColors.border)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: WLColors.blue, width: 1.4)),
            ),
          ),
          const SizedBox(height: 8),
          const Text('密码仅用于本次连接，不会保存', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
        ],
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
          child: const Text('连接', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
