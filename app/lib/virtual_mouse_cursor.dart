// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// 虚拟鼠标光标：圆角鼠标本体（滚轮 + 中缝）+ 标准箭头指针，样式接近参考图。
class VirtualMouseCursor extends StatelessWidget {
  const VirtualMouseCursor({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: size,
        height: size * 1.18,
        child: CustomPaint(painter: _MouseCursorPainter()),
      ),
    );
  }
}

class _MouseCursorPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = const Color(0xFF667085)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = const Color(0xE6F2F7FF);

    // 鼠标本体
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.30, h * 0.20, w * 0.66, h * 0.78),
      Radius.circular(w * 0.21),
    );
    canvas.drawRRect(body, fill);
    canvas.drawRRect(body, stroke);

    // 中缝
    canvas.drawLine(Offset(w * 0.30, h * 0.54), Offset(w * 0.96, h * 0.54), stroke);

    // 滚轮
    final wheel = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.54, h * 0.29, w * 0.18, h * 0.20),
      Radius.circular(w * 0.07),
    );
    canvas.drawRRect(wheel, Paint()..color = const Color(0xFFF8FAFF));
    canvas.drawRRect(wheel, stroke..strokeWidth = w * 0.04);
    final tri = Paint()..color = const Color(0xFF475467);
    final cx = w * 0.63;
    final pathUp = Path()
      ..moveTo(cx, h * 0.335)
      ..lineTo(cx - w * 0.045, h * 0.375)
      ..lineTo(cx + w * 0.045, h * 0.375)
      ..close();
    final pathDown = Path()
      ..moveTo(cx, h * 0.465)
      ..lineTo(cx - w * 0.045, h * 0.425)
      ..lineTo(cx + w * 0.045, h * 0.425)
      ..close();
    canvas.drawPath(pathUp, tri);
    canvas.drawPath(pathDown, tri);

    // 箭头指针（左上角，经典系统光标形状）
    final arrow = Path()
      ..moveTo(w * 0.03, h * 0.02)
      ..lineTo(w * 0.03, h * 0.62)
      ..lineTo(w * 0.19, h * 0.47)
      ..lineTo(w * 0.31, h * 0.78)
      ..lineTo(w * 0.44, h * 0.72)
      ..lineTo(w * 0.32, h * 0.42)
      ..lineTo(w * 0.54, h * 0.42)
      ..close();
    canvas.drawShadow(arrow, Colors.black54, w * 0.06, false);
    canvas.drawPath(arrow, Paint()..color = Colors.white);
    canvas.drawPath(arrow, stroke..strokeWidth = w * 0.05);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
