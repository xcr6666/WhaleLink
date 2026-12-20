// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

/// 局域网发现卡片：调用 RustDesk 原生 LAN discovery（UDP 广播），发现同局域网设备并可保存。
/// 保存的是设备 ID，在家走局域网/服务器发现，外出时同一设备 ID 仍可通过公网服务器连接。
class LanDiscoveryCard extends StatefulWidget {
  const LanDiscoveryCard({super.key, required this.state});
  final AppState state;

  @override
  State<LanDiscoveryCard> createState() => _LanDiscoveryCardState();
}

class _LanDiscoveryCardState extends State<LanDiscoveryCard> {
  List<Map<String, dynamic>> _peers = [];
  bool _scanning = false;
  Timer? _poll;
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    _scan();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) async {
      _tick++;
      // 降低自动扫描频率，避免 UDP 广播扫描长期占用 CPU；用户仍可点「刷新」立即扫描。
      if (_tick % 5 == 0 && !_scanning) {
        unawaited(widget.state.engine.discoverLan());
      }
      await _load();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _scan() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    await widget.state.engine.discoverLan();
    await _load();
    if (mounted) setState(() => _scanning = false);
  }

  Future<void> _load() async {
    try {
      final raw = await widget.state.engine.getLanPeers();
      final decoded = jsonDecode(raw);
      if (decoded is List && mounted) {
        final list = decoded.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
        if (list.length != _peers.length || (list.isNotEmpty && list.first['id'] != (_peers.isNotEmpty ? _peers.first['id'] : null))) {
          setState(() => _peers = list);
        } else if (mounted && _peers.isEmpty && list.isNotEmpty) {
          setState(() => _peers = list);
        }
      }
    } catch (_) {}
  }

  Future<void> _savePeer(Map<String, dynamic> peer) async {
    final id = (peer['id'] ?? '').toString().trim();
    if (id.isEmpty) return;
    final hostname = (peer['hostname'] ?? '').toString().trim();
    final username = (peer['username'] ?? '').toString().trim();
    final platform = (peer['platform'] ?? '').toString().trim();
    final name = hostname.isNotEmpty ? hostname : (username.isNotEmpty ? username : id);
    await widget.state.addDevice(RemoteDevice(name: name, code: id, note: '局域网发现${platform.isNotEmpty ? ' · $platform' : ''}'));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('已保存「$name」到设备列表，点击设备即可连接'), duration: const Duration(milliseconds: 1600)),
    );
  }

  Future<void> _addDirectIp() async {
    final addr = TextEditingController();
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('IP 直连（局域网）'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: addr,
              autofocus: true,
              decoration: const InputDecoration(hintText: '被控端 IP，如 192.168.1.100:21118'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: name,
              decoration: const InputDecoration(hintText: '设备名称（可选）'),
            ),
            const SizedBox(height: 8),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('被控端需在 设置→安全 中开启 IP 直连（默认端口 21118）', style: TextStyle(fontSize: 10.5, color: WLColors.textTertiary)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
        ],
      ),
    );
    if (ok != true) return;
    final code = addr.text.trim();
    if (code.isEmpty) return;
    final label = name.text.trim().isEmpty ? code : name.text.trim();
    await widget.state.addDevice(RemoteDevice(name: label, code: code, note: 'IP 直连'));
    addr.dispose();
    name.dispose();
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('已保存直连设备「$label」，点击设备即可连接'), duration: const Duration(milliseconds: 1600)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: WLColors.bgSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: WLColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.wifi_find_rounded, size: 18, color: WLColors.blue),
              const SizedBox(width: 6),
              const Text('局域网发现', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: WLColors.textPrimary)),
              const Spacer(),
              TextButton(
                onPressed: () => _addDirectIp(),
                child: const Text('IP 直连', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              TextButton(
                onPressed: _scanning ? null : _scan,
                child: Text(_scanning ? '扫描中…' : '刷新', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          if (_peers.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 2, bottom: 2),
              child: Text('正在扫描同局域网设备…请确保双方在同一 Wi-Fi/网线，且被控端已安装并运行鲸联。', style: TextStyle(fontSize: 11.5, height: 1.5, color: WLColors.textTertiary)),
            )
          else
            for (final peer in _peers) _peerTile(peer),
        ],
      ),
    );
  }

  Widget _peerTile(Map<String, dynamic> peer) {
    final id = (peer['id'] ?? '').toString();
    final hostname = (peer['hostname'] ?? '').toString().trim();
    final username = (peer['username'] ?? '').toString().trim();
    final platform = (peer['platform'] ?? '').toString().trim();
    final title = hostname.isNotEmpty ? hostname : (username.isNotEmpty ? username : id);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: WLColors.blueTint, borderRadius: BorderRadius.circular(10)),
            child: Icon(platform.toLowerCase().contains('windows') ? Icons.desktop_windows_rounded : Icons.computer_rounded, size: 18, color: WLColors.blue),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WLColors.textPrimary)),
                Text('ID $id${platform.isNotEmpty ? ' · $platform' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: WLColors.textTertiary)),
              ],
            ),
          ),
          SizedBox(
            height: 32,
            child: FilledButton(
              onPressed: () => _savePeer(peer),
              style: FilledButton.styleFrom(
                backgroundColor: WLColors.blue,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
              child: const Text('保存', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
