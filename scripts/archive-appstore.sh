#!/usr/bin/env bash
set -euo pipefail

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
echo "Open in Xcode Organizer to validate & upload to App Store Connect:"
echo "  open \"$ARCHIVE_PATH\""
