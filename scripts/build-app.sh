#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-Debug}" # Debug | Release | Universal
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

./scripts/generate-xcodeproj.sh

DERIVED_DATA="$ROOT_DIR/.build/xcode-derived"
mkdir -p "$ROOT_DIR/dist"

if [[ "$MODE" == "Universal" ]]; then
  CONFIG="Release"
  xcodebuild \
    -project AppleTVRemote.xcodeproj \
    -scheme AppleTVRemote \
    -configuration "$CONFIG" \
    -derivedDataPath "$DERIVED_DATA" \
    ARCHS="arm64 x86_64" \
    ONLY_ACTIVE_ARCH=NO \
    CODE_SIGN_IDENTITY="${DEVELOPER_ID_APPLICATION:--}" \
    build
else
  CONFIG="$MODE"
  xcodebuild \
    -project AppleTVRemote.xcodeproj \
    -scheme AppleTVRemote \
    -configuration "$CONFIG" \
    -derivedDataPath "$DERIVED_DATA" \
    CODE_SIGN_IDENTITY="${DEVELOPER_ID_APPLICATION:--}" \
    build
fi

APP_SRC="$DERIVED_DATA/Build/Products/$CONFIG/AppleTVRemote.app"
APP_DST="$ROOT_DIR/dist/AppleTVRemote.app"

rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"
codesign --verify --deep --strict "$APP_DST"
echo "Built and verified macOS app bundle at: $APP_DST ($MODE)"
