#!/bin/bash
# 构建 RustDesk iOS 模拟器（arm64-apple-ios-sim）独立引擎静态库。
# 前置：
#   - vendor/libsodium-sys 已补 aarch64-apple-ios-sim 分支；
#   - vendor/coreaudio-sys 已补 bindgen 模拟器 triple；
#   - standalone/.vcpkg-ios-sim-installed/arm64-ios 已放好模拟器依赖（vcpkg arm64-ios-simulator）。
# 若链接报 libvpx 平台不匹配，先运行 scripts/build-ios-libvpx-sim.sh 重建模拟器 libvpx.a。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUSTDESK="$ROOT/rustdesk"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$HOME/Downloads/Xcode.app/Contents/Developer}"
export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-15.0}"
export PATH="/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"
export VCPKG_INSTALLED_ROOT="$ROOT/.vcpkg-ios-sim-installed"
VCPKG_SIM_ROOT="/tmp/wl_vcpkg_sim_root"
mkdir -p "$VCPKG_SIM_ROOT/installed"
ln -sfn "$ROOT/.vcpkg-ios-sim-installed/arm64-ios" "$VCPKG_SIM_ROOT/installed/arm64-ios"
export VCPKG_ROOT="$VCPKG_SIM_ROOT"
SIMSDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
export BINDGEN_EXTRA_CLANG_ARGS="--target=arm64-apple-ios-simulator -isysroot $SIMSDK"
rustup target add aarch64-apple-ios-sim >/dev/null 2>&1 || true
cd "$RUSTDESK"
cargo build --lib --release --target aarch64-apple-ios-sim --features "flutter,hwcodec"
mkdir -p "$ROOT/dist"
cp -f target/aarch64-apple-ios-sim/release/liblibrustdesk.a "$ROOT/dist/liblibrustdesk-ios-sim.a"
echo "iOS simulator engine static lib: $ROOT/dist/liblibrustdesk-ios-sim.a"
