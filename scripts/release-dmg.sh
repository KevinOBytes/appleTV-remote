#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-1.0.0}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

./scripts/build-app.sh Universal

APP_PATH="$ROOT_DIR/dist/AppleTVRemote.app"
DMG_NAME="AppleTVRemote-${VERSION}-universal.dmg"
DMG_PATH="$ROOT_DIR/dist/$DMG_NAME"
STAGE_DIR="$ROOT_DIR/.build/dmg-stage"

rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR"
cp -R "$APP_PATH" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "AppleTV Remote" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$STAGE_DIR"

if [[ -n "${DEVELOPER_ID_APPLICATION:-}" ]]; then
  codesign --force --timestamp --sign "$DEVELOPER_ID_APPLICATION" "$DMG_PATH"
  if [[ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
  else
    echo "NOTE: NOTARY_KEYCHAIN_PROFILE not set; skipping notarization."
  fi
else
  echo "NOTE: DEVELOPER_ID_APPLICATION not set; created ad-hoc signed universal DMG."
fi

shasum -a 256 "$DMG_PATH" | tee "$DMG_PATH.sha256"
echo "Packaged universal DMG at: $DMG_PATH"
