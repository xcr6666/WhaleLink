#!/bin/bash
# 构建 RustDesk Android arm64 独立引擎（aarch64-linux-android），并安装到 app jniLibs。
# 需要：Android NDK、Rust aarch64-linux-android target、cargo-ndk、vcpkg（arm64-android）。
# 产物：standalone/dist/librustdesk-android-arm64.so 与 app/android/app/src/main/jniLibs/arm64-v8a/
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUSTDESK="$ROOT/rustdesk"
export PATH="$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_NDK_HOME="${ANDROID_NDK_HOME:-$ANDROID_HOME/ndk/28.2.13676358}"
export ANDROID_NDK_ROOT="$ANDROID_NDK_HOME"
VCPKG_BIN_ROOT="${VCPKG_ROOT:-$HOME/vcpkg}"

STABLE_VCPKG="$ROOT/.vcpkg-android-installed"
if [ ! -d "$STABLE_VCPKG/arm64-android/lib" ]; then
  echo "Installing RustDesk vcpkg dependencies for arm64-android..."
  (cd "$RUSTDESK" && "$VCPKG_BIN_ROOT/vcpkg" install --triplet arm64-android --x-install-root="$VCPKG_BIN_ROOT/installed")
  mkdir -p "$STABLE_VCPKG"
  cp -R "$VCPKG_BIN_ROOT/installed/arm64-android" "$STABLE_VCPKG/"
fi
# hwcodec 的 build.rs 直接读 $VCPKG_ROOT/installed/arm64-android。
STABLE_VCPKG_ROOT="$ROOT/.wl-vcpkg-android-root"
mkdir -p "$STABLE_VCPKG_ROOT/installed"
ln -sfn "$STABLE_VCPKG/arm64-android" "$STABLE_VCPKG_ROOT/installed/arm64-android"
export VCPKG_ROOT="$STABLE_VCPKG_ROOT"
export VCPKG_INSTALLED_ROOT="$STABLE_VCPKG_ROOT/installed"

rustup target add aarch64-linux-android >/dev/null 2>&1 || true
if ! cargo ndk --version >/dev/null 2>&1; then
  cargo install cargo-ndk --locked
fi
cd "$RUSTDESK"
cargo ndk --platform 21 --target aarch64-linux-android build --locked --release --features flutter,hwcodec --lib
mkdir -p "$ROOT/dist"
cp -f target/aarch64-linux-android/release/liblibrustdesk.so "$ROOT/dist/librustdesk-android-arm64.so"
mkdir -p "$ROOT/app/android/app/src/main/jniLibs/arm64-v8a"
cp -f "$ROOT/dist/librustdesk-android-arm64.so" "$ROOT/app/android/app/src/main/jniLibs/arm64-v8a/librustdesk.so"
cp -f "$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$ROOT/app/android/app/src/main/jniLibs/arm64-v8a/"
echo "Android engine: $ROOT/dist/librustdesk-android-arm64.so"
