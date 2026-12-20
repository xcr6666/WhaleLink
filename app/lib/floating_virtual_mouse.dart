// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import 'engine/engine_api.dart';
import 'virtual_mouse_cursor.dart';
import 'theme.dart';

/// 移植自 RustDesk 手机端 FloatingMouse 思路的悬浮虚拟鼠标：
/// 本体可拖动来相对移动远端光标，滚轮区上下拖动发送滚轮，左右键发送点击，右上角可收起。
class FloatingVirtualMouse extends StatefulWidget {
  const FloatingVirtualMouse({super.key, required this.engine, required this.watchOnly, this.onCursorMove});
  final RustDeskEngineBase engine;
  final bool watchOnly;
  final void Function(Offset delta)? onCursorMove;

  @override
  State<FloatingVirtualMouse> createState() => _FloatingVirtualMouseState();
}

class _FloatingVirtualMouseState extends State<FloatingVirtualMouse> {
  Offset? _pos;
  bool _collapsed = false;
  Timer? _collapseTimer;
  double _wheelAccum = 0;

  static const double _w = 150;
  static const double _h = 196;

  @override
  void dispose() {
    _collapseTimer?.cancel();
    super.dispose();
  }

  void _resetCollapse() {
    _collapseTimer?.cancel();
    _collapseTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && !_collapsed) setState(() => _collapsed = true);
    });
  }

  Offset _clamp(Offset p) {
    final size = MediaQuery.maybeOf(context)?.size ?? const Size(400, 800);
    return Offset(p.dx.clamp(0.0, size.width - 46).toDouble(), p.dy.clamp(40.0, size.height - 80).toDouble());
  }

  void _moveWidget(DragUpdateDetails d) {
    final cur = _pos ?? Offset.zero;
    setState(() => _pos = _clamp(cur + d.delta));
  }

  Future<void> _click(String button) async {
    if (widget.watchOnly) return;
    await widget.engine.sendMouseButtonRaw('down', button);
    await Future.delayed(const Duration(milliseconds: 45));
    await widget.engine.sendMouseButtonRaw('up', button);
  }

  void _wheel(int dy) {
    if (widget.watchOnly) return;
    widget.engine.sendMouseWheel(0, dy);
    _resetCollapse();
  }

  Widget _sideButton(String label, String button) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _click(button),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xCC1B2230), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x99FFFFFF))),
        child: Text(label, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _wheelArea() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) => _wheelAccum = 0,
      onVerticalDragUpdate: (d) {
        _wheelAccum += d.delta.dy;
        const step = 14.0;
        while (_wheelAccum >= step) {
          _wheelAccum -= step;
          _wheel(1);
        }
        while (_wheelAccum <= -step) {
          _wheelAccum += step;
          _wheel(-1);
        }
      },
      onTapUp: (d) => _wheel(d.localPosition.dy < 42 ? -1 : 1),
      child: Container(
        width: 38,
        height: 86,
        decoration: BoxDecoration(color: const Color(0xCC1B2230), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0x99FFFFFF))),
        child: Column(
          children: [
            const Padding(padding: EdgeInsets.only(top: 4), child: Icon(Icons.keyboard_arrow_up_rounded, size: 18, color: Colors.white70)),
            Expanded(
              child: Center(
                child: Container(
                  width: 18,
                  height: 34,
                  decoration: BoxDecoration(color: const Color(0xFFF3F6FF), borderRadius: BorderRadius.circular(7), border: Border.all(color: const Color(0xFF667085))),
                  child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.arrow_drop_up_rounded, size: 14, color: Color(0xFF475467)),
                    Icon(Icons.drag_handle_rounded, size: 12, color: Color(0xFF475467)),
                    Icon(Icons.arrow_drop_down_rounded, size: 14, color: Color(0xFF475467)),
                  ]),
                ),
              ),
            ),
            const Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Colors.white70)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.maybeOf(context)?.size ?? const Size(400, 800);
    _pos ??= Offset(size.width - _w - 8, size.height * 0.42);
    final p = _pos!;
    if (_collapsed) {
      return Positioned(
        left: p.dx,
        top: p.dy,
        child: GestureDetector(
          onTap: () { setState(() => _collapsed = false); _resetCollapse(); },
          onPanUpdate: _moveWidget,
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: const Color(0xCC1B2230), shape: BoxShape.circle, border: Border.all(color: WLColors.blueLight, width: 1.4)),
            alignment: Alignment.center,
            child: const VirtualMouseCursor(size: 28),
          ),
        ),
      );
    }
    return Positioned(
      left: p.dx,
      top: p.dy,
      child: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: _w,
          height: _h,
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: _moveWidget,
                child: Container(
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(color: const Color(0x88161A22), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      const Icon(Icons.open_with_rounded, size: 13, color: Colors.white60),
                      const SizedBox(width: 4),
                      const Expanded(child: Text('虚拟鼠标', style: TextStyle(fontSize: 10.5, color: Colors.white70, fontWeight: FontWeight.w600))),
                      GestureDetector(
                        onTap: () { _collapseTimer?.cancel(); setState(() => _collapsed = true); },
                        child: const Icon(Icons.close_rounded, size: 16, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () { _click('left'); _resetCollapse(); },
                  onLongPress: () { _click('right'); _resetCollapse(); },
                  onPanUpdate: (d) {
                    if (widget.watchOnly) return;
                    final dx = (d.delta.dx * 1.9).round();
                    final dy = (d.delta.dy * 1.9).round();
                    if (dx != 0 || dy != 0) widget.engine.sendMouseRelative(dx, dy);
                    widget.onCursorMove?.call(d.delta);
                    _resetCollapse();
                  },
                  child: Container(
                    decoration: BoxDecoration(color: const Color(0x66161A22), borderRadius: BorderRadius.circular(16)),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const VirtualMouseCursor(size: 66),
                        const SizedBox(height: 2),
                        Text('拖动移动光标 · 点按左键', style: TextStyle(fontSize: 9.5, color: Colors.white.withOpacity(0.7))),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _sideButton('左键', 'left'),
                  _wheelArea(),
                  _sideButton('右键', 'right'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

