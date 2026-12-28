# MEMORY.md — Durable Engineering Knowledge (`appleTV-remote`)

Concise, high-signal facts, technical invariants, and gotchas discovered while building **AppleTV Remote**. Read this before starting work; add only durable learnings.

---

## Local Environment & Toolchain (Verified 2026-12-27)
- **OS / Arch:** macOS 27.2.1 (`arm64`, build `26B131`)
- **Xcode:** 27.3 (build `27C47`)
- **Swift:** 6.4.4 (`arm64-apple-macosx27.2.0`)
- **XcodeGen:** `/opt/homebrew/bin/xcodegen`
- **Other tools:** `/opt/homebrew/bin/git`, `/opt/homebrew/bin/gh`, `/Users/kevo/.local/bin/python3`, Node v22.22.2
- **Not installed:** `swiftlint`, `swiftformat`, `mmdc` (Mermaid CLI) — SVGs are hand-authored clean XML and validated via Python `xml.etree.ElementTree`.

---

## Apple TV Protocol Invariants
- **tvOS 15+ shift:** Standalone MRP (`_mediaremotetv._tcp`) is disabled by default; **Companion Link** (`_companion-link._tcp`, serviced by `rapportd`) is the primary remote control protocol, while MRP is tunneled over AirPlay 2 (`_airplay._tcp`).
- **Companion frame header:** 4 bytes — `[frameType: UInt8, lenHi, lenMid, lenLo]` (24-bit big-endian length). Unencrypted OPACK is `0x07` (`U_OPACK`); post-auth encrypted frame type is `0x08` (`E_OPACK`), and the header length includes the 16-byte Poly1305 tag.
- **OPACK:** CoreUtils compact binary format. Keys/values can be interned via back-references (`0xA0..0xC0`, extended `0xC1..0xC4`); decoders must maintain an ordered object table per payload.
- **HAP Pair-Setup:** Username `"Pair-Setup"`, 4-digit TV PIN, **SRP-6a RFC 5054 `N3072` + `SHA-512`** (`g = 5`). Use `adam-fowler/swift-srp` with `padGeneratorForProof: false` — never roll custom modular arithmetic.
- **AEAD nonces:** `ChaCha20-Poly1305` uses 12-byte nonces (`4` zero bytes + `8`-byte **little-endian** counter), incrementing independently per direction (`HKDF-SHA512` with **empty salt** and info `"ClientEncrypt-main"` / `"ServerEncrypt-main"`), with the 4-byte frame header as AAD.
- **Button press/release:** `_hidC` uses inner key `"_hidC"` and requires matching `_hBtS = 1` (press) and `_hBtS = 2` (release) — stuck down-states happen on tvOS if window deactivation cancels a press without sending release.
- **Companion app listing:** Wire identifier is `FetchLaunchableApplicationsEvent` (not `_fetchApps`); `_launchApp` accepts `_bundleID` or `_urlS`.
- **RTI text input:** `_tiD` wraps an `NSKeyedArchiver` binary plist; detect secure-entry traits to switch UI to `SecureField` and redact logs.

---

## macOS Platform Gotchas
- **Local Network Privacy (TCC):** `Info.plist` must declare both `NSLocalNetworkUsageDescription` and `NSBonjourServices` (`_companion-link._tcp`, `_airplay._tcp`, `_mediaremotetv._tcp`). Ad-hoc signing hash changes across rebuilds may re-trigger macOS Local Network prompts during local development.
- **Global Hotkeys without Accessibility:** Use Carbon hotkey APIs via `sindresorhus/KeyboardShortcuts` so users never have to grant broad Input Monitoring / Accessibility permissions.
- **Trackpad scroll phases:** Filter `NSEvent.momentumPhase` on clickpad two-finger swipes to prevent a single flick from firing multiple D-pad steps.
- **Dual manifests:** Keep `Package.swift` and `project.yml` synchronized. `AppleTVRemote.xcodeproj/` is generated and gitignored — never hand-edit `.pbxproj`.
- **`swift-srp` module overlap:** `adam-fowler/swift-srp` uses `apple/swift-crypto` (`Crypto.SHA512`), separate from `CryptoKit.SHA512`. Always qualify `Crypto.SHA512` vs `CryptoKit.SHA512` in files importing both.
- **Swift 6.4 strict checks:** `KeyboardShortcuts.Name` is not `Sendable`, so declare custom static names `@MainActor`. Inside `NotificationCenter` `queue: .main` closures, access `NSWindow.frame` inside `Task { @MainActor in ... }` to stay zero-warning.
- **`ArraySlice` 0-based indexing:** Always convert `ArraySlice<UInt8>` with `Array(slice)` before indexing `[0]` (caught immediately by `CodecTests` in `OPACKCodec`).
- **XcodeGen `info.properties` invariant:** Declaring `info.path:` in `project.yml` without `info.properties:` causes `xcodegen` to overwrite `Info.plist` and strip `NSBonjourServices` / `NSLocalNetworkUsageDescription`. Keep both keys inside `project.yml` and enforced by `scripts/verify.sh`.
- **Static framework duplicate link avoidance:** Keep `KeyboardShortcuts` linked solely on `AppleTVRemoteUI` and expose `GlobalHotkeyRegistrar` to `AppleTVRemoteApp` so `KeyboardShortcuts.o` is never duplicated across targets. Same for `swift-srp` in `project.yml`: `AppleTVCoreTests` depends on `AppleTVCore` without re-linking `SRP`.
- **SwiftUI `App.init()` `NSApp` lifecycle:** `NSApp` is still `nil` during `@main App.init()`. Always call `NSApp.setActivationPolicy(...)` and register global hotkeys inside `AppDelegate.applicationDidFinishLaunching(_:)`.
- **Real-LAN Bonjour discovery (`dnssd`):** `NWBrowser` service endpoints do not give ephemeral TCP ports (`Living-Room.local.:49153`). Resolve them via `DNSServiceResolve` (with non-capturing C callback and `ResolveBox`), correlate Companion `rpMRtID` with AirPlay `psi`, and filter strictly to `model` / `rpMd` starting with `"AppleTV"` so Macs, iPads, and Roku TVs don't appear in the picker.
- **Keychain vs. HAP identity:** Store both `deviceID` (Bonjour lookup key) and `accessoryID` (TV's HAP M6 identity) in `PairingCredentials` so reconnect `Pair-Verify` always finds the saved credential.

---

## Architecture & Org Rules
- `src/AppleTVCore/` MUST have zero `SwiftUI`/`AppKit` imports (enforced by `./scripts/verify.sh`).
- Desktop app is 100% LAN-local (zero cloud runtime calls). Optional future web/CDN (`tkoresearch.com`, Vercel, Neon shared DB w/ `appletv_remote` schema, Upstash, Cloudflare R2/Images/Workers) must stay decoupled and be explicitly listed in `README.md`.
