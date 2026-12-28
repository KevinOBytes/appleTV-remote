# DECISIONS001 — Native macOS Swift 6 + SwiftUI + AppKit Hybrid

- **Status:** Accepted
- **Date:** 2026-12-27

## Context
The goal of **AppleTV Remote** is a truly MacBook-native remote control experience with low latency (`<50ms`), minimal memory footprint (`<60MB` idle), native Bonjour/mDNS discovery, Force Touch haptics, Keychain storage, floating always-on-top windows, and a Menu Bar Extra. Cross-platform wrappers (Electron/Tauri) or Python sidecars (`pyatv`) introduce substantial binary bloat, packaging friction, and awkward macOS TCC/Local Network permission behavior.

## Decision
Build the application **100% natively in Swift 6** targeting **macOS 15.0+ (Universal `arm64` + `x86_64`)**:
- **`AppleTVCore`** — pure Swift 6 protocol, networking, and cryptography library with zero UI imports.
- **`AppleTVRemoteUI`** — SwiftUI (`@Observable`) views paired with targeted AppKit bridges (`NSEvent` trackpad/scroll phase capture, `NSHapticFeedbackManager`).
- **`AppleTVRemoteApp`** — `@main` SwiftUI app shell augmented with AppKit `NSPanel` for the floating PiP Mini Remote (`canJoinAllSpaces`) and `MenuBarExtra`.

## Consequences
- **Positive:** Tiny native binary, instant cold start, first-class `Network.framework` / `CryptoKit` / `Security.framework` integration, zero external Python/Node sidecars, native macOS Liquid Glass / vibrancy and VoiceOver support.
- **Trade-off:** macOS-only by design (aligned with project mission). Implementing Apple TV protocols in pure Swift requires disciplined wire-format testing against vectors and `SimulatedAppleTV`.
