#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> [1/7] Checking required project & documentation files..."
REQUIRED_FILES=(
  "README.md"
  "AGENTS.md"
  "STACK.md"
  "TODO.md"
  "DIDTHIS.md"
  "MEMORY.md"
  "Package.swift"
  "project.yml"
  "Casks/appletv-remote.rb"
  "docs/REQUIREMENTS.md"
  "docs/ARCHITECTURE.md"
  "docs/BOUNDARIES.md"
  "docs/DESIGN.md"
  "docs/BRAND.md"
  "docs/TESTING.md"
  "docs/decisions/README.md"
  "src/AppleTVRemoteApp/Resources/Info.plist"
  "src/AppleTVRemoteApp/Resources/AppleTVRemote.entitlements"
)
for file in "${REQUIRED_FILES[@]}"; do
  if [[ ! -s "$file" ]]; then
    echo "FAIL: Missing or empty required file: $file" >&2
    exit 1
  fi
done
echo "PASS: All required files present and non-empty."

echo "==> [2/7] Validating SVG diagrams as well-formed XML..."
python3 - <<'PY'
import glob, sys, xml.etree.ElementTree as ET
svgs = sorted(glob.glob("docs/diagrams/*.svg"))
if not svgs:
    print("FAIL: No SVG diagrams found in docs/diagrams/", file=sys.stderr)
    sys.exit(1)
for path in svgs:
    ET.parse(path)
    print(f"  OK: {path}")
PY

echo "==> [3/7] Enforcing AppleTVCore module boundary (zero UI imports)..."
if grep -rnE '^\s*import\s+(SwiftUI|AppKit|UIKit|AVFoundation|Carbon)\b' src/AppleTVCore/; then
  echo "FAIL: Forbidden UI/App import detected in src/AppleTVCore/" >&2
  exit 1
fi
echo "PASS: AppleTVCore has zero forbidden imports."

echo "==> [4/7] Validating Homebrew Cask syntax..."
if command -v ruby >/dev/null 2>&1; then
  ruby -c Casks/appletv-remote.rb
else
  echo "WARN: ruby not installed; skipping Cask syntax check." >&2
fi

echo "==> [5/7] Running swift build..."
swift build

echo "==> [6/7] Running swift test..."
swift test

echo "==> [7/7] Validating XcodeGen spec (project.yml)..."
if command -v xcodegen >/dev/null 2>&1; then
  xcodegen generate --spec project.yml
  for plist in src/AppleTVRemoteApp/Resources/Info.plist src/AppleTVRemoteApp/Resources/Info-AppStore.plist; do
    /usr/libexec/PlistBuddy -c "Print :NSBonjourServices" "$plist" | grep -q "_companion-link._tcp"
    /usr/libexec/PlistBuddy -c "Print :NSLocalNetworkUsageDescription" "$plist" >/dev/null
    ENC="$(/usr/libexec/PlistBuddy -c "Print :ITSAppUsesNonExemptEncryption" "$plist")"
    if [[ "$ENC" != "false" ]]; then
      echo "FAIL: $plist must set ITSAppUsesNonExemptEncryption = false" >&2
      exit 1
    fi
  done
  APPSTORE_NAME="$(/usr/libexec/PlistBuddy -c "Print :CFBundleDisplayName" src/AppleTVRemoteApp/Resources/Info-AppStore.plist)"
  if [[ "$APPSTORE_NAME" != "TKO Remote for Apple TV" ]]; then
    echo "FAIL: Info-AppStore.plist CFBundleDisplayName mismatch: $APPSTORE_NAME" >&2
    exit 1
  fi
  SANDBOX="$(/usr/libexec/PlistBuddy -c "Print :com.apple.security.app-sandbox" src/AppleTVRemoteApp/Resources/AppleTVRemote-AppStore.entitlements)"
  if [[ "$SANDBOX" != "true" ]]; then
    echo "FAIL: App Store entitlements must enable com.apple.security.app-sandbox" >&2
    exit 1
  fi
  echo "PASS: Info.plist, Info-AppStore.plist, and App Store sandbox entitlements verified after xcodegen."
else
  echo "WARN: xcodegen not installed; skipping project generation." >&2
fi

if command -v swiftlint >/dev/null 2>&1; then
  echo "==> [Optional] Running swiftlint..."
  swiftlint lint --strict
else
  echo "==> [Optional] swiftlint not installed; skipping."
fi

echo "ALL CHECKS PASSED."
