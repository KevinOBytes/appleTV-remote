# Brand Guidelines (`appleTV-remote`)

## 1. Brand Identity

| Field | Value |
| :--- | :--- |
| **Product Name** | AppleTV Remote |
| **Repository / Slug** | `appleTV-remote` |
| **Bundle Identifier** | `com.tkoresearch.appletv-remote` |
| **Parent Organization** | TKO Research (`tkoresearch.com`) |
| **Optional Companion Domain** | `appletv-remote.tkoresearch.com` (not required for desktop runtime) |
| **Personality** | Machined, calm, unmistakable, Apple-hardware-adjacent without impersonating Apple |

> **Trademark Compliance:** Always include a clear non-affiliation notice in `README.md`, Settings → About, and any public download page: Apple, Apple TV, Siri Remote, MacBook, macOS, tvOS, and AirPlay are trademarks of Apple Inc. AppleTV Remote is an independent utility by TKO Research.

---

## 2. Semantic Color Tokens

Defined in `src/AppleTVRemoteUI/Theme/RemoteTheme.swift` and verified for WCAG 2.1 AA contrast:

| Token | Dark Mode | Light Mode | Usage Role |
| :--- | :---: | :---: | :--- |
| `chassisBackground` | `#111318` | `#F2F4F7` | Primary remote body / window backdrop |
| `surfaceElevated` | `#1E222B` | `#FFFFFF` | Buttons, clickpad ring, companion cards |
| `surfacePressed` | `#2A303D` | `#E5E8EE` | Active/depressed button state |
| `clickpadCenter` | `#151820` | `#F6F7FA` | Center Select button well inside clickpad |
| `specularBorder` | `rgba(255,255,255,0.09)` | `rgba(15,23,42,0.10)` | 1pt hairline rim light around hardware surfaces |
| `primaryInk` | `#F5F7FA` | `#111827` | Primary labels, active glyphs, headings (contrast `> 12:1`) |
| `secondaryInk` | `#9CA3AF` | `#4B5563` | Subtitles, hints, inactive icons (contrast `≥ 4.6:1`) |
| `accentIce` | `#38BDF8` | `#0284C7` | Active RTI keyboard indicator, focus rings, selected device |
| `statusConnected` | `#34D399` | `#059669` | Paired & connected live indicator dot |
| `statusPairing` | `#FBBF24` | `#D97706` | Discovering / connecting / PIN pairing pulse |
| `statusOffline` | `#F87171` | `#DC2626` | Disconnected / error / Local Network denied |
| `siriGlow` | `#60A5FA` → `#A78BFA` | `#2563EB` → `#7C3AED` | Subtle gradient accent reserved solely for Siri button active state |

---

## 3. Typography

Zero bundled external fonts needed — leverages Apple system fonts for crisp offline rendering and macOS cohesion:

- **UI & Headings:** `SF Pro Display` / `SF Pro Text` (`Font.system(...)`)
- **Hardware Labels & Pills:** `SF Pro Rounded` (subtle warmth on device badges and timers)
- **Timecodes, PINs, Bundle IDs, Port Numbers:** `SF Mono` with `.monospacedDigit()` (`tabular-nums`) so countdowns and progress bars never jitter
- **Icons:** **SF Symbols** (`.hierarchical` / `.monochrome` rendering, consistent `.medium` weight matching button stroke balance)

---

## 4. App Icon Specification (1024×1024 macOS Squircle)

To be generated cleanly in Phase 6/9 inside `Assets.xcassets/AppIcon.appiconset`:

- **Grid:** Standard Apple macOS 1024×1024 squircle (`824×824` optical body centered with drop shadow margin).
- **Backdrop:** Deep anodized slate gradient (`#1D222B` top → `#0D0F14` bottom) with subtle matte micro-grain feel.
- **Hero Motif:** Centered minimalist vertical remote silhouette styled in brushed aluminum/titanium edge lighting, dominated by a crisp circular clickpad ring and tiny recessed center well.
- **Accent Detail:** One subtle ice-blue luminescent indicator dot (`#38BDF8`) at the top edge evoking an active wireless connection (no garish TV screens, no literal Apple logo).

---

## 5. Microcopy & Tone of Voice

Clear, calm, concise, and free of protocol jargon in user-facing UI:

| Context | Preferred Copy | Avoid |
| :--- | :--- | :--- |
| **Empty LAN scan** | `"Searching for Apple TVs on your Wi-Fi…"` | `"Polling _companion-link._tcp mDNS records"` |
| **Local Network denied** | `"Allow Local Network access in System Settings so AppleTV Remote can find your Apple TV."` | `"DNSServiceError -65570 PolicyDenied"` |
| **PIN Pairing prompt** | `"Enter the 4-digit code shown on Living Room 4K."` | `"Input SRP-6a M3 challenge passphrase"` |
| **Connected badge** | `"Connected"` (tooltip shows host & OS) | `"E_OPACK AEAD session active"` |
| **RTI Keyboard active** | `"Apple TV is ready for typing"` | `"_tiStarted NSKeyedArchiver received"` |
| **Unpair confirmation** | `"Forget Living Room 4K? You'll enter a new PIN next time you connect."` | `"Delete Keychain Ed25519 tuple?"` |

---

## 6. Distribution & Optional Web Identity

- **DMG Background:** Clean dark minimalist canvas (`600×400 pt`) showing the App Icon → arrow → `/Applications` folder, subtitle `"Control your Apple TV from your Mac."`
- **Optional Website (`appletv-remote.tkoresearch.com`):** Follow the same Space Black / Ice-Blue palette, hero remote screenshot, single-click DMG download button, Homebrew Cask copy snippet, privacy summary ("100% local. Zero telemetry."), and trademark disclaimer.
