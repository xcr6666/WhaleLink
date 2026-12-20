// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whalelink_app/main.dart';

void main() {
  testWidgets('desktop shell shares the WhaleLink home layout', (tester) async {
    tester.view.physicalSize = const Size(960, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const WhaleLinkApp(forceMobile: false, enablePersistence: false, enableEngine: false));
    await tester.pumpAndSettle();

    expect(find.text('远程控制'), findsNWidgets(2)); // 页面标题 + 连接方式单选
    expect(find.text('设备代码'), findsOneWidget);
    expect(find.text('连接密码'), findsOneWidget);
    expect(find.text('远程控制设备'), findsOneWidget);
    expect(find.text('常用设备'), findsOneWidget);
    expect(find.text('首页'), findsOneWidget);
    expect(find.text('连接'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile shell is controller-only with three bottom tabs', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const WhaleLinkApp(forceMobile: true, enablePersistence: false, enableEngine: false));
    await tester.pumpAndSettle();

    expect(find.text('远程连接'), findsNWidgets(2)); // 页面标题 + 底部导航
    expect(find.text('远程控制'), findsOneWidget); // 连接方式单选
    // 安卓/移动端仅控制他人，不显示本机被控码/连接密码
    expect(find.text('设备代码'), findsNothing);
    expect(find.text('连接密码'), findsNothing);
    expect(find.text('远程控制设备'), findsOneWidget);
    expect(find.text('设备列表'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('画质偏好'), findsOneWidget);
    expect(find.text('连接与隐私'), findsOneWidget);
    expect(find.text('RustDesk 公共服务器'), findsOneWidget);
    expect(find.text('被控权限管控'), findsNothing);
    expect(find.text('被控接入确认'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop sidebar tabs are clickable and switch pages', (tester) async {
    tester.view.physicalSize = const Size(960, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const WhaleLinkApp(forceMobile: false, enablePersistence: false, enableEngine: false));
    await tester.pumpAndSettle();

    await tester.tap(find.text('设备'));
    await tester.pumpAndSettle();
    expect(find.text('管理常用设备，点击即可连接'), findsOneWidget);

    await tester.tap(find.text('最近'));
    await tester.pumpAndSettle();
    expect(find.text('最近连接过的设备（含单次连接），点击即可重新连接'), findsOneWidget);

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('画质偏好'), findsOneWidget);
    expect(find.text('连接与隐私'), findsOneWidget);

    await tester.tap(find.text('首页'));
    await tester.pumpAndSettle();
    expect(find.text('设备代码'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
