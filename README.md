# WhaleLink/rustdesk

鲸联 WhaleLink — 基于 [RustDesk](https://rustdesk.com) 定制的跨平台远程控制客户端，使用 Flutter 构建界面、RustDesk 作为远程控制引擎。

支持 **macOS / Windows / Android / iOS**：电脑端可以作为被控端与控制端，手机端作为控制端。

> 鲸联 WhaleLink 依据 **GNU Affero General Public License v3.0（AGPL-3.0）** 发布。完整许可证见 [LICENSE](LICENSE)，版权与第三方声明见 [NOTICE.md](NOTICE.md)。

![鲸联 WhaleLink 首页](docs/screenshots/mac-home.png)

## 功能特性

- **跨端远控**：macOS、Windows、Android、iOS 客户端；设备代码 + 密码连接。
- **固定密码 / 临时密码**：支持设置、查看、清除固定连接密码，临时密码可刷新。
- **设备管理**：本地设备列表、自由添加多台设备、收藏、备注、设备详情页（进入桌面 / 文件传输 / 终端 / 观看模式 / 端口转发）。
- **控制栏**：桌面右上角「控制」分组面板（画质、帧率、分辨率、显示器、鼠标模式、快捷键、截图、发送文本、显示桌面、断开）；手机底部 4 按钮 + 悬浮球 + 更多面板。
- **全屏与缩放**：远控画面铺满窗口；上下栏悬浮且 4 秒无操作自动隐藏；双指捏合缩放 1×–5×、放大后拖动平移；控制面板提供放大/缩小/适应画面。
- **手机手势与虚拟鼠标**：单指点击/双击/长按右键、双指右键/滚轮；虚拟鼠标模式显示可见光标，支持相对移动与悬浮球拖动。
- **文件传输 / 终端 / 端口转发**：基础文件浏览上传下载、远程终端、TCP 端口转发。
- **电脑端后台常驻**：macOS 关闭窗口隐藏到菜单栏、Windows 关闭窗口隐藏到系统托盘，被控服务不中断；支持开机自启动。
- **Mac 权限检测**：检测屏幕录制与辅助功能权限，设置页显示状态并可直接跳转系统设置授权。
- **画质偏好**：智能 / 流畅 / 高清 / 超清 / 原画（连接前设置）。

## 应用截图

| 首页 | 设置（权限检测 / 后台常驻） | 开源许可与版权 |
| --- | --- | --- |
| ![首页](docs/screenshots/mac-home.png) | ![设置](docs/screenshots/mac-settings.png) | ![开源许可](docs/screenshots/mac-about.png) |

> 截图中的设备代码、密码与本地设备信息已打码/隐藏。

## 开源与隐私

- 本项目**不包含任何私有服务器接口、中继地址、API、Key、账号、密码、设备代码或用户数据**。
- 默认使用 RustDesk 官方公共服务器 `rs-ny.rustdesk.com`；如需自建/私有服务器，请在应用「设置 → 接口」中自行填写，**不要把私有配置提交到仓库**。
- 开源仓库不包含内部交接文档、日志、构建产物与对比截图；详见 [OPEN_SOURCE.md](OPEN_SOURCE.md) 与 [NOTICE.md](NOTICE.md)。

## 目录结构

```
app/        Flutter 客户端（macOS / Windows / Android / iOS）
rustdesk/   RustDesk 引擎源码（基于上游定制，保留上游版权与许可）
scripts/    各平台构建脚本
docs/       截图等文档资源
```

## 构建

依赖：Flutter 3.x、Rust 工具链、各平台原生构建工具（Xcode / Android SDK & NDK / Visual Studio 2022 + vcpkg）。

```bash
cd app
flutter pub get
flutter analyze
flutter test
```

各平台构建脚本在 `scripts/`：

- macOS：`bash scripts/build-macos.sh`（需设置 `DEVELOPER_DIR` 指向 Xcode）
- Android：`bash scripts/build-android.sh`
- iOS：`bash scripts/build-ios.sh --device`（无参数为模拟器包）
- Windows：`powershell scripts/build-windows.ps1`

RustDesk 引擎源码在 `rustdesk/`，按上游方式编译对应平台动态库后放入 `app` 对应目录。

## 许可证与版权

- WhaleLink：Copyright © 2026 WhaleLink Contributors
- RustDesk：Copyright © RustDesk Contributors（https://rustdesk.com / https://github.com/rustdesk/rustdesk）
- Flutter：Copyright © 2014 The Flutter Authors（BSD-3-Clause）

本项目依据 **AGPL-3.0** 发布；分发本软件或修改版本时，请保留版权与许可声明，并按照 AGPL-3.0 提供对应源代码。
