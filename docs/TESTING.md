# Testing & Verification Strategy (`appleTV-remote`)

This document describes the automated test pyramid, deterministic simulation strategy, and manual Hardware-in-the-Loop (HITL) checklist used to validate **AppleTV Remote**.

---

## 1. Automated Test Pyramid

| Layer | Location | Tooling | What It Covers |
| :--- | :--- | :--- | :--- |
| **1. Model & Boundary Tests** | `src/AppleTVCoreTests/` | Swift Testing (`Testing`) | `HidCommand` & `MediaControlCommand` wire codes, `AppleTVDevice` `Codable` round-trips, `ConnectionState` transitions, zero UI imports in `AppleTVCore` |
| **2. Codec & Crypto Vector Tests** | `src/AppleTVCoreTests/` (Phases 1–2) | Swift Testing | Companion 4-byte framing, OPACK round-trips + back-reference interning, TLV8 encode/decode (including >255-byte fragmentation), SRP-6a `N3072` / `SHA-512` vectors, HKDF-SHA512 directional keys, ChaCha20-Poly1305 AEAD tamper/nonce rejection |
| **3. Mock Protocol Integration** | `src/AppleTVCoreTests/` (Phases 2–5, 8) | `MockTransportChannel` + `SimulatedAppleTV` actor | Full Pair-Setup (M1–M6), wrong-PIN failure, Pair-Verify (M1–M4), encrypted `_hidC` press/release symmetry, `_hidT` touch phases, `_tiStart`/`_tiC` RTI text & password masking, `_fetchApps`/`_launchApp`, `_mcc`, AirPlay 2/MRP Protobuf decode |
| **4. UI State & Input Tests** | `src/AppleTVCoreTests/` or `AppleTVRemoteUITests` (Phases 6–7) | Swift Testing | Window bounds clamping on monitor disconnect, sleep timer countdown, keyboard shortcut suppression during text entry, app search filtering |
| **5. Static, Doc & Build Gates** | `scripts/verify.sh` | Shell + Python XML + `swift` + `xcodegen` + `xcodebuild` | Required doc presence, SVG XML validity, module isolation, strict Swift 6 compile, unit tests, XcodeGen & Xcode `.app` bundle build |

---

## 2. Standard Commands

```bash
# Full automated verification gate (run before finishing ANY task)
./scripts/verify.sh

# Run Swift Testing suite directly
swift test

# Run with verbose output or filter a specific test suite
swift test --filter AppleTVCoreTests

# Generate Xcode project and build full macOS .app bundle
./scripts/generate-xcodeproj.sh
xcodebuild -project AppleTVRemote.xcodeproj -scheme AppleTVRemote -configuration Debug -derivedDataPath .build/xcode-derived CODE_SIGN_IDENTITY="-" build
```

---

## 3. Hardware-in-the-Loop (HITL) Manual Checklist

Run against at least one physical Apple TV (HD or 4K, tvOS 15+) on the same Wi-Fi/Ethernet LAN during Phases 2, 4, 5, 8, and 9:

- [ ] **Local Network Prompt:** First launch presents macOS Local Network permission dialog; allowing discovers Apple TV within `<3s`.
- [ ] **Discovery & Dedup:** Multiple Bonjour ads (`_companion-link._tcp` + `_airplay._tcp`) collapse to a single device entry.
- [ ] **PIN Pairing:** Selecting unpaired Apple TV displays 4-digit PIN on TV; entering wrong PIN shows inline error and permits retry; entering right PIN completes pairing and saves to Keychain.
- [ ] **Instant Reconnect:** Quit and relaunch app; reconnects via `Pair-Verify` in `<200ms` with no PIN prompt.
- [ ] **Mac Sleep / Wake:** Close MacBook lid for 30s and reopen; connection recovers automatically.
- [ ] **D-Pad & Clickpad:** Short taps step one item; holding arrows repeats smoothly and stops immediately on key/mouse release; two-finger trackpad swipes feel natural and don't double-skip on momentum.
- [ ] **TV/Home & Back:** Short press vs. long press (`≥450ms`) on Home opens Control Center on tvOS.
- [ ] **Volume & Mute:** Volume `+/-` and Mute work with connected receiver/HomePod/TV speakers.
- [ ] **RTI Live Keyboard:** Opening Apple TV Search auto-reveals MacBook keyboard drawer; live typing, Backspace, `⌘V` paste, and Return all work; password prompts mask input.
- [ ] **App Launcher:** Fetches installed tvOS apps, filters smoothly, pins favorites, and launches Netflix/YouTube/Apple TV+.
- [ ] **Multi-Mode Surfaces:** Standard Remote (`320×660`), Companion Deck (`⌘⇧D`), Floating PiP Mini Remote (`⌘⇧M`), Menu Bar Extra, and global hotkey (`⌘⇧T`) stay in sync.
- [ ] **Sleep Timer:** 1-minute test timer displays live countdown and puts Apple TV to sleep cleanly.
- [ ] **VoiceOver & Reduce Motion:** Every control is labeled and navigable via keyboard/VoiceOver; `Reduce Motion` and `Reduce Transparency` behave properly.
- [ ] **Unpair / Forget:** Forgetting the device removes Keychain credentials and prompts for a new PIN on next pair attempt.
