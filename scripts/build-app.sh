#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-Debug}" # Debug | Release | Universal
VERSION="${VERSION:-}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# Auto-detect Developer ID Application cert when AUTO_SIGN=1 and unset
SIGN_IDENTITY="${DEVELOPER_ID_APPLICATION:-}"
if [[ -z "$SIGN_IDENTITY" && "${AUTO_SIGN:-0}" == "1" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -n 1 || true)"
fi
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="-"
fi

./scripts/generate-xcodeproj.sh

DERIVED_DATA="$ROOT_DIR/.build/xcode-derived"
mkdir -p "$ROOT_DIR/dist"

BUILD_ARGS=(
  -project AppleTVRemote.xcodeproj
  -scheme AppleTVRemote
  -derivedDataPath "$DERIVED_DATA"
  CODE_SIGN_IDENTITY="$SIGN_IDENTITY"
  CODE_SIGN_STYLE=Manual
)

if [[ -n "$VERSION" ]]; then
  BUILD_ARGS+=(MARKETING_VERSION="$VERSION")
fi

if [[ "$SIGN_IDENTITY" != "-" ]]; then
  echo "Signing with Developer ID: $SIGN_IDENTITY"
  BUILD_ARGS+=(ENABLE_HARDENED_RUNTIME=YES OTHER_CODE_SIGN_FLAGS="--timestamp")
fi

if [[ "$MODE" == "Universal" ]]; then
  CONFIG="Release"
  BUILD_ARGS+=(-configuration "$CONFIG" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build)
else
  CONFIG="$MODE"
  BUILD_ARGS+=(-configuration "$CONFIG" build)
fi

xcodebuild "${BUILD_ARGS[@]}"

APP_SRC="$DERIVED_DATA/Build/Products/$CONFIG/AppleTVRemote.app"
APP_DST="$ROOT_DIR/dist/AppleTVRemote.app"

rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" \
    --entitlements "$ROOT_DIR/src/AppleTVRemoteApp/Resources/AppleTVRemote.entitlements" \
    "$APP_DST"
fi
codesign --verify --deep --strict "$APP_DST"
echo "Built and verified macOS app bundle at: $APP_DST ($MODE, identity: $SIGN_IDENTITY)"
