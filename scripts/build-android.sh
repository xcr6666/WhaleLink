#!/bin/bash
# 构建 Android arm64 APK（共享 Flutter UI）。
# 若 dist/librustdesk-android-arm64.so 存在，会先复制到 app jniLibs，再打包真实引擎 APK。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/temurin-17/Contents/Home}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:/opt/homebrew/bin:$PATH"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
if [ -f "$ROOT/dist/librustdesk-android-arm64.so" ]; then
  mkdir -p "$ROOT/app/android/app/src/main/jniLibs/arm64-v8a"
  cp -f "$ROOT/dist/librustdesk-android-arm64.so" "$ROOT/app/android/app/src/main/jniLibs/arm64-v8a/librustdesk.so"
fi
cd "$ROOT/app"
flutter pub get
flutter build apk --release --target-platform android-arm64 "$@"
APK="$ROOT/app/build/app/outputs/flutter-apk/app-release.apk"
mkdir -p "$ROOT/dist"
cp "$APK" "$ROOT/dist/WhaleLink-Android-arm64.apk"
echo "APK: $ROOT/dist/WhaleLink-Android-arm64.apk"
