---
name: companion-protocol
description: Implementation and testing guardrails for Apple TV Companion Link (OPACK, TLV8, HAP Pair-Setup/Verify, ChaCha20-Poly1305, _hidC/_hidT, RTI _ti*, _fetchApps/_launchApp, _mcc) and AirPlay 2/MRP inside AppleTVCore.
---

# Companion Protocol Skill (`AppleTVCore`)

Use this skill whenever editing files under `src/AppleTVCore/` related to codecs, cryptography, pairing, discovery, sockets, or Apple TV commands.

## Mandatory Invariants

1. **Zero UI imports:** Never import `SwiftUI` or `AppKit` in `src/AppleTVCore/`.
2. **Swift 6 strict concurrency:** Isolate mutable connection state, nonce counters, and XID continuation maps inside `actor` types (`CompanionConnection`, `BonjourDeviceBrowser`, `AirPlayMRPSession`). All model types must conform to `Sendable`.
3. **Validated crypto only:**
   - Use **Apple `CryptoKit`** for Ed25519, X25519, ChaCha20-Poly1305 AEAD, HKDF-SHA512, and SHA-512.
   - Use **`adam-fowler/swift-srp`** configured with RFC 5054 `N3072` and `SHA-512` for `Pair-Setup` SRP-6a. Never hand-roll modular exponentiation or symmetric ciphers.
4. **Log redaction:** Never log PINs, SRP secrets/proofs, Ed25519 private keys, HKDF keys, nonces, or secure RTI password text.
5. **Transport abstraction:** Route all TCP I/O through `TransportChannel` so `MockTransportChannel` and `SimulatedAppleTV` exercise every state machine deterministically without physical hardware.

## Wire-Format Checklist

- **Frame Header (4 bytes):** `[frameType: UInt8, lenHi, lenMid, lenLo]` (24-bit big-endian payload length).
- **Frame Types:** `0x01` NoOp, `0x03` PS_Start, `0x04` PS_Next, `0x05` PV_Start, `0x06` PV_Next, `0x07` U_OPACK, `0x08` E_OPACK, `0x09` P_OPACK.
- **OPACK:** Support bools, null, inline & extended ints, float32/64, UTF-8 strings, raw `Data`, UUID, arrays, dictionaries, and `0xA0..0xC0` (`0xC1..0xC4` extended) back-reference interning. Test round-trips and repeated-key compression.
- **TLV8:** Concatenate fragmented chunks sharing the same tag (`> 255` bytes) strictly in order; never reorder keys during decode.
- **HAP Pair-Setup (M1–M6):** Username `"Pair-Setup"`, password = 4-digit TV PIN (`_pwTy = 1`). Use `SRPConfiguration<SHA512>(.N3072, padGeneratorForProof: false)`. Encrypt M5/M6 with HKDF-SHA512 (`"Pair-Setup-Encrypt-Salt"` / `"Pair-Setup-Encrypt-Info"`) and 12-byte zero-padded nonces `"PS-Msg05"` / `"PS-Msg06"`.
- **HAP Pair-Verify (M1–M4):** Ephemeral X25519 (`_auTy = 4`) + Ed25519 mutual signatures (`"PV-Msg02"` / `"PV-Msg03"`). Verify TV signature against Keychain before sending M3.
- **AEAD Transport (`E_OPACK`, `0x08`):**
  - Outgoing key: `HKDF-SHA512(sharedSecret, salt: Data(), info: "ClientEncrypt-main")`
  - Incoming key: `HKDF-SHA512(sharedSecret, salt: Data(), info: "ServerEncrypt-main")`
  - Nonce: `0x00000000` + 8-byte little-endian counter starting at `0`, strictly incremented per frame per direction.
  - AAD: exact 4-byte frame header where length includes the 16-byte auth tag.
  - On decryption failure: close socket immediately and clear pending continuations.
- **Commands:**
  - Handshake: `_systemInfo` → `_touchStart` → `_sessionStart` → `TVRCSessionStart` → `_tiStart` → `_interest` (`_iMC`).
  - Buttons (`_hidC`): inner key `"_hidC"` (`HidCommand` raw value `1–19`), `_hBtS` (`1`=press, `2`=release). Always guarantee release on cancel!
  - Touch (`_hidT`, event `_t=1`): `_cx`/`_cy` (`Int` `0...1000`), `_tPh` (`1`=press, `3`=hold, `4`=release, `5`=click), `_tFg: 1`, `_ns` elapsed ns.
  - RTI (`_tiStart`, `_tiStarted`, `_tiD`, `_tiC`): decode `NSKeyedArchiver` binary plist defensively; flag `isSecureTextEntry` to mask UI input.
  - Apps: `FetchLaunchableApplicationsEvent`, `_launchApp` (`_bundleID` or `_urlS`).
  - Media (`_mcc`): `MediaControlCommand` raw value `1–13`.

## Verification

After any protocol change, add targeted unit/mock tests in `src/AppleTVCoreTests/` and run `./scripts/verify.sh`.
