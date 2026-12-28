# Technology Stack (`appleTV-remote`)

This file documents the canonical stack, tooling, and optional organization-level cloud policy for **AppleTV Remote** (`com.tkoresearch.appletv-remote`).

## Desktop Application Stack (Active)

| Layer | Technology | Purpose |
| :--- | :--- | :--- |
| **Language & Concurrency** | Swift 6.0+ (strict concurrency checking enabled) | Memory-safe native app with `actor`-isolated networking and `Sendable` value models |
| **UI Frameworks** | SwiftUI + AppKit hybrid | SwiftUI `@Observable` views, hardware-inspired remote chassis, AppKit `NSPanel` floating mini remote, `MenuBarExtra`, `NSEvent` trackpad/keyboard routing |
| **Target Platform** | macOS 15.0+ (Sequoia and newer), Universal (`arm64` + `x86_64`) | Native Apple Silicon and Intel MacBook support |
| **Discovery & Transport** | Apple `Network.framework` (`NWBrowser`, `NWConnection`) | Bonjour/mDNS auto-discovery (`_companion-link._tcp`, `_airplay._tcp`, `_mediaremotetv._tcp`) and raw TCP socket framing |
| **Apple TV Protocols** | Pure-Swift Companion Link (`OPACK`, `TLV8`, `_hidC`, `_hidT`, `_tiStart`/`_tiC`, `_fetchApps`/`_launchApp`, `_mcc`, `_systemInfo`) + Phase 2 AirPlay 2 / Tunneled MRP (`apple/swift-protobuf`) | Primary low-latency remote control, clickpad touch gestures, live RTI keyboard, app launching, plus Phase 2 Now Playing metadata and artwork |
| **Cryptography & Auth** | Apple `CryptoKit` (Ed25519, X25519, ChaCha20-Poly1305 AEAD, HKDF-SHA512, SHA-512) + `adam-fowler/swift-srp` (RFC 5054 `N3072` + `SHA-512`, planned Phase 2) | Standards-based HAP Pair-Setup/Pair-Verify and encrypted Companion Link transport (zero custom crypto primitives) |
| **Credential Storage** | macOS Keychain (`Security.framework`) | Device-only encrypted persistence for Ed25519 identities and paired Apple TV credentials |
| **Haptics & Input** | `NSHapticFeedbackManager`, `NSEvent`, `sindresorhus/KeyboardShortcuts` (planned Phase 6) | Force Touch feedback, MacBook trackpad gesture capture, global summon hotkey (`⌘⇧T`) |
| **Build & Project Generation** | Swift Package Manager (`Package.swift`) + XcodeGen (`project.yml`) + `xcodebuild` | Reproducible CLI and Xcode project generation with clean modular boundaries |
| **Testing & Quality** | Swift Testing (`Testing`), deterministic `MockTransportChannel` / `SimulatedAppleTV`, `scripts/verify.sh` (optional `swiftlint` / `swiftformat`) | Protocol test vectors, concurrency-safe unit/integration tests, automated quality gates |
| **Packaging & Distribution** | Universal `.app` & `.dmg` (`scripts/build-app.sh`), planned Developer ID signing & notarization, Homebrew Cask (`Casks/appletv-remote.rb`), GitHub Releases | Zero-friction macOS install and update distribution |

## Active SPM Dependencies

| Package | Resolved Version | Product | Purpose |
| :--- | :---: | :--- | :--- |
| `adam-fowler/swift-srp` | `2.4.1` | `SRP` | Vetted SRP-6a (RFC 5054 `N3072` + `SHA-512`) for HAP Pair-Setup |
| `sindresorhus/KeyboardShortcuts` | `1.17.0` | `KeyboardShortcuts` | Native user-customizable global summon hotkey (`⌘⇧T`, Carbon API) |
| `apple/swift-protobuf` | `1.44.0` | `SwiftProtobuf` | Programmatic Protobuf decoding for tunneled MRP Now Playing metadata |

## Verified Local Environment

Captured during Phase 0 project setup:

- **macOS**: 27.2.1 (`arm64`, build `26B131`)
- **Xcode**: 27.3 (build `27C47`)
- **Swift**: 6.4.4 (`arm64-apple-macosx27.2.0`)
- **XcodeGen**: Installed at `/opt/homebrew/bin/xcodegen`
- **Git / GitHub CLI**: `/opt/homebrew/bin/git`, `/opt/homebrew/bin/gh`
- **Optional Linters**: `swiftlint` and `swiftformat` not currently installed (supported automatically by `scripts/verify.sh` when installed)

## Optional Future Web & Cloud Policy (`tkoresearch.com`)

> **Important:** The **AppleTV Remote** macOS desktop app is **100% LAN-local** with zero telemetry, zero cloud runtime dependencies, and zero outbound requests during normal operation.

If a companion marketing/download website or release CDN is added later under the TKO Research ecosystem, follow these standing organization conventions and explicitly record any active service in [`README.md`](README.md):

| Layer | Option | Policy |
| :--- | :--- | :--- |
| **Web Hosting & Domain** | Vercel + `appletv-remote.tkoresearch.com` (Cloudflare DNS) | Optional download, docs, and release-notes site only |
| **Object Storage & Media** | Cloudflare R2 (S3-compatible) + Cloudflare Images | Optional hosting for signed `.dmg` releases, Sparkle appcasts, and resized screenshots |
| **Database (if web needs it)** | Neon Postgres (via Vercel) | Reuse existing shared database with a dedicated `appletv_remote` schema instead of provisioning a new database |
| **Cache / Rate Limit (if web needs it)** | Upstash Redis (via Vercel) | Optional for download counters or web API rate limiting only |
| **Edge / Workers** | Cloudflare Workers | Optional edge redirects, appcast caching, or signed artifact delivery (2× \$5 org subscriptions available) |
