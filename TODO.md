# Project TODO & Milestone Tracker (`appleTV-remote`)

Track implementation progress for **AppleTV Remote** (native macOS Swift 6 / SwiftUI / AppKit app). All automated software phases (0–9) are complete and tested; remaining unchecked items require physical Apple TV hardware or Apple Developer signing credentials.

---

## Phase 0 — Project Setup & Agentic Readiness
- [x] Initialize local Git repository (`main`) and `.gitignore`
- [x] Create `STACK.md`, `README.md`, `AGENTS.md`, `TODO.md`, `MEMORY.md`, `DIDTHIS.md`
- [x] Author complete `docs/` suite (`REQUIREMENTS.md`, `ARCHITECTURE.md`, `BOUNDARIES.md`, `DESIGN.md`, `BRAND.md`, `TESTING.md`)
- [x] Create 4 Mermaid + SVG diagram pairs in `docs/diagrams/`
- [x] Create ADR index & `DECISIONS001.md` – `DECISIONS007.md` in `docs/decisions/`
- [x] Create project-local agent skills in `.agents/skills/` (`companion-protocol`, `macos-remote-ui`, `verify-and-ship`)
- [x] Scaffold Swift 6 + XcodeGen project and scripts

## Phase 1 — Core Codecs & Transport Layer (`AppleTVCore`)
- [x] Implement `CompanionFrame` 4-byte header encoder/decoder & streaming `CompanionFrameDecoder`
- [x] Implement `OPACKCodec` (all primitives, UUID, float32/64, `Data`, endless arrays/dicts, `0xA0..0xC4` back-references)
- [x] Implement `TLV8Codec` (including `>255`-byte fragmentation/reassembly preserving order)
- [x] Implement `NWTransportChannel` (`Network.framework` `NWConnection`)
- [x] Implement `MockTransportChannel` bidirectional pipe for deterministic tests
- [x] Add comprehensive codec unit tests (`CodecTests.swift`)

## Phase 2 — Cryptography, HAP Pairing & Keychain (`AppleTVCore`)
- [x] Add `adam-fowler/swift-srp` (`2.4.1`) dependency to `Package.swift` and `project.yml`
- [x] Implement `HAPCrypto` & `CompanionCipher` (`CryptoKit` HKDF-SHA512 empty salt, ChaCha20-Poly1305 AEAD, 12-byte LE nonces, 4-byte header AAD)
- [x] Implement `PairSetupClient` (SRP-6a `N3072` / `SHA-512` M1–M6 with `padGeneratorForProof: false` + Ed25519 identity exchange)
- [x] Implement `PairVerifyClient` (ephemeral X25519 + mutual Ed25519 verification M1–M4)
- [x] Implement `KeychainCredentialStore` (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) + `InMemoryCredentialStore`
- [x] Build in-memory `SimulatedAppleTV` test actor and verify Pair-Setup, wrong-PIN retry, Pair-Verify, tamper/replay rejection (`CryptoAndPairingTests.swift`)

## Phase 3 — Bonjour Discovery & Session Actor (`AppleTVCore`)
- [x] Implement `BonjourDeviceBrowser` (`NWBrowser` for `_companion-link._tcp` and `_airplay._tcp`) + pure `DeviceMerger`
- [x] Surface `AppleTVError.localNetworkPermissionDenied` on `-65570` / `PolicyDenied`
- [x] Implement `actor CompanionClient` with XID request/response map, `AsyncStream<RemoteEvent>`, read loop, and clean teardown
- [x] Add bounded exponential backoff helper (`0.5s → 8s`) and fast cached `Pair-Verify` reconnect path
- [x] Add manual IP/hostname + port fallback connection flow

## Phase 4 — Remote Control Commands (`AppleTVCore`)
- [x] Implement post-auth handshake (`_systemInfo`, `_touchStart`, `_sessionStart`, `TVRCSessionStart`, `_tiStart`, `_interest`)
- [x] Implement `_hidC` discrete buttons (`HidCommand` `1–19`) with `_hBtS` press (`1`) / release (`2`) symmetry
- [x] Implement `_hidT` normalized touch coordinates (`0...1` → `0...1000`) & swipe sequence
- [x] Implement `_mcc` media controls (`MediaControlCommand` `1–13`, `_skpS`, `_vol`)
- [x] Implement `FetchAttentionState`, `wake()`, and `sleep()` verified against `SimulatedAppleTV`

## Phase 5 — RTI Live TV Keyboard & App Launcher (`AppleTVCore`)
- [x] Decode `_tiStart`, `_tiStarted`, `_tiD` (`NSKeyedArchiver` binary plist: `sessionUUID`, prompt, current text, `isSecureTextEntry`)
- [x] Encode `_tiC` text updates (`insertionText`, `textToAssert` clear)
- [x] Implement `ClipboardSanitizer` newline sanitization for single-line fields
- [x] Implement `FetchLaunchableApplicationsEvent` and `_launchApp` (`_bundleID` + `_urlS` deep links)
- [x] Verify full lifecycle end-to-end in `CompanionSessionTests.swift`

## Phase 6 — Native macOS UI & Multi-Mode Shell (`AppleTVRemoteUI` + `AppleTVRemoteApp`)
- [x] Implement `@MainActor @Observable RemoteSessionStore` + `RemotePreferences` (`UserDefaults`, nicknames, max 6 favorites, clamped window bounds)
- [x] Build `PairingSheetView`, `ManualConnectSheetView`, `KeyboardShortcutsSheetView`, and Local Network permission banner
- [x] Build `RemoteMainView` (`320×660 pt` Standard / `660×660 pt` Deck `⌘⇧D`) and `CompanionDrawerView` (Now Playing, RTI Keyboard, App Launcher, Extended Controls, Sleep Timer)
- [x] Build `MiniRemoteView` + `MiniRemotePanelController` (`236×340 pt` floating borderless `NSPanel`, `canJoinAllSpaces`, `⌘⇧M`)
- [x] Build `MenuBarRemoteView` (`MenuBarExtra`, Hide Dock Icon option)
- [x] Add `sindresorhus/KeyboardShortcuts` (`1.17.0`) global summon hotkey (`⌘⇧T`, Carbon API)
- [x] Add `NSWorkspace.didWakeNotification` / `willSleepNotification` / `didResignActiveNotification` lifecycle hooks
- [x] Add `FeedbackEngine` (Force Touch haptics + optional synthesized mechanical click sound)
- [x] Build native macOS `SettingsView` (`⌘,`: General, Devices, Controls, Shortcuts, Privacy & Diagnostics)

## Phase 7 — Trackpad Gestures, Keyboard Shortcuts & Accessibility
- [x] Build `ClickpadTrackpadView` AppKit bridge (`NSEvent` scroll `phase` / `momentumPhase` filtering & drag scrubbing)
- [x] Build `VolumeScrollCaptureView` optional two-finger scroll volume stepping (`~130ms` throttle)
- [x] Build `KeyboardShortcutRouter` with automatic suppression while text fields hold focus
- [x] Wire VoiceOver labels/hints/actions, `Reduce Motion`, `Reduce Transparency`, and WCAG 2.1 AA tokens across views
- [x] Add automated UI logic tests (`src/AppleTVRemoteUITests/RemoteUITests.swift`)

## Phase 8 — AirPlay 2 / Tunneled MRP Now Playing (`AppleTVCore`)
- [x] Add `apple/swift-protobuf` (`1.44.0`) dependency to `Package.swift` and `project.yml`
- [x] Implement `MRPMessages` (programmatic `SwiftProtobuf.Message` + base-128 varint framer) & `RTSPCodec`
- [x] Implement `actor AirPlayMRPSession` with graceful degradation and `ArtworkCache` (16 MB bounded `NSCache`)
- [x] Add `AirPlayMRPTests.swift` verifying Protobuf round-trip, varint boundaries, RTSP binary plist parsing, and mock streaming

## Phase 9 — Hardening, Packaging & Distribution
- [x] Generate 10-size macOS `AppIcon.appiconset` (`scripts/generate-app-icon.swift`) matching `docs/BRAND.md`
- [x] Update `scripts/build-app.sh` (`Debug` | `Release` | `Universal`) and create `scripts/release-dmg.sh` (optional Developer ID signing + notarization + SHA-256)
- [x] Create `Casks/appletv-remote.rb` Homebrew Cask formula and validate syntax (`ruby -c`)
- [x] Add opt-in `UpdateChecker` (GitHub Releases API, disabled by default)
- [x] Add sandboxed Mac App Store target (`AppleTVRemoteAppStore`, `"TKO Remote for Apple TV"`, `MAC_APP_STORE` self-updater disable, `ITSAppUsesNonExemptEncryption = false`, `scripts/archive-appstore.sh`)
- [x] Auto-detect `Developer ID Application` + `appletv-remote-notary` in `scripts/build-app.sh` & `scripts/release-dmg.sh`
- [ ] **Requires Hardware:** Run full HITL checklist in [`docs/TESTING.md`](docs/TESTING.md) against a physical Apple TV (tvOS 15+) on LAN
- [ ] **Requires Certs in Keychain (`499U9GZ6B4`):** Create `Developer ID Application` & `Apple Distribution` certs in Xcode and store `appletv-remote-notary` profile, then run `./scripts/release-dmg.sh 1.0.1` and `./scripts/archive-appstore.sh`
