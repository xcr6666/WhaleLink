// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

typedef DeviceLaunchCallback = Future<void> Function(LaunchKind kind, bool watchOnly, String password);

/// 设备详情页：参考 UU/ToDesk 的设备详情，把进入桌面、文件传输、终端、观看模式集中在一页。
class DeviceDetailPage extends StatefulWidget {
  const DeviceDetailPage({
    super.key,
    required this.state,
    required this.device,
    required this.onLaunch,
    this.onChanged,
    this.onDeleted,
  });

  final AppState state;
  final RemoteDevice device;
  final DeviceLaunchCallback onLaunch;
  final VoidCallback? onChanged;
  final VoidCallback? onDeleted;

  @override
  State<DeviceDetailPage> createState() => _DeviceDetailPageState();
}

class _DeviceDetailPageState extends State<DeviceDetailPage> {
  late RemoteDevice _device;
  RemoteDevice get device => _device;
  AppState get state => widget.state;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _device = widget.device;
  }

  Future<String?> _askPassword() async {
    final saved = state.passwordFor(device.code);
    if (saved.isNotEmpty) return saved;
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('输入连接密码'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(hintText: '${device.name} 的连接密码（可留空）'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('连接')),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _launch(LaunchKind kind, {bool watchOnly = false}) async {
    if (_busy) return;
    final password = await _askPassword();
    if (password == null || !mounted) return;
    if (password.isNotEmpty) await state.rememberPassword(device.code, password);
    setState(() => _busy = true);
    try {
      await widget.onLaunch(kind, watchOnly, password);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editDevice() async {
    final nameController = TextEditingController(text: device.name);
    final noteController = TextEditingController(text: device.note);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑设备'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(hintText: '设备名称')),
            const SizedBox(height: 10),
            TextField(controller: noteController, maxLines: 3, decoration: const InputDecoration(hintText: '备注（例如：家里电脑、办公室）')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
        ],
      ),
    );
    if (saved != true) {
      nameController.dispose();
      noteController.dispose();
      return;
    }
    final newName = nameController.text.trim().isEmpty ? device.name : nameController.text.trim();
    final newNote = noteController.text.trim();
    nameController.dispose();
    noteController.dispose();
    final updated = RemoteDevice(name: newName, code: device.code, note: newNote, favorite: device.favorite);
    await state.addDevice(updated);
    widget.onChanged?.call();
    if (!mounted) return;
    setState(() => _device = updated);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('设备名称/备注已保存'), duration: Duration(milliseconds: 1200)));
  }

  Future<void> _toggleFavorite() async {
    device.favorite = !device.favorite;
    await state.addDevice(device);
    widget.onChanged?.call();
    if (mounted) setState(() {});
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除设备'),
        content: Text('确定从设备列表删除「${device.name}」吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
        ],
      ),
    );
    if (ok != true) return;
    await state.removeDevice(device.code);
    widget.onDeleted?.call();
    if (mounted) Navigator.of(context).pop();
  }

  Widget _actionTile(IconData icon, String label, String sub, VoidCallback? onTap, {Color? color}) {
    final enabled = onTap != null && !_busy;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
            color: WLColors.bgSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: WLColors.border),
          ),
          child: Column(
            children: [
              Icon(icon, size: 23, color: enabled ? (color ?? WLColors.blue) : WLColors.textTertiary),
              const SizedBox(height: 6),
              Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: enabled ? WLColors.textPrimary : WLColors.textTertiary)),
              const SizedBox(height: 2),
              Text(sub, textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPassword = state.passwordFor(device.code).isNotEmpty;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded, color: WLColors.textPrimary),
        ),
        title: Text(device.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
        actions: [
          IconButton(
            tooltip: '编辑名称/备注',
            onPressed: _editDevice,
            icon: const Icon(Icons.edit_outlined, color: WLColors.textSecondary),
          ),
          IconButton(
            tooltip: device.favorite ? '取消收藏' : '收藏',
            onPressed: _toggleFavorite,
            icon: Icon(device.favorite ? Icons.star_rounded : Icons.star_border_rounded, color: device.favorite ? const Color(0xFFF5A623) : WLColors.textTertiary),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF5B8DEF), Color(0xFF7FB0FF)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.22), borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.computer_rounded, size: 30, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(device.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
                      const SizedBox(height: 5),
                      Text('设备代码 ${device.code}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xD9FFFFFF), fontFamily: 'monospace')),
                      const SizedBox(height: 3),
                      Text(hasPassword ? '已保存连接密码' : '未保存连接密码', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xCCFFFFFF))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _launch(LaunchKind.desktop),
              icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.desktop_windows_rounded, size: 20),
              label: Text(_busy ? '正在连接…' : '进入桌面', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(
                backgroundColor: WLColors.blue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _actionTile(Icons.folder_open_rounded, '文件传输', '上传/下载文件', () => _launch(LaunchKind.file)),
              const SizedBox(width: 10),
              _actionTile(Icons.terminal_rounded, '终端', '远程命令行', () => _launch(LaunchKind.terminal)),
              const SizedBox(width: 10),
              _actionTile(Icons.visibility_outlined, '观看模式', '只看不操作', () => _launch(LaunchKind.desktop, watchOnly: true)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _actionTile(Icons.settings_ethernet_rounded, '端口转发', 'TCP 隧道', () => _launch(LaunchKind.portForward)),
              const SizedBox(width: 10),
              _actionTile(Icons.link_rounded, '复制设备代码', '复制到剪贴板', () async {
                await showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('设备代码'),
                    content: SelectableText(device.code),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭'))],
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: WLColors.bgSoft, borderRadius: BorderRadius.circular(16), border: Border.all(color: WLColors.border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('设备信息', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
                const SizedBox(height: 10),
                Row(children: [
                  const SizedBox(width: 86, child: Text('设备名称', style: TextStyle(fontSize: 12, color: WLColors.textTertiary))),
                  Expanded(child: Text(device.name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WLColors.textPrimary))),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  const SizedBox(width: 86, child: Text('设备代码', style: TextStyle(fontSize: 12, color: WLColors.textTertiary))),
                  Expanded(child: SelectableText(device.code, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WLColors.textPrimary, fontFamily: 'monospace'))),
                ]),
                if (device.note.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const SizedBox(width: 86, child: Text('备注', style: TextStyle(fontSize: 12, color: WLColors.textTertiary))),
                    Expanded(child: Text(device.note, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: WLColors.textSecondary))),
                  ]),
                ],
                const SizedBox(height: 8),
                const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 86, child: Text('连接方式', style: TextStyle(fontSize: 12, color: WLColors.textTertiary))),
                  Expanded(child: Text('本地保存的设备，点击进入桌面时实时连接；不做账号云同步。', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: WLColors.textSecondary, height: 1.45))),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('删除设备', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFE5484D),
              side: const BorderSide(color: Color(0x33E5484D)),
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
        ],
      ),
    );
  }
}
