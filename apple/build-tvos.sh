#!/bin/sh
set -eu

platform=${1:-tvos}
case "$platform" in
  tvos) sdk=appletvos; rust_target=aarch64-apple-tvos ;;
  simulator) sdk=appletvsimulator; rust_target=aarch64-apple-tvos-sim ;;
  *) echo "Usage: $0 {tvos|simulator}" >&2; exit 2 ;;
esac
: "${HEXENWAIL_SRC:?Set HEXENWAIL_SRC to the patched Hexenwail source}"
: "${HEXENWAIL_DATA:?Set HEXENWAIL_DATA to the data1 directory}"
: "${SHADERCROSS:?Set SHADERCROSS to the shadercross executable}"
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
sdl=${SDL_SOURCE_DIR:-${BRENDER_ROOT:-$HOME/code/BRender}/vendor/SDL}
build="$root/build/hexenwail-package-$platform"
app="$build/bin/hexenwail.app"
[ -f "$HEXENWAIL_DATA/pak0.pak" ] || { echo "Missing data1/pak0.pak" >&2; exit 1; }
RUSTUP_TOOLCHAIN=${RUSTUP_TOOLCHAIN:-stable}; export RUSTUP_TOOLCHAIN
cmake -S "$HEXENWAIL_SRC/engine" -B "$build" -G Ninja \
  -DCMAKE_SYSTEM_NAME=tvOS -DCMAKE_OSX_SYSROOT="$sdk" \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 \
  -DTARGET_OS=tvos -DSDL_SOURCE_DIR="$sdl" \
  -DRUST_TARGET="$rust_target" -DSHADERCROSS="$SHADERCROSS" \
  -DUSE_SDL_GPU=ON -DBUILD_DEDICATED=OFF
cmake --build "$build" --target hexenwail --parallel 8
mkdir -p "$app/data1"
cp -R "$HEXENWAIL_DATA/". "$app/data1/"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier com.dillonjones.hexenwail' \
  -c 'Set :CFBundleName Hexenwail' -c 'Set :CFBundleVersion 3' \
  -c 'Set :CFBundleShortVersionString 0.1' "$app/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleDisplayName string Hexenwail' "$app/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :UIApplicationSupportsIndirectInputEvents bool true' "$app/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :LSRequiresIPhoneOS bool true' "$app/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :MinimumOSVersion string 17.0' "$app/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :UIDeviceFamily array' -c 'Add :UIDeviceFamily:0 integer 3' "$app/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :CFBundleSupportedPlatforms array' -c "Add :CFBundleSupportedPlatforms:0 string $( [ "$platform" = tvos ] && echo AppleTVOS || echo AppleTVSimulator )" "$app/Info.plist" 2>/dev/null || true
python3 "$root/apple/tvos-icon.py" "$HEXENWAIL_SRC/engine/resource/hexen2.icns" "$build/Assets.xcassets"
xcrun actool "$build/Assets.xcassets" --compile "$app" --platform "$sdk" \
  --target-device tv --minimum-deployment-target 17.0 --app-icon AppIcon \
  --output-partial-info-plist "$build/icon-info.plist" --warnings --errors
python3 - "$app/Info.plist" "$build/icon-info.plist" <<'PYTHON'
import plistlib, sys
from pathlib import Path
info, partial = map(Path, sys.argv[1:])
values = plistlib.loads(info.read_bytes())
icons = plistlib.loads(partial.read_bytes())
if not icons.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon"):
    raise SystemExit("actool produced no primary tvOS icon")
values.pop("CFBundleIconFile", None)
values.update(icons)
values["GCSupportedGameControllers"] = [{"ProfileName": "ExtendedGamepad"}]
values["GCSupportsControllerUserInteraction"] = True
info.write_bytes(plistlib.dumps(values))
PYTHON
if [ "$platform" = simulator ]; then
  codesign --force --sign - "$app"
else
  echo "Device app requires an Apple TV development provisioning profile for com.dillonjones.hexenwail." >&2
fi
printf '%s\n' "$app"
