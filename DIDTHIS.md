# DIDTHIS.md — Activity & Command Log (`appleTV-remote`)

Chronological log of completed work and exact verification commands executed in this repository.

---

## 2026-12-27 — Phase 0: Full Project & Agentic Development Setup

### Actions Completed
- Inspected existing workspace, empty placeholder docs, `README.md`, and local macOS/Xcode/Swift toolchain (`macOS 27.2.1 arm64`, `Xcode 27.3`, `Swift 6.4.4`, `xcodegen`).
- Researched Apple TV Companion Link (`_companion-link._tcp`), OPACK, HAP TLV8, SRP-6a (`N3072` / `SHA-512`), HID (`_hidC` / `_hidT`), RTI (`_tiStart` / `_tiC`), app management (`_fetchApps` / `_launchApp`), media control (`_mcc`), and tvOS 15+ AirPlay 2 / tunneled MRP architecture.
- Initialized local Git repository (`main`) and created `.gitignore`, `bin/.gitkeep`, `dist/.gitkeep`.
- Authored root living guides: `STACK.md`, expanded `README.md`, `AGENTS.md`, `TODO.md`, `MEMORY.md`, and this `DIDTHIS.md`.
- Authored complete `docs/` suite: `REQUIREMENTS.md` (with full traceability matrix), `ARCHITECTURE.md`, `BOUNDARIES.md`, `DESIGN.md`, `BRAND.md`, and `TESTING.md`.
- Created 4 Mermaid + SVG diagram pairs in `docs/diagrams/`:
  - `system-architecture.{mmd,svg}`
  - `pairing-and-crypto-flow.{mmd,svg}`
  - `discovery-and-session-lifecycle.{mmd,svg}`
  - `ui-window-modes-and-input-routing.{mmd,svg}`
- Created ADR index and 6 ADRs in `docs/decisions/` (`README.md`, `DECISIONS001.md` – `DECISIONS006.md`).
- Created 3 project-local agent skills in `.agents/skills/`: `companion-protocol`, `macos-remote-ui`, and `verify-and-ship`.
- Scaffolded compiling Swift 6 + XcodeGen project:
  - `Package.swift`, `project.yml`
  - `src/AppleTVCore/` (`AppleTVDevice`, `RemoteCommand`, `ConnectionState`, `AppleTVClientProtocol`) — zero UI imports
  - `src/AppleTVRemoteUI/` (`RemoteTheme`, `RemoteShellView`)
  - `src/AppleTVRemoteApp/` (`AppleTVRemoteApp`, `Resources/Info.plist`, `Resources/AppleTVRemote.entitlements`)
  - `src/AppleTVCoreTests/` (`AppleTVCoreTests` using Swift Testing)
  - `scripts/` (`verify.sh`, `generate-xcodeproj.sh`, `build-app.sh`)

### Commands Run
- `git init -b main && touch bin/.gitkeep dist/.gitkeep` → exit 0
- `chmod +x scripts/verify.sh scripts/generate-xcodeproj.sh scripts/build-app.sh` → exit 0
- Markdown & empty-file audit (Python script checking zero empty files and all relative markdown links) → exit 0 (`EMPTY FILES: []`, `BROKEN LINKS: []`, `DOC AUDIT PASS`)
- `./scripts/verify.sh` (first run) → exit 0 (`PASS` required files, 4/4 SVG XML valid, zero UI imports in `AppleTVCore`, `swift build` 6.09s, `swift test` 5/5 passed, `xcodegen generate` succeeded)
- `xcodebuild -project AppleTVRemote.xcodeproj -scheme AppleTVRemote -configuration Debug -derivedDataPath .build/xcode-derived CODE_SIGN_IDENTITY="-" build` (first run) → exit 65 (static frameworks `AppleTVCore` and `AppleTVRemoteUI` required `GENERATE_INFOPLIST_FILE: YES` for code signing)
- Updated `project.yml` to add `GENERATE_INFOPLIST_FILE: YES` to `AppleTVCore` and `AppleTVRemoteUI`
- `./scripts/verify.sh && xcodebuild -project AppleTVRemote.xcodeproj -scheme AppleTVRemote -configuration Debug -derivedDataPath .build/xcode-derived CODE_SIGN_IDENTITY="-" build` → exit 0 (`ALL CHECKS PASSED.`, 5/5 tests passed, `** BUILD SUCCEEDED **`)

---

## 2026-12-27 — Phases 1–9: Full Production Implementation, Testing & Packaging

### Actions Completed
- **Wire-protocol alignment:** Verified Companion Link constants against `postlund/pyatv` (`U_OPACK=0x07`, `E_OPACK=0x08`, empty HKDF salt, `_hidC` inner key `"_hidC"`, `FetchLaunchableApplicationsEvent`, `_touchStart`/`_sessionStart`/`TVRCSessionStart`/`_tiStart`/`_interest` handshake) and updated `docs/ARCHITECTURE.md`, `MEMORY.md`, and `.agents/skills/companion-protocol/SKILL.md`.
- **Phase 1 (`AppleTVCore/Codec` & `Transport`):** Implemented `CompanionFrame`, `CompanionFrameDecoder`, `OPACKCodec` (with `0xA0..0xC4` back-reference interning), `TLV8Codec` (with `>255`-byte fragmentation), `NWTransportChannel`, `MockTransportChannel`, and `CodecTests.swift`. Fixed `ArraySlice` 0-based indexing in `OPACKCodec` UUID decode.
- **Phase 2 (`AppleTVCore/Crypto` & `Security`):** Integrated `adam-fowler/swift-srp` (`2.4.1`, `Crypto.SHA512`), implemented `HAPCrypto`, `CompanionCipher`, `PairSetupClient` (SRP-6a `N3072` M1–M6), `PairVerifyClient` (X25519 + Ed25519 M1–M4), `KeychainCredentialStore` (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), `InMemoryCredentialStore`, `SimulatedAppleTV` test actor, and `CryptoAndPairingTests.swift`.
- **Phases 3–5 (`Discovery` & `Companion`):** Implemented `BonjourDeviceBrowser` (`NWBrowser` + pure `DeviceMerger`), `RTIArchiver` (`NSKeyedArchiver` binary plist decode/encode + `ClipboardSanitizer`), `CompanionClient` actor (full handshake, `_hidC`, `_hidT`, swipe, `_mcc`, RTI, apps, status, wake/sleep, backoff), and `CompanionSessionTests.swift`.
- **Phase 8 (`AirPlayMRP`):** Integrated `apple/swift-protobuf` (`1.44.0`), implemented programmatic `SwiftProtobuf.Message` definitions (`MRPMessages.swift`), `MRPVarintFramer`, `RTSPCodec`, `AirPlayMRPSession` actor (graceful degradation), and `AirPlayMRPTests.swift`.
- **Phases 6–7 (`AppleTVRemoteUI` & `AppleTVRemoteApp`):** Integrated `sindresorhus/KeyboardShortcuts` (`1.17.0`), implemented `RemotePreferences`, `SleepTimerController`, `FeedbackEngine` (haptics + optional synthesized click), `ArtworkCache`, `UpdateChecker`, `KeyboardShortcutRouter`, `ClickpadTrackpadView`, `VolumeScrollCaptureView`, `RemoteSessionStore`, `RemoteMainView`, `CompanionDrawerView`, `MiniRemoteView`, `MenuBarRemoteView`, `PairingSheetView`, `ManualConnectSheetView`, `KeyboardShortcutsSheetView`, `SettingsView`, `MiniRemotePanelController`, `AppleTVRemoteApp`, and `RemoteUITests.swift`.
- **Fixed linker & plist bugs caught by verification:**
  - Exposed `GlobalHotkeyRegistrar` from `AppleTVRemoteUI` and removed duplicate `KeyboardShortcuts` link from `AppleTVRemoteApp` / `AppleTVRemote`.
  - Moved `VolumeScrollCaptureView` behind `+`/`−` hold buttons (without `.allowsHitTesting(false)`) so scroll wheel events reach AppKit reliably.
  - Added `info.properties:` (`NSBonjourServices`, `NSLocalNetworkUsageDescription`, display name, min macOS) to `project.yml` and added an automated `Info.plist` Bonjour assertion inside `scripts/verify.sh`.
- **Phase 9 (Icon, Packaging, Cask):** Generated 10-size `AppIcon.appiconset` via `scripts/generate-app-icon.swift`, updated `scripts/build-app.sh` (`Debug`/`Release`/`Universal`), added `scripts/release-dmg.sh`, added `Casks/appletv-remote.rb`, added `docs/decisions/DECISIONS007.md`, and synced `README.md`, `STACK.md`, `TODO.md`, and `MEMORY.md`.

### Verification Results
- `./scripts/verify.sh` → exit 0 (`ALL CHECKS PASSED.`; 0 warnings; `swift build` clean; **30/30** tests green — 24 `AppleTVCoreTests` + 6 `AppleTVRemoteUITests`; `ruby -c Casks/appletv-remote.rb` Syntax OK; 4/4 SVG XMLs valid; `Info.plist` Bonjour keys verified after `xcodegen`).
- `./scripts/build-app.sh Release` → exit 0 (`** BUILD SUCCEEDED **`; `PlistBuddy` verified `NSBonjourServices`, `NSLocalNetworkUsageDescription`, `CFBundleIconName=AppIcon`, `CFBundleIdentifier=com.tkoresearch.appletv-remote`; `codesign --verify --deep --strict` valid on disk).
- `./scripts/release-dmg.sh 1.0.0` → exit 0 (`** BUILD SUCCEEDED **` Universal; created `dist/AppleTVRemote-1.0.0-universal.dmg`, SHA-256 `66d3efcaccd43e6cfe07f211d45670efee28bee68c6dfd5204275d4aebda1979`).
- Empty-file & relative markdown link audit → exit 0 (`EMPTY FILES: []`, `BROKEN LINKS: []`, `FINAL DOC AUDIT PASS`).

---

## 2026-12-28 — Live Local App Testing & Real-LAN Bug Fixes

### Bugs Caught & Fixed
1. **Launch crash (`EXC_BREAKPOINT` / nil `NSApp`):** `AppleTVRemoteApp.init()` called `NSApp.setActivationPolicy(...)` before `NSApplication` finished initializing (`AppleTVRemote-2026-12-28-150647.ips`). Moved activation policy and `GlobalHotkeyRegistrar` setup into `AppDelegate.applicationDidFinishLaunching(_:)`.
2. **Hardcoded Bonjour host/port:** `BonjourDeviceBrowser` previously faked `name.type.domain:49152`. Added `BonjourServiceResolver` using `dnssd` (`DNSServiceResolve`) to resolve real mDNS host and ephemeral TCP port (e.g., `Living-Room.local.:49153`).
3. **Non-Apple-TV devices & correlation:** Updated `DeviceMerger` to correlate Companion `rpMRtID` with AirPlay `psi` and filter strictly to `AppleTV*` models (excluding Macs `OASIS`/`Becka MBA`, `iPad Pro (2)`, and `50in TCL Roku TV`).
4. **Keychain vs. HAP M6 identity:** Added `accessoryID` to `PairingCredentials` so `Pair-Setup` saves under Bonjour `device.id` and `Pair-Verify` checks the TV's HAP M6 identity.
5. **Duplicate `SRP` link in `AppleTVCoreTests`:** Removed duplicate `package: swift-srp` from `AppleTVCoreTests.dependencies` in `project.yml` so `xcodebuild test` links cleanly.
6. **Test race in `CompanionSessionTests`:** Moved `recordedTouches` assertion behind the ordered `sendMediaControl` FIFO barrier to eliminate a fire-and-forget `_hidT` event timing flake.

### Verification Results
- `dns-sd -B` / `dns-sd -L` (read-only) → detected real Apple TV `Living Room` (`AppleTV6,2`, `Living-Room.local.:49153`, AirPlay `7000`, `osvers=26.6.1`).
- `nc -z -w 3 Living-Room.local 49153` → exit 0 (TCP reachable, passive close — no unsolicited PIN prompt sent).
- `./scripts/verify.sh` → exit 0 (`ALL CHECKS PASSED.`, **32/32** tests passed: 26 `AppleTVCoreTests` + 6 `AppleTVRemoteUITests`).
- `xcodebuild test -project AppleTVRemote.xcodeproj -scheme AppleTVRemote -derivedDataPath .build/xcode-derived CODE_SIGN_IDENTITY="-"` → exit 0.
- `./scripts/build-app.sh Release` → exit 0 (`** BUILD SUCCEEDED **`, signature verified).
- `open -n dist/AppleTVRemote.app` → running cleanly (`PID 56574`), visible window (`AppleTV Remote`, `320×692` at `X=704, Y=199`), **0 new crash reports**.

---

## 2026-12-28 — Public GitHub Repository, Universal DMG Release v1.0.0 & App Store Guide

### Actions Completed
- Created `docs/PRIVACY.md` (App-Store-ready local-only privacy policy) and `docs/RELEASE.md` (Developer ID notarization + Mac App Store checklist covering Guideline 5.2.2 naming, App Sandbox, export compliance, and demo video).
- Added Download & Install section (direct DMG + Homebrew Cask + Gatekeeper note) to `README.md`.
- Rebuilt fresh Universal (`x86_64 arm64`) Release `.app` and `dist/AppleTVRemote-1.0.0-universal.dmg` with all 2026-12-28 fixes (SHA-256: `d2d54a752b75cef9abed607891f2db14b491fcc21417b93a5507306957716aa4`).
- Pinned exact SHA-256 into `Casks/appletv-remote.rb`.
- Committed `main`, created public repo `KevinOBytes/appleTV-remote`, pushed, and published GitHub Release `v1.0.0` with DMG and `.sha256` assets.

---

## 2027-01-02 — Mac App Store Sandboxed Target & Pre-Wired Notarization (Team `499U9GZ6B4`)

### Actions Completed
- Verified local signing state: `TKOResearch LLC` (`499U9GZ6B4`) is signed into Xcode, with 0 `Developer ID Application` / `Apple Distribution` certs currently in Keychain and no `appletv-remote-notary` profile saved yet.
- Added Mac App Store compliance across codebase:
  - `isAppStoreBuild` flag on `RemoteSessionStore` driven by `#if MAC_APP_STORE` — disables `UpdateChecker` and hides update UI (Guideline 2.5.2).
  - Dedicated `AppleTVRemoteAppStore` target (`TKORemoteForAppleTV.app`, `CFBundleDisplayName = "TKO Remote for Apple TV"`, Guideline 5.2.2) with `com.apple.security.app-sandbox = true`, `network.client = true`, `network.server = true`, and `DEVELOPMENT_TEAM = 499U9GZ6B4`.
  - Added `ITSAppUsesNonExemptEncryption = false` and `entitlements.properties` to `project.yml` (fixing XcodeGen overwrite stripping sandbox entitlements!).
  - Upgraded `scripts/build-app.sh` & `scripts/release-dmg.sh` to auto-detect `Developer ID Application` + `appletv-remote-notary`, and added `scripts/archive-appstore.sh`.
  - Expanded `scripts/verify.sh` to assert `Info.plist`, `Info-AppStore.plist`, and App Store sandbox entitlements after `xcodegen`.
  - Added unit test verifying App Store builds disable the external updater (`RemoteUITests.swift`).
  - Updated `docs/RELEASE.md` with exact Team `499U9GZ6B4` commands.

### Verification Results
- `./scripts/verify.sh` → exit 0 (`ALL CHECKS PASSED.`, **33/33** tests green — 26 `AppleTVCoreTests` + 7 `AppleTVRemoteUITests`).
- `xcodebuild -project AppleTVRemote.xcodeproj -scheme AppleTVRemoteAppStore -configuration Release ...` → exit 0 (`** BUILD SUCCEEDED **`).
- `codesign -d --entitlements :-` verified `com.apple.security.app-sandbox = true`, `network.client = true`, `network.server = true`; `PlistBuddy` verified `TKO Remote for Apple TV`, `ITSAppUsesNonExemptEncryption = false`, and `NSBonjourServices`.
- Sandboxed launch test (`open -n .../TKORemoteForAppleTV.app`) → running cleanly (`PID 7569`), **0 new crash reports**.
- `./scripts/archive-appstore.sh` (`-allowProvisioningUpdates`) → exit 0 (`** ARCHIVE SUCCEEDED **`). Xcode automatically created `Apple Development: KEVIN MICHAEL OCONHOR (K4M6KFYRAW)` for Team `499U9GZ6B4` and produced Universal (`x86_64 arm64`) archive `dist/TKORemoteForAppleTV.xcarchive` (`com.tkoresearch.appletv-remote`, v1.0.0 build 2). `Developer ID Application` cert and `appletv-remote-notary` profile are still absent from Keychain.
- Added `scripts/ExportOptions-AppStore.plist` (`destination=upload`, `method=app-store-connect`, `signingStyle=automatic`, `teamID=499U9GZ6B4`, `uploadSymbols=true`) and an optional `--upload` flag to `scripts/archive-appstore.sh`.
- `xcodebuild -exportArchive -archivePath dist/TKORemoteForAppleTV.xcarchive -exportOptionsPlist scripts/ExportOptions-AppStore.plist -exportPath .build/appstore-export -allowProvisioningUpdates` → exit 0 (`** EXPORT SUCCEEDED **`, `Uploaded AppleTVRemoteAppStore`, `TKORemoteForAppleTV.pkg` v1.0.0 build 2 accepted for App Store Connect processing). Note: two non-fatal `Upload Symbols Failed` warnings for `A` (UUIDs `[BBA7468A-208C-3363-93F6-8ED62968AA11, 0BD52216-065F-31B4-8600-FE6E6103E1BD]` and `[266A14D7-C2AC-326C-8E69-398D7BA954A3, 3BDD7874-0A44-3941-B96F-E2CFB90F22F4]`).
- Added `docs/APP_STORE_METADATA.md` with copy-ready, character-limit-checked App Store Connect listing fields (name, subtitle, promo text, keywords, description, URLs, privacy, export compliance, and App Review notes).
- Fixed `utilityStrip` status/keyboard pill wrapping (`"Conn\nected"` → single-line `"Connected"`) in `src/AppleTVRemoteUI/Views/RemoteMainView.swift` (`HStack(spacing: 8)`, `Spacer(minLength: 4)`, `.lineLimit(1)`, `.fixedSize(horizontal: true, vertical: false)`).
- Added opt-in screenshot generator test `src/AppleTVRemoteUITests/AppStoreScreenshotGeneratorTests.swift` (guarded by `GENERATE_APPSTORE_SCREENSHOTS=1`) and generated 4 visually inspected, opaque RGB `2560×1600` PNGs in `dist/appstore-assets/screenshots/` (`sips` verified `hasAlpha: no`).
