#!/bin/bash
# 为 iOS 模拟器（arm64-apple-ios-sim）重建 libvpx.a。
# vcpkg 的 arm64-ios-simulator libvpx 实际按 iphoneos SDK 编译，链接模拟器会报平台不匹配。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$HOME/Downloads/Xcode.app/Contents/Developer}"
export PATH="/opt/homebrew/bin:$PATH"
SRC="$(find "$HOME/vcpkg/buildtrees/libvpx/src" -maxdepth 2 -name configure | head -1 | xargs dirname)"
if [ -z "$SRC" ]; then echo "libvpx source not found under ~/vcpkg/buildtrees"; exit 1; fi
WORK=/tmp/wl_libvpx_sim_src
BUILD=/tmp/wl_libvpx_sim_build
rm -rf "$WORK" "$BUILD"
cp -R "$SRC" "$WORK"
python3 - "$WORK" <<'PY'
import sys
root=sys.argv[1]
p=root+'/configure'
s=open(p).read()
s=s.replace('all_platforms="${all_platforms} arm64-darwin-gcc"', 'all_platforms="${all_platforms} arm64-darwin-gcc"\nall_platforms="${all_platforms} arm64-iphonesimulator-gcc"')
open(p,'w').write(s)
p=root+'/build/make/configure.sh'
s=open(p).read()
s=s.replace('''    *-iphonesimulator-*)
      add_cflags  "-miphoneos-version-min=${IOS_VERSION_MIN}"
      add_ldflags "-miphoneos-version-min=${IOS_VERSION_MIN}"''','''    *-iphonesimulator-*)
      add_cflags  "-mios-simulator-version-min=${IOS_VERSION_MIN}"
      add_ldflags "-mios-simulator-version-min=${IOS_VERSION_MIN}"''')
s=s.replace('''        iphonesimulator)
          add_asflags -f macho${bits}
          enabled x86 && sim_arch="-arch i386" || sim_arch="-arch x86_64"''','''        iphonesimulator)
          add_asflags -f macho${bits}
          if enabled arm64; then
            sim_arch="-arch arm64"
          elif enabled x86; then
            sim_arch="-arch i386"
          else
            sim_arch="-arch x86_64"
          fi''')
open(p,'w').write(s)
PY
mkdir -p "$BUILD"
cd "$BUILD"
export CC="$(xcrun --sdk iphonesimulator --find clang)"
export CXX="$(xcrun --sdk iphonesimulator --find clang++)"
export AR="$(xcrun --sdk iphonesimulator --find ar)"
export AS="$(xcrun --sdk iphonesimulator --find as)"
export LD="$(xcrun --sdk iphonesimulator --find clang)"
export STRIP="$(xcrun --sdk iphonesimulator --find strip)"
"$WORK/configure" --target=arm64-iphonesimulator-gcc --disable-shared --enable-static \
  --disable-examples --disable-tools --disable-docs --disable-unit-tests --disable-webm-io --disable-libyuv
make -j8
DEST="$ROOT/.vcpkg-ios-sim-installed/arm64-ios/lib"
mkdir -p "$DEST"
cp -f libvpx.a "$DEST/libvpx.a"
echo "simulator libvpx.a installed: $DEST/libvpx.a"
