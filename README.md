# WhaleLink/rustdesk

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL%20v3-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)](https://flutter.dev)
[![RustDesk](https://img.shields.io/badge/Based%20on-RustDesk-1E90FF)](https://rustdesk.com)

**鲸联 WhaleLink** — 基于 [RustDesk](https://rustdesk.com) 定制的跨平台远程控制客户端，使用 Flutter 构建界面、RustDesk 作为远程控制引擎。

支持 **macOS / Windows / Android / iOS**：电脑端可作为被控端与控制端，手机端作为控制端。

> 本项目依据 **GNU Affero General Public License v3.0（AGPL-3.0）** 发布。完整许可证见 [LICENSE](LICENSE)，版权与第三方声明见 [NOTICE.md](NOTICE.md)。

![鲸联 WhaleLink 首页](docs/screenshots/mac-home.png)

## 目录

- [功能特性](#功能特性)
- [应用截图](#应用截图)
- [下载安装](#下载安装)
- [使用指南](#使用指南)
- [架构与目录](#架构与目录)
- [从源码构建](#从源码构建)
- [常见问题](#常见问题)
- [安全与隐私](#安全与隐私)
- [开源许可与版权](#开源许可与版权)

## 功能特性

### 远程控制
- **跨端远控**：macOS / Windows / Android / iOS 客户端；设备代码 + 密码连接。
- **固定密码 / 临时密码**：支持设置、查看、清除固定连接密码；临时密码可刷新；支持观看模式（只看不操作）。
- **连接模式**：远程控制、文件传输、终端、端口转发、观看模式。
- **多显示器切换**：会话内切换远端显示器。
- **画质与性能**：画质（流畅 / 均衡 / 高清 / 低延迟优先）、帧率上限（30/60/90/144）、自定义分辨率（最高 3840×2160，取决于被控端支持）。
- **鼠标模式**：直接触控（绝对坐标）/ 虚拟鼠标（触控板相对移动，手机端默认开启，屏幕显示可见光标）。
- **会话控制栏**：桌面顶部「控制」分组面板（显示/画质/外设/视图缩放/快捷键/工具/断开）；手机底部 4 按钮 + 悬浮鼠标球 + 更多面板；连接后 4 秒无操作自动隐藏，右上角悬浮透明「退出连接 / 显示菜单」按钮。
- **全屏与缩放**：沉浸式全屏、双指捏合 1×–5×、放大后单指/双指左右上下平移、放大/缩小/适应画面按钮。
- **手势**：单指点击/双击/长按右键、双指右键/滚轮、触控板相对移动、虚拟鼠标。
- **会话状态**：左下角显示连接状态与时长，右下角显示信号、FPS 与连接方式（局域网直连 / 服务器连接）。
- **截图**：保存当前远端画面为 PNG 到本机下载目录。

### 连接与设备
- **局域网发现**：被控端自动开启 RustDesk LAN discovery（UDP 21119 广播），设备页「局域网发现」卡片自动扫描同局域网设备，一键保存设备 ID。
- **IP 直连**：被控端默认开启 direct IP access（TCP 21118）；设备页「IP 直连」或首页输入 `IP:21118` 可直连，不经过服务器。
- **设备管理**：本地设备列表、手动添加多台、设备详情页（进入桌面/文件传输/终端/观看模式/端口转发/收藏/删除）、**编辑设备名称与备注**。
- **最近连接**：持久化保存所有连接过的设备（含单次连接），支持点击重连与删除记录。
- **接口配置**：支持多个 RustDesk 接口配置（ID 服务器 / 中继 / API / Key），导入/导出 JSON；默认使用 RustDesk 公共服务器。

### 文件传输
- **拖拽上传**：在电脑端文件传输页面，把本机文件直接拖入窗口即可上传到当前远端目录（如先进入远端「桌面」再拖入，即上传到桌面）。
- 文件列表浏览、进入文件夹、单文件上传（文件选择器）、下载到本机、上传/下载进度与状态提示。

### 电脑端体验
- **后台常驻**：macOS 关闭窗口隐藏到菜单栏（菜单栏图标：显示鲸联 / 退出鲸联）；Windows 关闭窗口隐藏到系统托盘（双击恢复 / 右键显示或退出）。
- **开机自启动**：设置页可开启（macOS LaunchAgent / Windows 当前用户 Run 注册表项）。
- **Mac 权限检测**：检测「屏幕录制」与「辅助功能」权限状态，设置页显示并可直接打开系统设置授权；会话失败页也有提示。
- **Mac 固定签名**：使用固定 designated requirement 签名，授权一次后重新构建不会导致 TCC 权限失效。
- **窗口模式**：远控退出全屏 / 退出会话时自动恢复普通窗口大小，不残留全屏/最大化。

## 应用截图

| 首页 | 设置（权限检测 / 后台常驻） | 开源许可与版权 |
| --- | --- | --- |
| ![首页](docs/screenshots/mac-home.png) | ![设置](docs/screenshots/mac-settings.png) | ![开源许可](docs/screenshots/mac-about.png) |

> 截图中的设备代码、密码与本地设备信息已打码/隐藏。

## 下载安装

安装包发布在 [GitHub Releases](https://github.com/xcr6666/WhaleLink/releases)：

| 平台 | 文件 | 说明 |
| --- | --- | --- |
| macOS | `WhaleLink-macOS.zip` | 解压后把 `WhaleLink.app` 拖入 Applications；首次启动需授予屏幕录制与辅助功能权限 |
| Windows | `WhaleLink-Setup-x64.exe` | Inno Setup 安装包，支持桌面快捷方式、开机启动、卸载 |
| Windows（免安装） | `WhaleLink-Windows-x64.zip` | 解压后运行 `whalelink_app.exe` |
| Android | `WhaleLink-Android-arm64.apk` | 手机控制端 |
| iOS | `WhaleLink-iOS-device-unsigned.ipa` | 未签名设备包，需自行签名（如全能签）安装 |

## 使用指南

1. **连接设备**：在首页输入对方设备代码与密码，点击「连接」；支持 `设备代码` 或 `IP:21118`。
2. **局域网发现**：两台设备在同一 Wi-Fi/局域网后，进入「设备」页等待自动扫描；发现后点「保存」即可存入设备列表。在家可通过局域网发现/直连，外出时同一设备 ID 会通过已配置的服务器连接。
3. **IP 直连**：设备页「局域网发现」右上角点「IP 直连」，填入被控端 `IP:21118` 保存；被控端需放行 TCP 21118。
4. **拖拽上传**：进入「文件传输」模式 → 打开远端目标目录（如桌面）→ 从电脑文件管理器把文件拖入窗口，松开后自动上传并刷新目录。
5. **编辑备注**：在设备页点击设备进入详情 → 右上角铅笔图标 → 修改名称/备注 → 保存。
6. **手机手势**：默认虚拟鼠标模式（可见光标），底部按钮可切回「触控」；双指捏合缩放，放大后单指拖动平移；底部「更多」面板包含画质、帧率、分辨率、横竖屏、全屏、快捷键、截图等。
7. **电脑后台常驻**：关闭窗口后仍在菜单栏/托盘运行；要彻底退出请用菜单栏/托盘的「退出鲸联」。

### 端口与权限

| 项目 | 说明 |
| --- | --- |
| UDP 21119 | RustDesk 局域网发现广播；防火墙需放行 |
| TCP 21118 | IP 直连端口（被控端监听）；防火墙需放行 |
| macOS 屏幕录制 | 被控端采集画面必需；系统设置 → 隐私与安全性 → 屏幕录制 |
| macOS 辅助功能 | 远程键鼠注入必需；系统设置 → 隐私与安全性 → 辅助功能 |
| Windows 防火墙 | 首次运行弹出网络授权时允许专用/公用网络 |

## 架构与目录

```
app/        Flutter 客户端（macOS / Windows / Android / iOS）
  lib/
    main.dart              入口、桌面/手机壳、首页、设备页、最近页
    session_page.dart      远控会话页：画面、手势、缩放、全屏、控制栏、文件/终端/端口转发
    device_detail_page.dart 设备详情与名称/备注编辑
    lan_discovery_card.dart 局域网发现卡片与 IP 直连入口
    settings_page.dart     设置、固定密码、权限检测、后台常驻/开机启动、开源许可
    models.dart            AppState、设备/最近记录/接口配置持久化
    engine/                RustDesk FFI 桥接、引擎 API、设置存储
  macos/Runner/            macOS 原生：菜单栏常驻、窗口恢复、文件拖入、权限检测通道
  windows/runner/          Windows 原生：系统托盘、关闭隐藏、文件拖入
rustdesk/   RustDesk 引擎源码（基于上游定制，保留上游版权与许可）
scripts/    各平台构建脚本
docs/       截图等文档资源
```

**技术栈**：Flutter（Dart）+ Rust（RustDesk 核心）+ flutter_rust_bridge 1.80 + 原生 macOS Swift / Windows C++ 壳。

## 从源码构建

依赖：Flutter 3.x、Rust 工具链、各平台原生构建工具（Xcode / Android SDK & NDK / Visual Studio 2022 + vcpkg / CocoaPods）。

```bash
cd app
flutter pub get
flutter analyze
flutter test
```

各平台构建脚本在 `scripts/`：

- macOS：`bash scripts/build-macos.sh`（需设置 `DEVELOPER_DIR` 指向 Xcode；脚本会内嵌 `rustdesk/target/release/librustdesk.dylib`）
- Android：`bash scripts/build-android.sh`
- iOS：`bash scripts/build-ios.sh --device`（无参数为模拟器包）
- Windows：`powershell scripts/build-windows.ps1`

RustDesk 引擎源码在 `rustdesk/`，按上游方式编译对应平台动态库后放入 `app` 对应目录。

## 常见问题

**Q：局域网发现搜不到设备？**
A：确认两台设备在同一局域网且路由器未开启 AP 隔离；被控端防火墙放行 UDP 21119；被控端需运行鲸联（内嵌 server 会自动开启 LAN discovery 监听）。也可直接用「IP 直连」填 `被控端IP:21118` 测试。

**Q：Mac 被控连上了但看不到画面 / 点不动？**
A：在「系统设置 → 隐私与安全性」中为 WhaleLink 开启「屏幕录制」和「辅助功能」，然后从菜单栏退出并重新打开鲸联。设置页「Mac 系统权限检测」卡片可查看状态并跳转授权。

**Q：外出后局域网发现不到家里设备？**
A：局域网发现只在同一局域网有效；外出请直接使用之前保存的设备 ID（通过已配置的 ID/中继服务器连接），或使用公网 IP:21118 直连（需要公网端口映射）。

**Q：拖入文件后上传到哪里？**
A：上传到文件传输页面当前打开的远端目录；先进入远端「桌面」或其他目标文件夹再拖入即可。

**Q：为什么有些功能不生效？**
A：画质、帧率、分辨率、文件传输、终端、端口转发等依赖被控端 RustDesk 引擎版本与权限支持，失败时界面会给出提示。

## 安全与隐私

- 本项目**不包含任何私有服务器接口、中继地址、API、Key、账号、密码、设备代码或用户数据**。
- 默认使用 RustDesk 官方公共服务器 `rs-ny.rustdesk.com`；如需自建/私有服务器，请在应用「设置 → 接口」中自行填写，**不要把私有配置提交到仓库**。
- 设备列表、最近连接、固定密码等仅保存在本机 `~/.whalelink/store.json`（手机端使用原生存储），不上传云端。
- 开源仓库不包含内部交接文档、日志、构建产物与对比截图；详见 [OPEN_SOURCE.md](OPEN_SOURCE.md) 与 [NOTICE.md](NOTICE.md)。

## 开源许可与版权

- WhaleLink：Copyright © 2026 WhaleLink Contributors
- RustDesk：Copyright © RustDesk Contributors（https://rustdesk.com / https://github.com/rustdesk/rustdesk）
- Flutter：Copyright © 2014 The Flutter Authors（BSD-3-Clause）

本项目依据 **AGPL-3.0** 发布；分发本软件或修改版本时，请保留版权与许可声明，并按照 AGPL-3.0 提供对应源代码。
