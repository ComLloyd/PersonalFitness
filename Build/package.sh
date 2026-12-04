#!/bin/bash
set -euo pipefail
variant="${1:?Pass Core or Enhanced}"
case "$variant" in
  Core) python3 Build/generate.py ;;
  Enhanced) python3 Build/generate.py --enhanced ;;
  *) exit 2 ;;
esac
out="$PWD/output/$variant"
mkdir -p "$out/Payload"
xcodebuild -project PersonalFitness.xcodeproj -scheme PersonalFitness -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$out/derived" CODE_SIGNING_ALLOWED=NO build
app="$out/Payload/PersonalFitness.app"
ditto "$out/derived/Build/Products/Release-iphoneos/PersonalFitness.app" "$app"
if [[ "$variant" == Enhanced ]]; then
  codesign --force --sign - "$app/PlugIns/WorkoutLive.appex"
  codesign --force --sign - --entitlements Build/Health.entitlements "$app"
  codesign -d --entitlements :- "$app" | plutil -extract com.apple.developer.healthkit raw -o - - >/dev/null || codesign -d --entitlements - "$app" | grep -q 'com.apple.developer.healthkit'
else
  test ! -d "$app/PlugIns/WorkoutLive.appex"
  codesign --force --sign - "$app"
fi
codesign --verify --deep "$app"
(cd "$out" && /usr/bin/zip -qry "../PersonalFitness-$variant.ipa" Payload)
unzip -tq "$PWD/output/PersonalFitness-$variant.ipa"
shasum -a 256 "$PWD/output/PersonalFitness-$variant.ipa"
