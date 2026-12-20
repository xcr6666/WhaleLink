// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// 鲸联品牌 logo：深蓝渐变背景 + 白色鲸尾/无限符号（统一图标源图 assets/app_icon.png）。
class WhaleLogo extends StatelessWidget {
  const WhaleLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.225),
      child: Image.asset(
        'assets/app_icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}
