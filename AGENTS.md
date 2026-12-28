# AGENTS.md — Operating Manual for Coding Agents

Welcome to **AppleTV Remote** (`/Users/kevo/Projects/appleTV-remote`). This document is the single operational guide for any autonomous or human-paired coding agent working in this repository.

---

## 1. Mission & Product North Star

Build a **100% native macOS** Swift 6 / SwiftUI / AppKit application that auto-discovers Apple TVs on the local network and provides responsive, polished, iOS Control Center / Siri Remote-grade control from a MacBook — including trackpad navigation, automatic RTI keyboard input, app launching, Now Playing telemetry, a floating PiP mini remote, and a Menu Bar extra.

---

## 2. Mandatory Reading Order (Before Writing Code)

Read these files in order at the start of any development session:
1. [`README.md`](README.md) — Project overview, conventions, and active services registry
2. [`STACK.md`](STACK.md) — Canonical Swift 6 / macOS tech stack & local toolchain versions
3. [`docs/REQUIREMENTS.md`](docs/REQUIREMENTS.md) — Numbered requirements (`REQ-*`) & traceability matrix
4. [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — Layered architecture & wire-level protocol specs
5. [`docs/BOUNDARIES.md`](docs/BOUNDARIES.md) — Hard module, security, crypto, and privacy boundaries
6. [`TODO.md`](TODO.md) — Current milestone & next unchecked tasks
7. [`MEMORY.md`](MEMORY.md) — Durable technical invariants, pitfalls, and lessons learned

Read [`docs/DESIGN.md`](docs/DESIGN.md) and [`docs/BRAND.md`](docs/BRAND.md) before modifying any UI, styling, icons, or animations. Read [`docs/TESTING.md`](docs/TESTING.md) before authoring tests.

---

## 3. Workspace Map & Module Dependency Rules

```text
AppleTVRemoteApp (macOS @main target, Window/Panel/MenuBar wiring, Info.plist, Entitlements)
       ├── depends on ──▶ AppleTVRemoteUI (@MainActor @Observable store, SwiftUI/AppKit views, theme, input)
       └── depends on ──▶ AppleTVCore (Models, Protocols, Discovery, OPACK, TLV8, HAP Crypto, Companion, MRP, Keychain)
AppleTVCoreTests ─────────▶ AppleTVCore
```

**NON-NEGOTIABLE RULE:**
- `src/AppleTVCore/` **MUST NEVER** import `SwiftUI` or `AppKit`. It must remain UI-agnostic and testable headlessly via `swift test`.
- `src/AppleTVRemoteUI/` owns presentation state (`@MainActor @Observable`), gestures, haptics, and accessibility — never raw socket I/O or cryptographic operations.
- `src/AppleTVRemoteApp/` handles app lifecycle, `NSPanel` floating window management, `MenuBarExtra`, entitlements, and `Info.plist`.

---

## 4. Swift 6 & Cryptography Standards

1. **Strict Concurrency:** Keep Swift 6 language mode and strict concurrency enabled (`SWIFT_STRICT_CONCURRENCY: complete`). Use `actor` isolation for network connections and protocol session state; keep value models `Sendable`, `Equatable`, and (where persisted) `Codable`. Do **not** silence concurrency errors with `@unchecked Sendable` unless provably synchronized and documented with a comment.
2. **Validated Cryptography Only:**
   - Use **Apple `CryptoKit`** for Ed25519, X25519, ChaCha20-Poly1305 AEAD, HKDF-SHA512, and SHA-512.
   - Use **`adam-fowler/swift-srp`** (RFC 5054 `N3072` + `SHA-512`) for HAP Pair-Setup SRP-6a. Never hand-roll modular exponentiation, AEAD, or custom hash constructions.
3. **Secret Hygiene:**
   - Persist pairing credentials exclusively in macOS Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
   - Never log PIN codes, shared secrets, session keys, private keys, nonces, or RTI password-field text.
4. **LAN-Only Runtime:** Do not add analytics, crash telemetry, or unapproved external network calls inside the macOS app.

---

## 5. Protocol Implementation Contract

When implementing Apple TV protocols in `AppleTVCore`, follow [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) and load [`.agents/skills/companion-protocol/SKILL.md`](.agents/skills/companion-protocol/SKILL.md):

- **Companion Link framing:** 4-byte header (`frameType: UInt8` + 24-bit big-endian payload length).
- **OPACK codec:** Deterministic round-trip tests including back-reference interning, integers, floats, strings, bytes, UUIDs, arrays, and dictionaries.
- **HAP Pair-Setup (M1–M6) & Pair-Verify (M1–M4):** TLV8 wrapped inside OPACK `_pd`; SRP-6a `N3072` / `SHA-512` / username `"Pair-Setup"`; HKDF-SHA512 directional keys (`ClientEncrypt-main`, `ServerEncrypt-main`).
- **Encrypted transport (`E_OPACK`):** ChaCha20-Poly1305 AEAD using 12-byte little-endian incrementing counters (4 zero bytes + 8-byte LE counter) and the 4-byte frame header as AAD.
- **Commands:** Use exact `HidCommand` (`_hidC` + `_hBtS`), continuous touch (`_hidT`), RTI keyboard (`_tiStart`/`_tiStarted`/`_tiD`/`_tiC`), apps (`_fetchApps`/`_launchApp`), media (`_mcc`), and system info (`_systemInfo`).
- **Testability:** Route all socket I/O behind `TransportChannel` so `MockTransportChannel` and `SimulatedAppleTV` test full pairing and command lifecycles without hardware.

---

## 6. UI, Interaction & Accessibility Standards

Load [`.agents/skills/macos-remote-ui/SKILL.md`](.agents/skills/macos-remote-ui/SKILL.md) and adhere to [`docs/DESIGN.md`](docs/DESIGN.md) & [`docs/BRAND.md`](docs/BRAND.md):

- Match Siri Remote 3rd Gen + iOS Control Center clarity and ergonomics.
- Support all 3 modes seamlessly: Standard Remote / Deck (`⌘⇧D`), Floating PiP Mini Remote (`⌘⇧M`), and Menu Bar Extra.
- Every button and control MUST have a VoiceOver label, hint/value as appropriate, keyboard shortcut equivalent, and respect `Reduce Motion`, `Reduce Transparency`, and `Increase Contrast`.
- Minimum WCAG 2.1 AA contrast (`≥ 4.5:1` for text, `≥ 3:1` for large UI controls) in both Light and Dark modes.

---

## 7. Mandatory Verification Gates

Before declaring **any** task done, run:

```bash
./scripts/verify.sh
```

`scripts/verify.sh` verifies:
1. Required root and `docs/` files exist and are non-empty.
2. All `docs/diagrams/*.svg` files parse as valid XML.
3. `src/AppleTVCore/` contains zero `import SwiftUI` or `import AppKit` statements.
4. `swift build` compiles cleanly with zero errors.
5. `swift test` passes 100%.
6. `xcodegen generate --spec project.yml` succeeds cleanly.
7. Optional `swiftlint` check if installed.

For changes touching `AppleTVRemoteUI`, `AppleTVRemoteApp`, `Info.plist`, entitlements, or `project.yml`, also verify the Xcode app bundle build:

```bash
xcodebuild -project AppleTVRemote.xcodeproj -scheme AppleTVRemote -configuration Debug -derivedDataPath .build/xcode-derived CODE_SIGN_IDENTITY="-" build
```

---

## 8. Living Documentation Contract

At the end of every meaningful task:
- **`TODO.md`** — Check off completed items (`[x]`) and add newly discovered tasks.
- **`DIDTHIS.md`** — Append a dated entry describing changes made and exact verification commands run with pass/fail outcomes.
- **`MEMORY.md`** — Record durable insights, tvOS quirks, macOS TCC/sandbox lessons, or compiler gotchas (keep concise and high-signal).
- **`docs/decisions/DECISIONS###.md`** — Create a new sequential ADR for any major architectural, dependency, protocol, or operational decision, and update `docs/decisions/README.md`.
- **`README.md` & `STACK.md`** — Keep synchronized whenever dependencies, commands, features, or cloud services change.

---

## 9. Project-Local Skills (`.agents/skills/`)

| Skill | When to Read |
| :--- | :--- |
| [`.agents/skills/companion-protocol/SKILL.md`](.agents/skills/companion-protocol/SKILL.md) | Editing `AppleTVCore` codecs, crypto, pairing, discovery, HID/RTI/App/MRP protocols |
| [`.agents/skills/macos-remote-ui/SKILL.md`](.agents/skills/macos-remote-ui/SKILL.md) | Building or refining SwiftUI/AppKit remote views, trackpad gestures, panels, or accessibility |
| [`.agents/skills/verify-and-ship/SKILL.md`](.agents/skills/verify-and-ship/SKILL.md) | Running verification, building `.app`/`.dmg` artifacts, and updating living docs |

---

## 10. Recommended Agent Kick-Off Roadmap

Follow the phases in [`TODO.md`](TODO.md) sequentially (parallelizing independent sub-tasks within each phase when helpful):

1. **Phase 1:** Core codecs & transport (`OPACK`, `TLV8`, Companion 4-byte framing, `TransportChannel`, `NWConnection` TCP transport, unit test vectors).
2. **Phase 2:** Cryptography, Pairing & Keychain (`swift-srp` N3072/SHA-512, HAP Pair-Setup M1–M6, Pair-Verify M1–M4, ChaCha20-Poly1305 AEAD framing, Keychain store, `SimulatedAppleTV` test harness).
3. **Phase 3:** Discovery & Session Actor (`NWBrowser` for `_companion-link._tcp` & `_airplay._tcp`, device merge/dedup, reconnect on launch & `NSWorkspace.didWakeNotification`).
4. **Phase 4:** Remote Control Commands (`_hidC` buttons + press/release repeat, `_hidT` touch coordinates, `_mcc` media controls, `_systemInfo`, Wake/Sleep).
5. **Phase 5:** RTI Live TV Keyboard & App Launcher (`_tiStart`/`_tiStarted`/`_tiD`/`_tiC`, clipboard paste sanitization, `_fetchApps`/`_launchApp`, favorites).
6. **Phase 6:** Native macOS UI & Multi-Mode Shell (Standard Remote + Deck, Floating `NSPanel` Mini Remote, `MenuBarExtra`, `KeyboardShortcuts` global hotkey, haptics, mechanical click audio, Settings).
7. **Phase 7:** Trackpad Gestures, Keyboard Map & Accessibility (full gesture engine, Cheat-Sheet `?`, VoiceOver audit, Reduce Motion/Transparency).
8. **Phase 8:** AirPlay 2 / Tunneled MRP Now Playing (`swift-protobuf`, live metadata, progress scrubber, cover artwork).
9. **Phase 9:** Hardening, Packaging & Distribution (universal `.dmg`, signing/notarization script, Homebrew Cask, HITL verification against real Apple TV).

> **Note:** Never commit secrets, never weaken Swift 6 strict concurrency, and never skip `./scripts/verify.sh`. Always stop and ask the user if hardware testing on a real Apple TV PIN screen or Apple Developer signing credentials are needed.
