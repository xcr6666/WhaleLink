#!/bin/bash
# 构建 macOS 共享 Flutter 客户端。
# 若工作区在 Documents 下出现 file-provider 扩展属性导致 codesign 失败，
# 自动复制源码到 /tmp 构建，再把 .app 打包到 standalone/dist。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$HOME/Downloads/Xcode.app/Contents/Developer}"
export PATH="/opt/homebrew/bin:$PATH"
if [ ! -d "$DEVELOPER_DIR" ]; then
  echo "Xcode not found at $DEVELOPER_DIR (set DEVELOPER_DIR)"; exit 1
fi
BUILD_DIR="/tmp/wl_flutter_macos_build_$$"
mkdir -p "$BUILD_DIR"
rsync -a --exclude build --exclude .dart_tool "$ROOT/app/" "$BUILD_DIR/"
cd "$BUILD_DIR"
flutter pub get --offline || flutter pub get
flutter build macos --release "$@"
APP="$BUILD_DIR/build/macos/Build/Products/Release/WhaleLink.app"
if [ ! -d "$APP" ]; then
  # Flutter 默认产品名为 whalelink_app 时兼容
  APP="$(find "$BUILD_DIR/build/macos/Build/Products/Release" -maxdepth 1 -name '*.app' | head -1)"
fi
# 把独立 RustDesk 引擎打进 .app，运行时用 DynamicLibrary.open 从 Frameworks 加载，不依赖外部 RustDesk.app。
ENGINE="$ROOT/rustdesk/target/release/librustdesk.dylib"
if [ -f "$ENGINE" ]; then
  mkdir -p "$APP/Contents/Frameworks"
  cp -f "$ENGINE" "$APP/Contents/Frameworks/librustdesk.dylib"
  codesign --force --sign - "$APP/Contents/Frameworks/librustdesk.dylib" >/dev/null 2>&1 || true
  # 先把 Flutter 自带 frameworks 单独 ad-hoc 重签，主 app 不能再用 --deep（会把自定义 requirement 灌进嵌套代码导致校验失败）。
  codesign --force --sign - "$APP/Contents/Frameworks/App.framework" >/dev/null 2>&1 || true
  codesign --force --sign - "$APP/Contents/Frameworks/FlutterMacOS.framework" >/dev/null 2>&1 || true
  # 关键：使用固定的 designated requirement（仅按 bundle id），不要用每次构建都会变的 ad-hoc cdhash。
  # 否则 macOS TCC 会认为屏幕录制/辅助功能授权属于旧二进制，重建后出现
  # “Failed to match existing code requirement” 导致被控端 Failed to create capturer。
  codesign --force --sign - \
    --requirements '=designated => identifier "com.whalelink.remote.standalone"' \
    "$APP" >/dev/null 2>&1 || true
  codesign -d -r - "$APP" 2>&1 | grep -q 'identifier "com.whalelink.remote.standalone"' || {
    echo "ERROR: stable designated requirement signing failed"; exit 1;
  }
  codesign --verify --deep --strict "$APP" || {
    echo "ERROR: macOS code signature verify failed"; exit 1;
  }
else
  echo "WARN: engine dylib not found at $ENGINE; app will not embed engine"
fi
mkdir -p "$ROOT/dist"
rm -f "$ROOT/dist/WhaleLink-macOS.zip"
ditto -c -k --keepParent "$APP" "$ROOT/dist/WhaleLink-macOS.zip"
echo "APP: $APP"
echo "ZIP: $ROOT/dist/WhaleLink-macOS.zip"
