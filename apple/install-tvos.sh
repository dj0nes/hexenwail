#!/bin/sh
set -eu
: "${TVOS_PROFILE:?Set TVOS_PROFILE to the Hexenwail tvOS development provisioning profile}"
: "${TVOS_DEVICE:?Set TVOS_DEVICE to the paired Apple TV device identifier}"
: "${TVOS_IDENTITY:?Set TVOS_IDENTITY to the Apple Development signing identity}"
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
app="$root/build/hexenwail-package-tvos/bin/hexenwail.app"
[ -f "$app/hexenwail" ] || { echo "Build the tvOS app first" >&2; exit 1; }
if [ ! -s "$app/Assets.car" ]; then
  echo "Missing compiled tvOS icon assets. Installing this build caused HeadBoard to crash on Living RUM." >&2
  exit 1
fi
python3 - "$app" <<'VERIFY'
import json, plistlib, subprocess, sys
from pathlib import Path

bundle = Path(sys.argv[1])
info = plistlib.loads((bundle / "Info.plist").read_bytes())
name = info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon")
assets = json.loads(subprocess.check_output(["xcrun", "assetutil", "--info", bundle / "Assets.car"]))
if not name or not any(a.get("AssetType") == "ImageStack" and a.get("Name") == name for a in assets):
    raise SystemExit("The tvOS primary icon does not resolve to a compiled image stack.")
VERIFY
profile=$(mktemp -t hexenwail-profile.XXXXXX)
entitlements=$(mktemp -t hexenwail-entitlements.XXXXXX)
trap 'rm -f "$profile" "$entitlements"' EXIT HUP INT TERM
openssl cms -verify -inform DER -in "$TVOS_PROFILE" -noverify -out "$profile" 2>/dev/null
python3 - "$profile" "$entitlements" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as f:
    profile = plistlib.load(f)
entitlements = profile['Entitlements']
if not entitlements.get('application-identifier', '').endswith('.com.dillonjones.hexenwail'):
    raise SystemExit('Profile does not authorize com.dillonjones.hexenwail')
if 'tvOS' not in profile.get('Platform', []):
    raise SystemExit('Profile does not authorize tvOS')
with open(sys.argv[2], 'wb') as f:
    plistlib.dump(entitlements, f)
PY
cp "$TVOS_PROFILE" "$app/embedded.mobileprovision"
codesign --force --sign "$TVOS_IDENTITY" --entitlements "$entitlements" "$app"
codesign --verify --strict "$app"
xcrun devicectl device install app --device "$TVOS_DEVICE" "$app"
