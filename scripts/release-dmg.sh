#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-1.0.0}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# Auto-detect Developer ID Application cert from Keychain if env var not passed
SIGN_IDENTITY="${DEVELOPER_ID_APPLICATION:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -n 1 || true)"
fi
NOTARY_PROFILE="${NOTARY_KEYCHAIN_PROFILE:-appletv-remote-notary}"

VERSION="$VERSION" DEVELOPER_ID_APPLICATION="$SIGN_IDENTITY" AUTO_SIGN=1 ./scripts/build-app.sh Universal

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

if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "Signing DMG with: $SIGN_IDENTITY"
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"

  if security find-generic-password -s "com.apple.gke.notary.tool.saved-creds.${NOTARY_PROFILE}" >/dev/null 2>&1; then
    echo "Submitting DMG for Apple notarization (profile: $NOTARY_PROFILE)..."
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"
    echo "SUCCESS: DMG signed, notarized, and stapled!"
  else
    echo "NOTE: Notary profile '$NOTARY_PROFILE' not found in Keychain. Store it once with:"
    echo "  xcrun notarytool store-credentials \"$NOTARY_PROFILE\" --apple-id \"<apple-id>\" --team-id \"499U9GZ6B4\" --password \"<app-specific-password>\""
  fi
else
  echo "NOTE: No 'Developer ID Application' certificate found in Keychain for Team 499U9GZ6B4 (TKOResearch LLC)."
  echo "  Add it in Xcode -> Settings -> Accounts -> Manage Certificates... -> + -> Developer ID Application"
  echo "  Created ad-hoc signed universal DMG for now."
fi

shasum -a 256 "$DMG_PATH" | tee "$DMG_PATH.sha256"
echo "Packaged universal DMG at: $DMG_PATH"
