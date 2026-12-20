import 'package:flutter/widgets.dart';

import 'main.dart';

/// 仅用于移动端 UI 预览截图：强制使用 MobileShell。
void main() {
  runApp(const WhaleLinkApp(forceMobile: true));
}
