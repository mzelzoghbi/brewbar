#!/bin/bash
# Builds, signs, notarises and staples Brewbar.dmg.
#
# Notarisation uses whichever of these is set in the environment:
#   ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID        an App Store Connect API key
#   APPLE_ID, APPLE_ID_PASSWORD, APPLE_TEAM_ID     an Apple ID with an app password
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="Developer ID Application"
OUT="build/package"
DMG="$OUT/Brewbar.dmg"

if [[ -n "${ASC_KEY_PATH:-}" ]]; then
  AUTH=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
elif [[ -n "${APPLE_ID:-}" ]]; then
  AUTH=(--apple-id "$APPLE_ID" --password "$APPLE_ID_PASSWORD" --team-id "$APPLE_TEAM_ID")
else
  echo "No notarisation credentials in the environment. See the top of this script." >&2
  exit 1
fi

# Always start clean: an incremental release build can ship old code.
rm -rf "$OUT"
mkdir -p "$OUT/stage"

xcodegen generate --quiet
xcodebuild -project Brewbar.xcodeproj -scheme Brewbar -configuration Release \
  -destination "generic/platform=macOS" -derivedDataPath "$OUT/derived" -quiet build

APP="$OUT/stage/Brewbar.app"
ditto "$OUT/derived/Build/Products/Release/Brewbar.app" "$APP"
codesign --verify --deep --strict "$APP"
lipo "$APP/Contents/MacOS/Brewbar" -verify_arch arm64 x86_64

notarise() {
  local result id
  result=$(xcrun notarytool submit "$1" "${AUTH[@]}" --wait --timeout 30m --output-format json) || true
  id=$(plutil -extract id raw - <<<"$result" 2>/dev/null || true)
  if [[ "$(plutil -extract status raw - <<<"$result" 2>/dev/null)" != "Accepted" ]]; then
    echo "Notarisation failed: $result" >&2
    [[ -n "$id" ]] && xcrun notarytool log "$id" "${AUTH[@]}" >&2
    exit 1
  fi
}

ln -s /Applications "$OUT/stage/Applications"
hdiutil create -quiet -volname Brewbar -srcfolder "$OUT/stage" -ov -format UDZO "$DMG"
codesign --sign "$IDENTITY" --timestamp "$DMG"
notarise "$DMG"
xcrun stapler staple -q "$DMG"
spctl --assess --type open --context context:primary-signature --verbose "$DMG"
echo "Ready: $DMG"
