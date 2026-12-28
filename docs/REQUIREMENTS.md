# Requirements Specification (`appleTV-remote`)

This document defines the complete functional, non-functional, UX, security, and distribution requirements for **AppleTV Remote**, along with a traceability matrix mapping each requirement to its target module, verification method, and delivery phase.

## Priority Legend

- **P0 (MVP):** Required for v1.0 release — core discovery, secure pairing, full remote control, trackpad clickpad, RTI keyboard, app launcher, and macOS desktop surfaces.
- **P1 (Polish):** Expected for a cohesive, production-grade macOS utility (Now Playing telemetry, sleep timer, custom nicknames, mechanical clicks, Homebrew Cask).
- **P2 (Extended):** Post-v1.0 enhancements (deep-link shortcuts, Apple Shortcuts/App Intents, multi-TV simultaneous split view, optional Sparkle auto-update feed).

---

## 1. Discovery & Connection (`REQ-DISC`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-DISC-01** | P0 | Auto-discover Apple TVs on the local network via Bonjour/mDNS (`_companion-link._tcp`, `_airplay._tcp`) using `Network.framework`. | Finds all awake/standby tvOS 15+ Apple TVs on LAN within 3 seconds without manual IP entry; deduplicates multi-service ads by device identifier. |
| **REQ-DISC-02** | P0 | Display a selectable device list showing friendly name, model identifier, OS version (when known), paired badge, and live reachability. | Users with 2+ Apple TVs can switch active target from the header pill, Menu Bar Extra, and Settings. |
| **REQ-DISC-03** | P1 | Support custom user-assigned nicknames per device (e.g., "Living Room 4K"). | Nicknames persist locally in `UserDefaults`, override mDNS name across all UI surfaces, and preserve original name in Settings. |
| **REQ-DISC-04** | P0 | Fast reconnect (`<200ms` target) to last-used paired Apple TV on app launch and after Mac wake-from-sleep (`NSWorkspace.didWakeNotification`). | Cached host/port opens directly via `Pair-Verify` in parallel with background mDNS refresh; automatically recovers from transient sleep disconnects. |
| **REQ-DISC-05** | P1 | Provide manual IP/hostname + Companion port fallback entry when mDNS multicast is blocked or across VLANs. | Connects directly to valid host:port and validates via `_systemInfo` handshake; reports clear timeout/refused errors. |
| **REQ-DISC-06** | P0 | Guide users gracefully when macOS Local Network permission is denied or unavailable. | Actionable empty state explains **System Settings → Privacy & Security → Local Network** with a retry button and deep-link helper. |

## 2. Pairing & Cryptography (`REQ-PAIR`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-PAIR-01** | P0 | Implement HAP `Pair-Setup` (M1–M6) using SRP-6a (RFC 5054 `N3072`, `SHA-512`) prompted by the 4-digit PIN displayed on the Apple TV. | Successfully pairs with physical Apple TV HD / 4K (tvOS 15–27) and passes deterministic mock server tests. |
| **REQ-PAIR-02** | P0 | Implement HAP `Pair-Verify` (M1–M4) using X25519 ECDH, Ed25519 identity verification, and HKDF-SHA512 directional session keys on reconnect. | Reconnects without re-prompting for a PIN; aborts immediately on signature mismatch (MITM protection). |
| **REQ-PAIR-03** | P0 | Encrypt all post-handshake Companion frames with ChaCha20-Poly1305 AEAD using monotonically incrementing 12-byte little-endian nonces and 4-byte header AAD. | Unit tests confirm decryption fails on any bit flip, replayed nonce, or altered frame header. |
| **REQ-PAIR-04** | P0 | Store all long-term Ed25519 identities and paired Apple TV credentials exclusively in the macOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`). | Zero secrets written to `UserDefaults`, plists, or log output. |
| **REQ-PAIR-05** | P0 | Support Unpair / Forget Device flow from device menu and Settings. | Removes Keychain entry, closes active socket, clears paired badge, and allows clean re-pairing. |
| **REQ-PAIR-06** | P0 | Handle invalid PIN, TV-canceled prompt, timeout, and lockout errors cleanly with retry state. | Displays non-jargon inline feedback inside the pairing sheet without crashing or leaving stale half-open sockets. |

## 3. Core Remote Controls (`REQ-CTRL`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-CTRL-01** | P0 | Full D-Pad directional navigation (`Up`, `Down`, `Left`, `Right`) with press-and-hold repeat (`_hidC` down/up semantics). | Short tap sends single discrete step; holding triggers smooth repeat (initial delay ~350ms, repeat interval ~110ms) and always sends release on cancel/unfocus. |
| **REQ-CTRL-02** | P0 | `Select` / OK action via clickpad center press, `Return`/`Enter`, or `Space` (when no text input is focused). | Reliable single click and long-press (for tvOS context menus / jiggle mode). |
| **REQ-CTRL-03** | P0 | `Menu` / `Back` button with short press (navigate back) and long press (return to Home screen). | Matches physical Siri Remote and iOS Control Center behavior. |
| **REQ-CTRL-04** | P0 | `TV` / `Home` button with short press (Apple TV app / Home) and long press (open tvOS Control Center). | Correctly distinguishes `<450ms` tap vs `≥450ms` hold. |
| **REQ-CTRL-05** | P0 | `Play` / `Pause` toggle button (`_hidC` / `_mcc`). | Reliably toggles media playback across Apple TV+, Netflix, YouTube, Plex, and Music. |
| **REQ-CTRL-06** | P0 | `Volume Up` / `Volume Down` (with hold repeat) and `Mute` toggle. | Sends Companion HID volume commands (`8`/`9`) and handles HDMI-CEC / HomePod volume gracefully when reported unavailable. |
| **REQ-CTRL-07** | P1 | `Siri` / Search trigger (`_hidC = 10` press-and-hold/tap) and `Captions` toggle (`_mcc = 12/13`). | Clearly indicates hold-to-talk vs search behavior; gracefully notes voice mic limitation if unsupported on Mac. |
| **REQ-CTRL-08** | P1 | Extended transport & TV controls: `Skip Backward`/`Forward` (±10s/15s via `_mcc = 7`), `Rewind`/`Fast Forward`, `Channel Up`/`Down`, `Guide`, `Screensaver`. | Available in the Companion Deck and via keyboard shortcuts without cluttering the compact remote face. |

## 4. Touch Clickpad & MacBook Trackpad (`REQ-TOUCH`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-TOUCH-01** | P0 | Interactive circular touch clickpad mimicking Siri Remote 3rd Gen + iOS Control Center using `_hidT` continuous coordinates and discrete click fallback. | Supports swipe Up/Down/Left/Right, slow scrub/drag, tap-to-focus, and center click. |
| **REQ-TOUCH-02** | P0 | Native MacBook two-finger trackpad scroll/swipe capture over the clickpad surface via `NSEvent` scroll phase handling. | Accurately distinguishes `began`/`changed`/`ended`/momentum phases; avoids accidental double-steps after momentum fling. |
| **REQ-TOUCH-03** | P1 | Optional two-finger scroll over the Volume rocker / lower chassis for smooth volume stepping (throttled ~130ms). | Can be toggled in Settings; includes subtle haptic/click feedback per step. |
| **REQ-TOUCH-04** | P1 | Clickpad sensitivity (Low / Medium / High) and Natural vs. Classic scroll direction toggle. | Persists in `UserDefaults` and applies immediately without reconnect. |
| **REQ-TOUCH-05** | P0 | Subtle visual touch ripple and directional highlight on the clickpad surface. | Rendered at 60fps/120fps ProMotion; replaced with subtle static highlight when `Reduce Motion` is enabled. |

## 5. Automatic Remote Text Input / Live Keyboard (`REQ-TEXT`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-TEXT-01** | P0 | Automatically detect active text input sessions on Apple TV via Companion RTI (`_tiStart`, `_tiStarted`, `_tiD`). | Slides open the MacBook keyboard drawer (or focuses badge in Mini mode) within 250ms when Apple TV shows a search, username, or password box. |
| **REQ-TEXT-02** | P0 | Stream typed characters, Backspace, and Return in real time via `_tiC` (`insertionText` / `textToAssert`) plus a batch "Send Text" mode. | Works reliably for both incremental search queries and full multi-character strings. |
| **REQ-TEXT-03** | P0 | Support direct clipboard paste (`⌘V`) with automatic newline sanitization for single-line fields. | Allows instant pasting of long passwords, URLs, and 2FA codes straight onto the TV screen. |
| **REQ-TEXT-04** | P0 | Clear field action and Submit (`Return`) button synchronized with the tvOS keyboard context. | Reflects active tvOS prompt label when provided by RTI metadata. |
| **REQ-TEXT-05** | P0 | Automatically mask input field using `SecureField` when RTI flags a password/secure text entry box. | Text is never echoed in plaintext in UI or logged to console/diagnostics. |

## 6. App Launcher & Favorites (`REQ-APPS`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-APPS-01** | P1 | Fetch installed tvOS apps via Companion `_fetchApps` command. | Displays app display name and bundle identifier, cached per device with manual refresh. |
| **REQ-APPS-02** | P1 | Instant searchable App Launcher (`⌘L` / `⌘F`) inside the Companion Deck. | Sub-50ms filtering across app names and bundle IDs; `Return` launches top match. |
| **REQ-APPS-03** | P1 | Launch apps by bundle identifier (or supported URL deep link) via `_launchApp`. | Launches app cleanly on tvOS and updates last-launched ordering. |
| **REQ-APPS-04** | P1 | Customizable Pinned Favorites row (up to 6 quick-launch apps per device). | Persists locally; supports pin/unpin and reordering in the App Launcher. |

## 7. Media Control & Now Playing (`REQ-MEDIA`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-MEDIA-01** | P0 | Dispatch Companion `_mcc` media commands (`Play`, `Pause`, `NextTrack`, `PreviousTrack`, `SkipBy`, `FF/RW Begin/End`, `Captions`). | Matches `MediaControlCommand` wire enum (`1–13`). |
| **REQ-MEDIA-02** | P1 | Display live Now Playing telemetry bar (title, subtitle/artist, active app name, playback state badge) via Phase 8 AirPlay 2 / tunneled MRP. | Updates in real time on push events without aggressive polling; gracefully collapses to compact state when idle or disconnected. |
| **REQ-MEDIA-03** | P1 | Display elapsed/total timecodes (`tabular-nums`) and interactive seek/skip scrubber. | Supports ±10s/15s buttons and drag-to-seek when duration is known. |
| **REQ-MEDIA-04** | P1 | Display cover/show artwork fetched via AirPlay 2 / MRP with bounded memory cache. | Crisp corner-radius presentation with fallback SF Symbol placeholder when unavailable. |
| **REQ-MEDIA-05** | P2 | Query and display current volume level (`_mcc = 5`) and slider control (`_mcc = 6`) when supported by connected output. | Automatically hides percentage slider when HDMI-CEC output reports discrete-only control. |

## 8. Power & Sleep Timer (`REQ-PWR`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-PWR-01** | P0 | Wake Apple TV (`_hidC = 13` / Wake sequence) and Sleep Apple TV (`_hidC = 12` / Control Center sleep fallback). | Shows confirmation option or deliberate long-press/dedicated button to avoid accidental TV shutoff. |
| **REQ-PWR-02** | P1 | Reflect awake vs. standby/unreachable status in the header and Menu Bar Extra. | Updates accurately after wake/sleep commands and Bonjour changes. |
| **REQ-PWR-03** | P1 | Built-in Sleep Timer with presets (`15m`, `30m`, `45m`, `60m`, `90m`, `Off`). | Displays live `tabular-nums` countdown badge; transmits Sleep command automatically on expiration and handles Mac sleep gracefully. |
| **REQ-PWR-04** | P2 | Optional Wake-on-LAN / AirPlay wake fallback for Apple TVs in deep standby. | Only attempted if primary Companion wake fails. |

## 9. macOS Native Surfaces & UX (`REQ-MAC`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-MAC-01** | P0 | **Standard Remote & Collapsible Companion Deck** (`320×660pt` compact / `660×660pt` expanded with `⌘⇧D`). | Smooth spring-animated drawer reveal for Live Keyboard, App Launcher, Extended Controls, and Now Playing. |
| **REQ-MAC-02** | P0 | **Floating PiP Mini Remote** (`⌘⇧M`): `236×340pt` always-on-top borderless `NSPanel` with `canJoinAllSpaces` and drag-by-background. | Stays accessible above fullscreen video/work windows without stealing focus unnecessarily. |
| **REQ-MAC-03** | P0 | **Menu Bar Extra** (`MenuBarExtra`) with quick playback, D-pad/Home/Back, device switcher, mode toggle, and optional "Hide Dock Icon" mode. | Closing main window keeps Menu Bar Extra alive; single click gives instant access. |
| **REQ-MAC-04** | P1 | Persistent window frame restoration stored separately for Standard Remote, Expanded Deck, and Mini Remote. | Restores cleanly onto visible display bounds even after disconnecting an external monitor. |
| **REQ-MAC-05** | P1 | User-customizable global summon/hide hotkey (default `⌘⇧T`) powered by `KeyboardShortcuts`. | Summons or dismisses remote from any macOS Space or app. |
| **REQ-MAC-06** | P1 | Force Touch haptic feedback (`NSHapticFeedbackManager`) + optional synthesized mechanical click audio (muted/enabled toggle). | Subtle, crisp feedback aligned with physical presses and volume steps; respects system sound preferences. |
| **REQ-MAC-07** | P1 | Native macOS Settings window (`⌘,`) with tabs: General, Devices, Controls & Trackpad, Shortcuts, Privacy & Diagnostics. | Follows macOS HIG `TabView` settings layout and allows exporting redacted diagnostics. |

## 10. Keyboard Shortcuts & Accessibility (`REQ-A11Y`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-A11Y-01** | P0 | Full physical laptop keyboard mapping (`↑↓←→`/`WASD`, `Enter`, `Space`/`K`, `Esc`/`Backspace`, `H`, `M`, `+/-`, `J`/`L`, `⌘V`, `⌘L`, `⌘R`, `⌘⇧D`, `⌘⇧M`). | Inactive while focused inside a text input field to prevent hijacking typing. |
| **REQ-A11Y-02** | P1 | Interactive Keyboard Shortcuts Cheat-Sheet modal (`?` or `⌘/`). | Shows current global hotkey and all local bindings cleanly. |
| **REQ-A11Y-03** | P0 | Complete VoiceOver support (`accessibilityLabel`, `accessibilityHint`, `accessibilityValue`, grouped traits). | Every button, slider, clickpad direction, and status indicator is unambiguously navigable by VoiceOver. |
| **REQ-A11Y-04** | P0 | Full Keyboard Access (`Tab` / `Shift+Tab` focus ring traversal) and `Reduce Motion`, `Reduce Transparency`, `Increase Contrast` support. | Zero focus traps; crisp fallback surfaces when transparency/motion are reduced. |
| **REQ-A11Y-05** | P0 | WCAG 2.1 AA contrast (`≥ 4.5:1` text, `≥ 3:1` UI boundaries) across Light and Dark modes. | Verified against semantic color tokens in `docs/BRAND.md`. |

## 11. Non-Functional Requirements (`REQ-NFR`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-NFR-01** | P0 | Input-to-wire dispatch latency `<50ms` (p95) on local Wi-Fi/Ethernet. | Measured timestamp delta between button/key event and `NWConnection.send` completion. |
| **REQ-NFR-02** | P0 | Cached reconnect latency `<200ms` (p95) when target Apple TV is awake on LAN. | Verified in mock timing tests and HITL testing. |
| **REQ-NFR-03** | P1 | Resource budget: `<60MB` idle RSS, `<1%` idle CPU, zero busy-wait polling loops. | Verified via Activity Monitor / Instruments on Apple Silicon. |
| **REQ-NFR-04** | P0 | Strict privacy: 100% LAN-local runtime, zero analytics/telemetry, zero cloud dependencies. | Verified by inspecting network connections and code boundaries. |
| **REQ-NFR-05** | P0 | Compatibility with tvOS 15–27 (Apple TV HD, 4K 1st/2nd/3rd Gen+) and macOS 15.0+ Universal (`arm64` + `x86_64`). | Target matrix checked in `project.yml` and HITL checklist. |
| **REQ-NFR-06** | P0 | Strict Swift 6 concurrency (`SWIFT_STRICT_CONCURRENCY: complete`) and zero-warning builds. | Enforced by `./scripts/verify.sh` and `xcodebuild`. |

## 12. Packaging & Distribution (`REQ-DIST`)

| ID | Priority | Requirement | Acceptance Criteria |
| :--- | :---: | :--- | :--- |
| **REQ-DIST-01** | P0 | Properly configured `.app` bundle with `Info.plist` Bonjour keys (`NSLocalNetworkUsageDescription`, `NSBonjourServices`) and entitlements. | Built reproducibly via `./scripts/build-app.sh`. |
| **REQ-DIST-02** | P1 | Universal (`arm64` + `x86_64`) `.dmg` packaging script with Developer ID signing & Apple notarization hooks. | Produces clean drag-to-Applications disk image in `dist/`. |
| **REQ-DIST-03** | P1 | Homebrew Cask formula (`Casks/appletv-remote.rb`) template ready for tap/repo release. | `brew audit --cask` passes when release SHA/URL are populated. |
| **REQ-DIST-04** | P2 | Unobtrusive, opt-in GitHub Releases update checker (disabled in local offline mode unless enabled). | Never blocks startup or sends device telemetry. |

---

## Requirements Traceability Matrix

| Requirement Group | Target Module(s) | Verification Method | Delivery Phase |
| :--- | :--- | :--- | :---: |
| `REQ-DISC-01..06` | `AppleTVCore/Discovery`, `AppleTVRemoteUI/Views` | Mock browser unit tests + HITL LAN scan | Phase 3 & 6 |
| `REQ-PAIR-01..06` | `AppleTVCore/Crypto`, `AppleTVCore/Security`, `AppleTVCore/Companion` | HAP/SRP-6a vectors + `SimulatedAppleTV` + HITL PIN pair | Phase 2 |
| `REQ-CTRL-01..08` | `AppleTVCore/Models`, `AppleTVCore/Companion`, `AppleTVRemoteUI` | Wire-frame unit tests + hold-repeat timer tests + HITL | Phase 4 & 6 |
| `REQ-TOUCH-01..05` | `AppleTVCore/Companion`, `AppleTVRemoteUI/Input` | Touch coordinate/phase unit tests + MacBook trackpad HITL | Phase 4 & 7 |
| `REQ-TEXT-01..05` | `AppleTVCore/Companion/RTI`, `AppleTVRemoteUI/Views` | RTI payload encode/decode tests + paste sanitization tests + HITL | Phase 5 |
| `REQ-APPS-01..04` | `AppleTVCore/Companion`, `AppleTVRemoteUI/Views` | `_fetchApps`/`_launchApp` mock tests + search/pin unit tests | Phase 5 & 6 |
| `REQ-MEDIA-01..05` | `AppleTVCore/Companion`, `AppleTVCore/AirPlayMRP`, `AppleTVRemoteUI` | `_mcc` vector tests + Protobuf MRP decode tests + HITL | Phase 4 & 8 |
| `REQ-PWR-01..04` | `AppleTVCore/Companion`, `AppleTVRemoteUI/State` | Sleep timer clock tests + wake/sleep command tests | Phase 4 & 6 |
| `REQ-MAC-01..07` | `AppleTVRemoteApp`, `AppleTVRemoteUI` | `xcodebuild` app compile + window bounds unit tests + manual UX check | Phase 6 |
| `REQ-A11Y-01..05` | `AppleTVRemoteUI` | Keyboard router unit tests + VoiceOver / Contrast audit | Phase 7 |
| `REQ-NFR-01..06` | All targets, `scripts/verify.sh` | `./scripts/verify.sh`, Instruments check, strict concurrency | All Phases |
| `REQ-DIST-01..04` | `scripts/build-app.sh`, `project.yml`, `Info.plist` | Release `xcodebuild`, DMG mount & Gatekeeper/notary check | Phase 9 |
