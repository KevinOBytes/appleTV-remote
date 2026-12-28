# System & Security Boundaries (`appleTV-remote`)

This document defines non-negotiable architectural, cryptographic, privacy, macOS platform, and agent operational boundaries for **AppleTV Remote**.

---

## 1. Module Dependency Boundary

| Module | May Import | MUST NEVER Import |
| :--- | :--- | :--- |
| **`AppleTVCore`** | `Foundation`, `Network`, `CryptoKit`, `Security`, `OSLog`, vetted SPM crypto/protobuf packages | `SwiftUI`, `AppKit`, `UIKit`, `AVFoundation`, `Carbon` |
| **`AppleTVRemoteUI`** | `AppleTVCore`, `SwiftUI`, `AppKit`, `AVFoundation` (optional click sound) | Raw `Network` sockets, raw `Security` Keychain writes, custom crypto code |
| **`AppleTVRemoteApp`** | `AppleTVCore`, `AppleTVRemoteUI`, `SwiftUI`, `AppKit`, `KeyboardShortcuts` | Raw protocol framing or cipher logic |
| **`AppleTVCoreTests`** | `AppleTVCore`, `Testing`, `Foundation` | `SwiftUI`, `AppKit` |

`scripts/verify.sh` automatically enforces that `src/AppleTVCore/` contains zero `import SwiftUI` or `import AppKit` statements.

---

## 2. Network & Local Network Privacy Boundary

- **LAN-Only Runtime:** The desktop app communicates exclusively with Apple TVs on the user's local network (link-local / RFC 1918 subnets) via mDNS/Bonjour and TCP.
- **Explicit Bonjour Allowlist:** `src/AppleTVRemoteApp/Resources/Info.plist` restricts `NSBonjourServices` to:
  - `_companion-link._tcp`
  - `_airplay._tcp`
  - `_mediaremotetv._tcp`
- **No Unapproved Outbound Traffic:** No analytics SDKs, crash-reporting beacons, fingerprinting, or automatic external requests. (Any future opt-in GitHub Releases update checker in Phase 9 must be explicitly documented and user-controllable.)
- **Permission Denial Handling:** Never loop aggressively on DNSServiceError `-65570` / `PolicyDenied`; back off and show the Local Network permission guide.

---

## 3. Cryptography & Credential Boundary

- **Zero Custom Primitives:** All symmetric encryption, key agreement, signing, HKDF, and hashing MUST use **Apple `CryptoKit`**. SRP-6a MUST use vetted **`adam-fowler/swift-srp`** configured with RFC 5054 `N3072` + `SHA-512`.
- **Nonce Integrity:** ChaCha20-Poly1305 nonces strictly increment per frame per direction; a session must NEVER reuse a `(key, nonce)` pair. Counter reset happens exclusively after a fresh `Pair-Verify` produces new keys.
- **Keychain-Only Secrets:** Ed25519 private keys, controller pairing identities, and trusted TV public keys live ONLY in the macOS Keychain under service `com.tkoresearch.appletv-remote` with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
- **Log Redaction Invariant:** The following values MUST NEVER appear in `OSLog`, stdout, crash messages, or exported diagnostics:
  - 4-digit pairing PINs
  - SRP shared secrets (`S`), ephemeral keys, or proofs (`M1`, `M2`)
  - Ed25519 private key material
  - HKDF-derived transport keys or AEAD nonces
  - Raw text typed into secure/password RTI fields (`isSecureTextEntry == true`)

---

## 4. macOS Sandbox, Entitlements & Code Signing Boundary

- **Network Client Entitlement:** `com.apple.security.network.client` is enabled in `src/AppleTVRemoteApp/Resources/AppleTVRemote.entitlements`.
- **App Sandbox Strategy:** The macOS target ships unsandboxed in development builds (`com.apple.security.app-sandbox` = `false`) to allow smooth global Carbon hotkeys (`KeyboardShortcuts`), local Bonjour discovery, and consistent Keychain access without sandbox container friction. Re-evaluate sandboxing with Developer ID signing in Phase 9 (documented in `docs/decisions/` if changed).
- **Local Network TCC Persistence:** Changing ad-hoc code signing hashes on every rebuild can cause macOS to re-prompt for Local Network access during development; local dev builds use stable bundle ID `com.tkoresearch.appletv-remote` and Phase 9 targets Developer ID signing.
- **Global Hotkey Boundary:** Use standard Carbon hotkey registration (`KeyboardShortcuts`), **never** request full macOS Input Monitoring or Accessibility permissions just to listen for a summon shortcut.

---

## 5. Desktop App vs. Optional Web (`tkoresearch.com`) Boundary

- The desktop macOS binary and any future companion website (`appletv-remote.tkoresearch.com`) are strictly decoupled.
- Future optional infrastructure permitted by org policy (Vercel, Cloudflare DNS/R2/Images/Workers, Neon Postgres with dedicated `appletv_remote` schema, Upstash Redis) belongs in a separate repository or top-level `web/` folder if ever introduced — never bundled as a dependency of `AppleTVCore` or required for remote control operation.
- Every active Cloudflare or cloud service MUST be explicitly listed in [`README.md`](../README.md).

---

## 6. Agent Operational Boundary

- Never commit secrets, `.p12` certificates, provisioning profiles, or personal device identifiers.
- Never weaken `SWIFT_STRICT_CONCURRENCY: complete` or delete failing tests to get a green build.
- Never push to remote repositories or trigger notarization/release uploads without explicit user instruction.
- Always run `./scripts/verify.sh` before reporting completion of any task.
