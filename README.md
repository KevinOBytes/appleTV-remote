# AppleTV Remote

A **100% native macOS** application (Swift 6, SwiftUI, and AppKit) that auto-discovers Apple TVs on your local network and provides complete, Siri Remote & iOS Control Center-grade control right from your MacBook.

- **Repository path:** `/Users/kevo/Projects/appleTV-remote` (`~/Projects/appleTV-remote`)
- **Bundle identifier:** `com.tkoresearch.appletv-remote`
- **Parent organization:** TKO Research (`tkoresearch.com`)
- **Current status:** **v1.0.0 feature-complete & tested** — Phases 0–9 implemented in native Swift 6 (`AppleTVCore`, `AppleTVRemoteUI`, `AppleTVRemoteApp`), verified with 30/30 passing automated tests and clean macOS `.app` bundle builds. Remaining release actions require physical Apple TV HITL testing and Developer ID notarization credentials.

> **Trademark Disclaimer:** AppleTV Remote is an independent utility created by TKO Research and is not affiliated with, endorsed by, or sponsored by Apple Inc. Apple, Apple TV, Siri Remote, MacBook, macOS, tvOS, and AirPlay are trademarks of Apple Inc.

---

## Download & Install (macOS 15+ · Universal Apple Silicon & Intel)

| Method | Install |
| :--- | :--- |
| **Direct DMG Download** | [AppleTVRemote-1.0.0-universal.dmg](https://github.com/KevinOBytes/appleTV-remote/releases/latest/download/AppleTVRemote-1.0.0-universal.dmg) |
| **Homebrew Cask** | `brew install --cask https://raw.githubusercontent.com/KevinOBytes/appleTV-remote/main/Casks/appletv-remote.rb` |

> **First Launch (unsigned/ad-hoc build):** Until Developer ID notarization is applied (see [`docs/RELEASE.md`](docs/RELEASE.md)), macOS Gatekeeper may show an unidentified-developer prompt. Right-click **AppleTVRemote.app** → **Open**, or click **Open Anyway** in **System Settings → Privacy & Security**. Then click **Allow** when prompted for **Local Network** access.

---

## Feature Roadmap & Highlights

- **Zero-config auto-discovery:** Automatically finds Apple TVs on your LAN via Bonjour/mDNS (`_companion-link._tcp`, `_airplay._tcp`) with custom nicknames and `<200ms` reconnect to your last-used device.
- **Secure HAP PIN pairing:** Native SRP-6a (RFC 5054 `N3072` + `SHA-512`) Pair-Setup with the on-screen 4-digit Apple TV PIN, Pair-Verify reconnects, ChaCha20-Poly1305 AEAD encryption, and Keychain-only credential storage.
- **Full Siri Remote & iOS Control Center parity:** Circular touch clickpad, D-pad with press-and-hold repeat, Select, Back/Menu, TV/Home (short & long press), Play/Pause, Volume `+/-`, Mute, Siri/Search, Skip ±10s/15s, Captions, Channel `+/-`, Guide, Wake/Sleep, and Sleep Timer.
- **MacBook-native trackpad & keyboard control:** Two-finger swipe/scroll navigation on the clickpad, scroll-for-volume stepping, full physical keyboard shortcuts (`WASD`/Arrows, `Enter`, `Space`, `⌘V`, etc.), and Force Touch haptic feedback.
- **Automatic Live TV Keyboard (RTI):** Detects when a text field is focused on Apple TV (`_tiStart`) and reveals a MacBook keyboard drawer with live streaming and `⌘V` clipboard paste.
- **App Launcher & Favorites:** Browse installed tvOS apps (`_fetchApps`), filter instantaneously, launch by bundle ID or deep link (`_launchApp`), and pin up to 6 favorites.
- **Now Playing telemetry (Phase 2 / AirPlay 2 + MRP):** Live active app, playback state, progress scrubber, elapsed/total time, and cover artwork.
- **Three synchronized macOS surfaces:** Standard Remote + collapsible Companion Deck, Floating Always-on-Top PiP Mini Remote (`⌘⇧M`), and Menu Bar Extra with global summon hotkey (`⌘⇧T`).

---

## Architecture Overview

![System Architecture](docs/diagrams/system-architecture.svg)

The codebase is strictly layered into three Swift targets:

1. **`AppleTVCore`** (`src/AppleTVCore`) — Pure Swift 6 domain models, protocol contracts, Bonjour discovery, Companion Link (`OPACK`/`TLV8`/`HAP`), CryptoKit + SRP-6a security, Keychain storage, and Phase 2 AirPlay 2/MRP tunnel. **Zero `SwiftUI` or `AppKit` imports.**
2. **`AppleTVRemoteUI`** (`src/AppleTVRemoteUI`) — `@MainActor @Observable` session store, hardware-inspired SwiftUI views, clickpad gesture & keyboard routing, theme tokens, haptics, and accessibility metadata.
3. **`AppleTVRemoteApp`** (`src/AppleTVRemoteApp`) — macOS `@main` entry point, window/panel/`MenuBarExtra` lifecycle, `Info.plist` Bonjour keys, and entitlements.

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) and [`docs/diagrams/`](docs/diagrams/) for wire-level protocol specs and diagrams.

---

## Repository Layout

| Path | Purpose |
| :--- | :--- |
| [`AGENTS.md`](AGENTS.md) | Operating manual, rules, verification gates, and kick-off roadmap for coding agents |
| [`STACK.md`](STACK.md) | Canonical Swift 6 / macOS tech stack, toolchain versions, and optional cloud policy |
| [`TODO.md`](TODO.md) | Phased engineering backlog and milestone checklist (checked off as completed) |
| [`DIDTHIS.md`](DIDTHIS.md) | Chronological log of completed work and exact commands run |
| [`MEMORY.md`](MEMORY.md) | Durable engineering notes, protocol invariants, and macOS gotchas |
| [`Package.swift`](Package.swift) | Swift Package Manager manifest (`AppleTVCore`, `AppleTVRemoteUI`, `AppleTVRemoteApp`, `AppleTVCoreTests`) |
| [`project.yml`](project.yml) | XcodeGen specification for generating `AppleTVRemote.xcodeproj` |
| [`src/`](src/) | Swift source code (`AppleTVCore/`, `AppleTVRemoteUI/`, `AppleTVRemoteApp/`, `AppleTVCoreTests/`) |
| [`docs/`](docs/) | `REQUIREMENTS.md`, `ARCHITECTURE.md`, `BOUNDARIES.md`, `DESIGN.md`, `BRAND.md`, `TESTING.md` |
| [`docs/diagrams/`](docs/diagrams/) | Mermaid (`.mmd`) sources and rendered `.svg` architecture/sequence diagrams |
| [`docs/decisions/`](docs/decisions/) | Architecture Decision Records (`DECISIONS001.md` – `DECISIONS006.md` + index) |
| [`scripts/`](scripts/) | `verify.sh`, `generate-xcodeproj.sh`, `build-app.sh` |
| [`.agents/skills/`](.agents/skills/) | Project-local agent skills (`companion-protocol`, `macos-remote-ui`, `verify-and-ship`) |
| [`bin/`](bin/) | Local helper binaries/tools (gitignored except `.gitkeep`) |
| [`dist/`](dist/) | Packaged `.app`/`.dmg` release artifacts (gitignored except `.gitkeep`) |

---

## Quickstart

### Prerequisites
- macOS 15.0+ (Sequoia or newer)
- Xcode with Swift 6.0+ toolchain
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

### Build, Test & Verify
```bash
# Run full project verification gate (docs, SVG XML, module boundary, swift build, swift test, xcodegen)
./scripts/verify.sh

# Build via Swift Package Manager
swift build

# Run unit tests
swift test

# Generate Xcode project from project.yml
./scripts/generate-xcodeproj.sh

# Build macOS .app bundle into dist/ (Debug | Release | Universal)
./scripts/build-app.sh Release

# Package Universal .dmg into dist/ (uses DEVELOPER_ID_APPLICATION / NOTARY_KEYCHAIN_PROFILE if set)
./scripts/release-dmg.sh 1.0.0
```

---

## Documentation Index

- **Requirements & Traceability:** [`docs/REQUIREMENTS.md`](docs/REQUIREMENTS.md)
- **System Architecture & Protocols:** [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
- **Security & Module Boundaries:** [`docs/BOUNDARIES.md`](docs/BOUNDARIES.md)
- **Design System & Ergonomics:** [`docs/DESIGN.md`](docs/DESIGN.md)
- **Brand Guidelines & Identity:** [`docs/BRAND.md`](docs/BRAND.md)
- **Testing & HITL Strategy:** [`docs/TESTING.md`](docs/TESTING.md)
- **Privacy Policy:** [`docs/PRIVACY.md`](docs/PRIVACY.md)
- **Notarization & App Store Guide:** [`docs/RELEASE.md`](docs/RELEASE.md)
- **Architecture Decision Records:** [`docs/decisions/README.md`](docs/decisions/README.md)

---

## Privacy, Local Network & Cryptography

- **Local-only:** Communicates exclusively with Apple TVs on your local Wi-Fi/Ethernet network. Zero analytics, telemetry, or cloud runtime calls.
- **Local Network Permission:** Declares `NSLocalNetworkUsageDescription` and `NSBonjourServices` (`_companion-link._tcp`, `_airplay._tcp`, `_mediaremotetv._tcp`) in [`src/AppleTVRemoteApp/Resources/Info.plist`](src/AppleTVRemoteApp/Resources/Info.plist).
- **Validated Cryptography Only:** Uses Apple `CryptoKit` (Ed25519, X25519, ChaCha20-Poly1305, HKDF-SHA512, SHA-512) and vetted SRP-6a (`adam-fowler/swift-srp` `2.4.1`, RFC 5054 `N3072` + `SHA-512`). Pairing keys are stored exclusively in the macOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).

---

## Project Conventions & Optional Cloud Services

- Always keep **`README.md`** up to date as features, commands, or services change.
- Track remaining and completed work in **`TODO.md`**.
- Log completed work and commands run in **`DIDTHIS.md`**.
- Record durable findings, constraints, and protocol gotchas in **`MEMORY.md`**.
- Record major design, architecture, and operational decisions as **`docs/decisions/DECISIONS###.md`**.
- Always use existing, validated, and popular libraries for cryptography and authentication whenever possible.

### Optional `tkoresearch.com` Cloud Services Registry

If a future companion website, download portal, or backend service is added, the organization policy permits:
- **Vercel** and a subdomain of **`tkoresearch.com`** (Cloudflare DNS) as needed.
- **Neon Postgres** integrated via Vercel — reuse an existing shared database with a dedicated **`appletv_remote`** schema rather than creating a new database if possible.
- **Upstash Redis / KV** integrated via Vercel as needed.
- **Cloudflare Workers, R2 (S3-compatible storage), and Image Sharing / Compression / Resizing** (under the organization's two \$5 subscriptions).

**Active Cloudflare / Cloud Services in this repository:** *None* (the macOS desktop app runs 100% locally). Any Cloudflare or cloud service added in the future must be explicitly recorded in this table before deployment.
