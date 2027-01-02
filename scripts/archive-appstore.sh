#!/usr/bin/env bash
set -euo pipefail

UPLOAD=0
for arg in "$@"; do
  case "$arg" in
    --upload)
      UPLOAD=1
      ;;
    *)
      echo "Usage: $0 [--upload]" >&2
      exit 1
      ;;
  esac
done

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

./scripts/generate-xcodeproj.sh

ARCHIVE_PATH="$ROOT_DIR/dist/TKORemoteForAppleTV.xcarchive"
rm -rf "$ARCHIVE_PATH"
mkdir -p "$ROOT_DIR/dist"

echo "==> Archiving sandboxed Mac App Store target (AppleTVRemoteAppStore, Team 499U9GZ6B4)..."
xcodebuild \
  -project AppleTVRemote.xcodeproj \
  -scheme AppleTVRemoteAppStore \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
  archive

echo "Archive created at: $ARCHIVE_PATH"

if [[ "$UPLOAD" -eq 1 ]]; then
  EXPORT_OPTIONS="$ROOT_DIR/scripts/ExportOptions-AppStore.plist"
  EXPORT_PATH="$ROOT_DIR/.build/appstore-export"
  rm -rf "$EXPORT_PATH"
  echo "==> Uploading archive to App Store Connect..."
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportOptionsPlist "$EXPORT_OPTIONS" \
    -exportPath "$EXPORT_PATH" \
    -allowProvisioningUpdates
else
  echo "Upload to App Store Connect with:"
  echo "  $0 --upload"
  echo "Or open in Xcode Organizer:"
  echo "  open \"$ARCHIVE_PATH\""
fi
