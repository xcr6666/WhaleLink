#!/bin/bash
# 构建 RustDesk iOS 独立引擎静态库（arm64-apple-ios）。
# 需要：Xcode、Rust aarch64-apple-ios target、vcpkg（arm64-ios triplet 依赖）。
# 产物：standalone/dist/liblibrustdesk-ios.a
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUSTDESK="$ROOT/rustdesk"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$HOME/Downloads/Xcode.app/Contents/Developer}"
export VCPKG_ROOT="${VCPKG_ROOT:-$HOME/vcpkg}"
export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-15.0}"
export PATH="/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"

if [ ! -d "$DEVELOPER_DIR" ]; then
  echo "Xcode not found at $DEVELOPER_DIR (set DEVELOPER_DIR)"; exit 1
fi
if [ ! -x "$VCPKG_ROOT/vcpkg" ]; then
  echo "vcpkg not found at $VCPKG_ROOT/vcpkg (set VCPKG_ROOT)"; exit 1
fi

# vcpkg 的 arm64-ios 安装目录在本机出现过安装后很快被清理的现象，
# 因此安装完立刻复制到项目内稳定目录，并用 VCPKG_INSTALLED_ROOT 指向它。
STABLE_VCPKG="$ROOT/.vcpkg-ios-installed"
if [ ! -d "$STABLE_VCPKG/arm64-ios/lib" ]; then
  echo "Installing RustDesk vcpkg dependencies for arm64-ios (may take a while)..."
  (cd "$RUSTDESK" && "$VCPKG_ROOT/vcpkg" install --triplet arm64-ios --x-install-root="$VCPKG_ROOT/installed")
  mkdir -p "$STABLE_VCPKG"
  cp -R "$VCPKG_ROOT/installed/arm64-ios" "$STABLE_VCPKG/"
fi
export VCPKG_INSTALLED_ROOT="$STABLE_VCPKG"
# hwcodec 的 build.rs 直接读 $VCPKG_ROOT/installed/arm64-ios，因此再准备一个稳定 root。
STABLE_VCPKG_ROOT="$ROOT/.wl-vcpkg-root"
mkdir -p "$STABLE_VCPKG_ROOT/installed"
ln -sfn "$STABLE_VCPKG/arm64-ios" "$STABLE_VCPKG_ROOT/installed/arm64-ios"
export VCPKG_ROOT="$STABLE_VCPKG_ROOT"

rustup target add aarch64-apple-ios >/dev/null 2>&1 || true
cd "$RUSTDESK"
cargo build --locked --features flutter,hwcodec --release --target aarch64-apple-ios --lib

mkdir -p "$ROOT/dist"
cp -f target/aarch64-apple-ios/release/liblibrustdesk.a "$ROOT/dist/liblibrustdesk-ios.a"
echo "iOS engine static lib: $ROOT/dist/liblibrustdesk-ios.a"
