# System Architecture (`appleTV-remote`)

![System Architecture](diagrams/system-architecture.svg)

**AppleTV Remote** is a strictly layered, 100% native macOS application written in Swift 6. It separates headless, UI-agnostic protocol and cryptography logic (`AppleTVCore`) from presentation and MacBook input handling (`AppleTVRemoteUI`) and macOS lifecycle wiring (`AppleTVRemoteApp`).

---

## 1. Layered Module Architecture

| Target | Path | Allowed Imports | Responsibilities |
| :--- | :--- | :--- | :--- |
| **`AppleTVCore`** | `src/AppleTVCore/` | `Foundation`, `Network`, `CryptoKit`, `Security`, `OSLog`, vetted SPM crypto/protobuf libs | Domain models (`Sendable`), Bonjour discovery (`NWBrowser`), `TransportChannel` abstraction, `OPACK` & `TLV8` codecs, HAP Pair-Setup/Verify, ChaCha20-Poly1305 framing, Companion Link client (`_hidC`, `_hidT`, `_ti*`, `_fetchApps`, `_launchApp`, `_mcc`, `_systemInfo`), Phase 2 AirPlay 2 / MRP tunnel, Keychain store. **Zero `SwiftUI` or `AppKit` imports.** |
| **`AppleTVRemoteUI`** | `src/AppleTVRemoteUI/` | `AppleTVCore`, `SwiftUI`, `AppKit`, `AVFoundation` (optional synthesized click) | `@MainActor @Observable` `RemoteSessionStore`, Siri Remote & Companion Deck views, Mini Remote & Menu Bar views, pairing sheet, RTI keyboard drawer, App Launcher, Now Playing bar, MacBook trackpad/scroll/keyboard routers, theme tokens, haptics, VoiceOver labels. |
| **`AppleTVRemoteApp`** | `src/AppleTVRemoteApp/` | `AppleTVCore`, `AppleTVRemoteUI`, `SwiftUI`, `AppKit`, `KeyboardShortcuts` | `@main` app entry point, window & floating `NSPanel` controllers, `MenuBarExtra`, `NSWorkspace` wake/sleep observer, `Info.plist` Bonjour keys, entitlements. |
| **`AppleTVCoreTests`** | `src/AppleTVCoreTests/` | `AppleTVCore`, `Testing`, `Foundation` | Wire-format unit tests, cryptographic test vectors, `MockTransportChannel` & `SimulatedAppleTV` integration suite. |

---

## 2. Discovery & Session Lifecycle

![Discovery and Session Lifecycle](diagrams/discovery-and-session-lifecycle.svg)

1. **Fast Path Reconnect:** On launch (or `NSWorkspace.didWakeNotification`), `RemoteSessionStore` reads the last-used `AppleTVDevice` metadata and checks Keychain for saved pairing credentials. If present, it immediately attempts TCP connect + `Pair-Verify` (targeting `<200ms`).
2. **Parallel Bonjour Discovery:** `BonjourDeviceBrowser` (`NWBrowser`) browses both `_companion-link._tcp.local.` and `_airplay._tcp.local.`. TXT records (`rpMac`, `rpMd`, `rpBA`, `rpVr`, `deviceid`) merge duplicate advertisements into a single `AppleTVDevice` entry.
3. **Reconnect Strategy:** Transient drops trigger bounded exponential backoff (`0.5s → 1s → 2s → 4s → 8s`, capped) with jitter, canceled immediately on manual disconnect, device switch, or Mac sleep.
4. **Local Network TCC:** If `NWBrowser` transitions to `.waiting` with `PolicyDenied` / DNSServiceError `-65570`, `AppleTVCore` surfaces `AppleTVError.localNetworkPermissionDenied` so the UI displays actionable recovery guidance.

---

## 3. Companion Link Wire Protocol Specification

### 3.1 Frame Format (4-Byte Header)

Every Companion Link TCP message starts with a 4-byte header:

```text
Byte 0       : frameType (UInt8)
Bytes 1..3   : payloadLength (24-bit unsigned big-endian integer)
Bytes 4..N   : payload (raw OPACK before auth, or ChaCha20-Poly1305 ciphertext + 16-byte tag after auth)
```

| `frameType` | Name | Phase | Description |
| :---: | :--- | :--- | :--- |
| `0x01` | `NoOp` | Framing | Keepalive / no-op frame |
| `0x03` | `PS_Start` | Pair-Setup | Starts SRP-6a setup (contains TLV8 in OPACK `_pd`) |
| `0x04` | `PS_Next` | Pair-Setup | Subsequent SRP-6a / Ed25519 exchange frames |
| `0x05` | `PV_Start` | Pair-Verify | Starts X25519 verify handshake (`_auTy = 4`) |
| `0x06` | `PV_Next` | Pair-Verify | Completes mutual Ed25519 signature check |
| `0x07` | `U_OPACK` | Unencrypted | Unencrypted OPACK envelope |
| `0x08` | `E_OPACK` | Post-Auth | ChaCha20-Poly1305 encrypted OPACK envelope |
| `0x09` | `P_OPACK` | Paired | Paired OPACK frame |

### 3.2 OPACK Serialization (CoreUtils Binary Format)

OPACK is Apple's compact self-describing binary format used inside Companion payloads. Top-level messages are dictionaries containing keys like `_i` (command/event ID), `_t` (message type: `1`=event, `2`=request, `3`=response), `_x` (transaction XID), and `_c` (content dictionary).

| Tag Range | Type | Notes |
| :--- | :--- | :--- |
| `0x01` / `0x02` | `true` / `false` | Boolean literals |
| `0x04` | `null` | Null literal |
| `0x08..0x2F` | Small Int (`0..39`) | Inline unsigned integer |
| `0x30..0x33` | Int (`UInt8/16/32/64`) | Little-endian integer bytes |
| `0x35` / `0x36` | `Float32` / `Float64` | IEEE 754 little-endian |
| `0x40..0x64` | UTF-8 String | Inline length `0..32`, extended lengths `0x61..0x64` |
| `0x70..0x94` | Raw Bytes (`Data`) | Inline length `0..32`, extended lengths `0x91..0x94` |
| `0xA0..0xBF` | Back-reference | Interned object index (`0..31`) to compress repeated keys |
| `0xD0..0xDF` | Array | Length `0..14`, `0xDF` terminated by `0x03` |
| `0xE0..0xEF` | Dictionary | Key-value pair count `0..14`, `0xEF` terminated by `0x03` |
| `0x05` | UUID | 16 raw bytes |

> **Implementation note:** Write golden round-trip and back-reference decoding tests in `AppleTVCoreTests` before hooking up live sockets.

### 3.3 HAP Pairing & Transport Encryption

![Pairing and Crypto Flow](diagrams/pairing-and-crypto-flow.svg)

#### Pair-Setup (M1–M6, First Time Only)
- Wrapped in OPACK `{ "_pd": <TLV8 bytes>, "_pwTy": 1 }` over `PS_Start` (`0x03`) / `PS_Next` (`0x04`).
- **SRP-6a Parameters:** RFC 5054 `N3072` safe prime, generator `g = 5`, hash `SHA-512`, username `"Pair-Setup"`, password = 4-digit TV PIN (`"1234"`). Implemented via vetted `adam-fowler/swift-srp`.
- **M1→M2:** Client sends `State=1, Method=0`; TV returns `Salt`, `PublicKey (B)`.
- **M3→M4:** Client computes shared secret `S`, sends `PublicKey (A)` + `Proof (M1)`; TV verifies and responds with `Proof (M2)`.
- **M5→M6:** Client derives encryption key via `HKDF-SHA512(salt: "Pair-Setup-Encrypt-Salt", info: "Pair-Setup-Encrypt-Info", ikm: S)`, encrypts controller Ed25519 identity + signature (`ChaCha20-Poly1305`, nonce `"PS-Msg05"`), sends M5; TV verifies, persists controller key, and responds with encrypted TV Ed25519 identity + signature (`"PS-Msg06"`).
- **Persistence:** Controller Ed25519 keypair, controller UUID, and TV Ed25519 public key are stored in macOS Keychain.

#### Pair-Verify (M1–M4, Every Reconnect)
- Wrapped in OPACK `{ "_pd": <TLV8 bytes> }` over `PV_Start` (`0x05`) / `PV_Next` (`0x06`).
- **M1→M2:** Ephemeral **X25519** key exchange produces shared secret `sharedSecret`; HKDF-SHA512 derives verify key (`"Pair-Verify-Encrypt-Salt"` / `"Pair-Verify-Encrypt-Info"`). TV signs `(tvCurvePub || tvId || clientCurvePub)` with its Ed25519 long-term key, encrypted with nonce `"PV-Msg02"`.
- **M3→M4:** Client verifies TV's Ed25519 signature against Keychain, then sends its own encrypted Ed25519 signature (`"PV-Msg03"`). TV replies `State=4`.

#### Encrypted Transport (`E_OPACK`, Frame Type `0x08`)
- **Key Derivation:** Two directional 32-byte keys from `sharedSecret`:
  - Outgoing (Mac → TV): `HKDF-SHA512(ikm: sharedSecret, salt: Data(), info: "ClientEncrypt-main")`
  - Incoming (TV → Mac): `HKDF-SHA512(ikm: sharedSecret, salt: Data(), info: "ServerEncrypt-main")`
- **AEAD Construction:** `ChaCha20-Poly1305` (via `CryptoKit.ChaChaPoly`):
  - **Nonce:** 12 bytes = `0x00000000` + 8-byte little-endian monotonic counter (`sendCounter` / `recvCounter`, starting at `0`, incremented per frame).
  - **AAD:** The exact 4-byte frame header (`[0x08, lenHi, lenMid, lenLo]`), where length includes the 16-byte Poly1305 auth tag.
  - **Failure handling:** Any authentication failure immediately terminates the socket and forces a fresh `Pair-Verify`.

### 3.4 Companion Commands & Event Mapping

Post-auth handshake sequence: `_systemInfo` → `_touchStart` (`_width: 1000.0, _height: 1000.0, _tFl: 0`) → `_sessionStart` (`_srvT: "com.apple.tvremoteservices", _sid: localSid`) → `TVRCSessionStart` (`ProtocolVersionKey: "1.2"`) → `_tiStart` (`{}`) → `_interest` (`_regEvents: ["_iMC"]`).

| Feature | `_i` Identifier | Request / Event Payload (`_c`) |
| :--- | :--- | :--- |
| **Session Info** | `_systemInfo` | Exchanges device model, OS version, name, and capabilities after `Pair-Verify` |
| **Discrete Buttons** | `_hidC` | `_hBtS`: `1` = press down, `2` = release up; `_hidC`: `HidCommand` (`1`–`19`) |
| **Touch Clickpad** | `_hidT` | Event (`_t=1`): `_cx` / `_cy` (`Int` `0...1000`), `_tPh`: `1`=press, `3`=hold, `4`=release, `5`=click, `_tFg`: `1`, `_ns`: elapsed ns |
| **RTI Start / State** | `_tiStart` / `_tiStarted` / `_tiD` | tvOS notifies Mac when a text input gains focus; `_tiD` contains `NSKeyedArchiver` binary plist (`sessionUUID`, `docSt`, prompt, secure-entry trait) |
| **RTI Text Injection** | `_tiC` | Event (`_t=1`): `_tiV: 1`, `_tiD`: `NSKeyedArchiver` binary plist (`insertionText`, `textToAssert` clear) |
| **List Apps** | `FetchLaunchableApplicationsEvent` | `{}` → response `_c` maps bundle identifiers to display names |
| **Launch App** | `_launchApp` | `_bundleID`: e.g. `"com.apple.TVWatchList"` or `_urlS` for URL deep links (`://`) |
| **Attention State** | `FetchAttentionState` | `{}` → response `_c["state"]` (`1`=Asleep, `2`=Screensaver, `3`=Awake, `4`=Idle) |
| **Media Control** | `_mcc` | `_mcc`: `MediaControlCommand` (`1`–`13`), optional `_vol` (float 0..1) or `_skpS` (skip seconds) |

#### Complete `HidCommand` Codes (`_hidC`)

| Code | Name | Code | Name | Code | Name |
| :---: | :--- | :---: | :--- | :---: | :--- |
| `1` | `Up` | `8` | `VolumeUp` | `15` | `ChannelUp` |
| `2` | `Down` | `9` | `VolumeDown` | `16` | `ChannelDown` |
| `3` | `Left` | `10` | `Siri` | `17` | `Guide` |
| `4` | `Right` | `11` | `Screensaver` | `18` | `PageUp` |
| `5` | `Menu` | `12` | `Sleep` | `19` | `PageDown` |
| `6` | `Select` | `13` | `Wake` | | |
| `7` | `Home` | `14` | `PlayPause` | | |

#### Complete `MediaControlCommand` Codes (`_mcc`)

| Code | Name | Code | Name |
| :---: | :--- | :---: | :--- |
| `1` | `Play` | `8` | `FastForwardBegin` |
| `2` | `Pause` | `9` | `FastForwardEnd` |
| `3` | `NextTrack` | `10` | `RewindBegin` |
| `4` | `PreviousTrack` | `11` | `RewindEnd` |
| `5` | `GetVolume` | `12` | `GetCaptionSettings` |
| `6` | `SetVolume` | `13` | `SetCaptionSettings` |
| `7` | `SkipBy` | | |

### 3.5 Phase 8: AirPlay 2 / Tunneled MRP (Now Playing & Artwork)

Since tvOS 15, standalone MRP (`_mediaremotetv._tcp`) is closed by default and **tunneled over AirPlay 2** (`_airplay._tcp`). Phase 8 adds an optional secondary `actor AirPlayMRPSession`:
- Establishes an AirPlay RTSP/HAP event session alongside Companion Link.
- Decodes Protobuf `NowPlayingInfo` updates (using `apple/swift-protobuf`) for title, artist/subtitle, active app bundle ID, playback state, elapsed/total duration, and cover artwork.
- If the AirPlay tunnel fails or is unpaired, the app degrades gracefully and keeps Companion remote controls 100% functional.

---

## 4. UI Window Modes & Input Routing

![UI Window Modes and Input Routing](diagrams/ui-window-modes-and-input-routing.svg)

A single `@MainActor @Observable final class RemoteSessionStore` drives all three macOS surfaces simultaneously so state (selected device, connection badge, playback status, RTI prompt, sleep timer) is always synchronized.

---

## 5. Concurrency Model (Swift 6)

- **`actor CompanionConnection`**: Owns the `TransportChannel`, XID request/response continuation map, `sendCounter`/`recvCounter` nonces, and encrypted read loop. Cancels all pending continuations cleanly on disconnect.
- **`actor BonjourDeviceBrowser`**: Owns `NWBrowser` instances and emits merged snapshots via `AsyncStream<[AppleTVDevice]>`.
- **`actor AirPlayMRPSession`** (Phase 8): Isolated AirPlay 2 / MRP metadata session.
- **`@MainActor @Observable RemoteSessionStore`**: Consumes `AsyncStream<RemoteEvent>` from actors, enforces press/release symmetry on `cancel()` / window blur, and publishes minimal diffs to SwiftUI.

---

## 6. Persistence Model

| Store | Data Saved | Security Class |
| :--- | :--- | :--- |
| **macOS Keychain** | Controller Ed25519 private key, controller identifier, paired TV Ed25519 public key per device ID | `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` |
| **`UserDefaults`** | Last-used device ID, custom nicknames, pinned favorite app bundle IDs (max 6/device), window frames (Standard/Deck/Mini), trackpad sensitivity, scroll inversion, sound/haptic toggles, hide-Dock-icon toggle | Non-sensitive preferences only |
| **In-Memory Cache** | Fetched app list (also optional non-sensitive JSON cache in `Application Support`), Now Playing artwork (`NSCache` bounded to 16 MB) | Ephemeral / regenerable |

---

## 7. Testing & Simulation Architecture

All socket I/O sits behind the `TransportChannel` protocol (`src/AppleTVCore/Protocols/AppleTVClientProtocol.swift`). Tests inject a deterministic `MockTransportChannel` connected to an in-memory `SimulatedAppleTV` actor capable of completing `Pair-Setup`, `Pair-Verify`, encrypted `E_OPACK`, `_hidC`/`_hidT`, `_tiStart`/`_tiC`, `_fetchApps`/`_launchApp`, and `_mcc` — enabling full end-to-end verification in CI and offline environments without physical hardware. See [TESTING.md](TESTING.md).
