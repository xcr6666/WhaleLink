#!/bin/bash
# 构建 iOS 包（需要完整 Xcode + iOS runtime + CocoaPods）。
# 默认：模拟器包；若 dist/liblibrustdesk-ios-sim.a 存在则链接独立引擎。
# 设备包（真机 arm64，含独立引擎）：
#   先运行 scripts/build-ios-engine.sh 生成 dist/liblibrustdesk-ios.a，
#   再运行 scripts/build-ios.sh --device
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$HOME/Downloads/Xcode.app/Contents/Developer}"
export PATH="/opt/homebrew/bin:$PATH"
DEVICE=0
if [ "${1:-}" = "--device" ]; then
  DEVICE=1
  shift
fi
BUILD_DIR="/tmp/wl_flutter_ios_build_$$"
mkdir -p "$BUILD_DIR"
rsync -a --exclude build --exclude .dart_tool "$ROOT/app/" "$BUILD_DIR/"
cd "$BUILD_DIR"

ENGINE=0
TARGET_FLAGS=""
if [ "$DEVICE" = "1" ]; then
  if [ ! -f "$ROOT/dist/liblibrustdesk-ios.a" ]; then
    echo "缺少 dist/liblibrustdesk-ios.a，请先运行 scripts/build-ios-engine.sh"; exit 1
  fi
  ENGINE=1
  mkdir -p ios/Runner/Frameworks
  cp -f "$ROOT/dist/liblibrustdesk-ios.a" ios/Runner/Frameworks/liblibrustdesk.a
  cp -f "$ROOT/.vcpkg-ios-installed/arm64-ios/lib/libjpeg.a" ios/Runner/Frameworks/libjpeg.a
  SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
  TARGET_FLAGS="-arch arm64 -miphoneos-version-min=15.0 -isysroot $SDK"
elif [ -f "$ROOT/dist/liblibrustdesk-ios-sim.a" ]; then
  ENGINE=1
  mkdir -p ios/Runner/Frameworks
  cp -f "$ROOT/dist/liblibrustdesk-ios-sim.a" ios/Runner/Frameworks/liblibrustdesk.a
  cp -f "$ROOT/.vcpkg-ios-sim-installed/arm64-ios/lib/libjpeg.a" ios/Runner/Frameworks/libjpeg.a
  SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
  TARGET_FLAGS="-arch arm64 -mios-simulator-version-min=15.0 -isysroot $SDK"
fi

if [ "$ENGINE" = "1" ]; then
  clang $TARGET_FLAGS -c ios/Runner/wl_sc_stub.c -o "$BUILD_DIR/wl_sc_stub.o"
  ar rcs ios/Runner/Frameworks/libwlstub.a "$BUILD_DIR/wl_sc_stub.o"
  printf '\n#include "Engine.xcconfig"\n' >> ios/Flutter/Debug.xcconfig
  printf '\n#include "Engine.xcconfig"\n' >> ios/Flutter/Release.xcconfig
fi

flutter pub get --offline || flutter pub get
if [ "$DEVICE" = "1" ]; then
  flutter build ios --no-codesign --no-pub "$@"
  APP="$BUILD_DIR/build/ios/iphoneos/Runner.app"
  mkdir -p "$ROOT/dist"
  rm -f "$ROOT/dist/WhaleLink-iOS-device-unsigned.zip"
  ditto -c -k --keepParent "$APP" "$ROOT/dist/WhaleLink-iOS-device-unsigned.zip"
  IPA_DIR="/tmp/wl_ipa_build_$$"
  rm -rf "$IPA_DIR"
  mkdir -p "$IPA_DIR/Payload"
  cp -R "$APP" "$IPA_DIR/Payload/Runner.app"
  rm -f "$ROOT/dist/WhaleLink-iOS-device-unsigned.ipa"
  (cd "$IPA_DIR" && zip -qry "$ROOT/dist/WhaleLink-iOS-device-unsigned.ipa" Payload)
  rm -rf "$IPA_DIR"
  echo "iOS device app (unsigned): $APP"
  echo "ZIP: $ROOT/dist/WhaleLink-iOS-device-unsigned.zip"
  echo "IPA: $ROOT/dist/WhaleLink-iOS-device-unsigned.ipa"
else
  if [ "$ENGINE" = "1" ]; then
    flutter build ios --simulator --config-only --no-pub
    xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug \
      -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath "$BUILD_DIR/build/ios/DerivedData" \
      ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build
    APP="$BUILD_DIR/build/ios/DerivedData/Build/Products/Debug-iphonesimulator/Runner.app"
  else
    flutter build ios --simulator --no-codesign --no-pub "$@"
    APP="$BUILD_DIR/build/ios/iphonesimulator/Runner.app"
  fi
  mkdir -p "$ROOT/dist"
  rm -f "$ROOT/dist/WhaleLink-iOS-Simulator.zip"
  ditto -c -k --keepParent "$APP" "$ROOT/dist/WhaleLink-iOS-Simulator.zip"
  echo "iOS simulator app: $APP"
  echo "ZIP: $ROOT/dist/WhaleLink-iOS-Simulator.zip"
fi
