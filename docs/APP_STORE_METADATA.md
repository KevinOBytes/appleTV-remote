# Mac App Store Metadata — TKO Remote for Apple TV

Copy-ready, character-limit-checked App Store Connect listing fields for `com.tkoresearch.appletv-remote`.

---

## App Information

- **App Name** (23 / 30 chars):
  `TKO Remote for Apple TV`
- **Subtitle** (22 / 30 chars):
  `Native Mac Siri Remote`
- **Bundle ID:** `com.tkoresearch.appletv-remote`
- **SKU:** `tko-remote-appletv-macos`
- **Primary Category:** `Utilities`
- **Secondary Category:** `Entertainment`
- **Age Rating:** `4+`
- **Copyright:** `© 2026 TKOResearch LLC`

---

## Version Information (1.0.0)

- **Promotional Text** (158 / 170 chars):
  `Control your Apple TV right from your Mac with trackpad gestures, live keyboard typing, quick app launching, floating PiP Mini Remote, and Menu Bar access.`

- **Keywords** (95 / 100 chars):
  `apple tv,remote,siri remote,tvos,trackpad,keyboard,menu bar,airplay,media control,home theater`

- **Support URL:**
  `https://github.com/KevinOBytes/appleTV-remote/issues`

- **Marketing URL:**
  `https://github.com/KevinOBytes/appleTV-remote`

- **Privacy Policy URL:**
  `https://github.com/KevinOBytes/appleTV-remote/blob/main/docs/PRIVACY.md`

- **Description** (1,546 / 4,000 chars):

  ```text
  Control your Apple TV directly from your Mac with a native, Siri Remote–inspired interface built in SwiftUI and AppKit. No extra apps to install on tvOS, no accounts, and no cloud services—everything runs strictly over your local Wi-Fi network.

  Key Features
  • Automatic Discovery & Secure Pairing: Finds Apple TVs on your local network via Bonjour and pairs using the standard 4-digit PIN displayed on your TV. Encrypted pairing credentials are stored exclusively in your macOS Keychain.
  • Siri Remote Clickpad & Trackpad Gestures: Navigate smoothly with your MacBook trackpad, arrow keys, WASD, or mouse clicks, complete with Force Touch haptic feedback and subtle click audio.
  • Automatic Live TV Keyboard (RTI): Whenever a search or login field opens on your Apple TV, type straight from your Mac keyboard or paste cleanly from your clipboard.
  • Quick App Launcher & Favorites: Browse installed tvOS apps, filter instantly, and pin up to 6 favorites per Apple TV for one-click launching.
  • Now Playing Telemetry: See live title, subtitle, app, and playback progress alongside transport, mute, volume, and sleep timer controls.
  • Three Flexible Modes: Switch effortlessly between the Standard Remote (with optional Expanded Companion Deck), a floating always-on-top Picture-in-Picture Mini Remote, and a Menu Bar Extra.
  • Keyboard Shortcuts & Accessibility: Customizable global hotkey, full shortcut cheat sheet, Light and Dark modes, VoiceOver labels, and Reduce Motion / Reduce Transparency support.
  • Private by Design: 100% local LAN communication with zero analytics, zero tracking, and zero external data collection.
  ```

---

## App Privacy & Export Compliance

- **App Privacy Questionnaire:**
  `No, we do not collect data from this app`
- **Export Compliance (`ITSAppUsesNonExemptEncryption`):**
  `No` (`false` — uses only standard OS cryptography for local device pairing)

---

## App Review Information

- **Sign-In Required:** `No` (no user account or backend service)
- **Notes for App Review:**

  ```text
  TKO Remote for Apple TV controls a physical Apple TV on the same local Wi-Fi/LAN using Apple's local Bonjour services (_companion-link._tcp and _airplay._tcp).

  No user account, login, or cloud service is required. On first connection, the app pairs with a nearby Apple TV using the standard 4-digit PIN shown on the Apple TV screen, and stores the pairing credentials exclusively in the local macOS Keychain.

  All network communication stays strictly on the local network; there is no analytics, crash reporting, or external server traffic.

  Because live remote control requires an Apple TV on the same local network, we are attaching a short demo video demonstrating Bonjour discovery, 4-digit PIN pairing, clickpad navigation, and live keyboard input against a physical Apple TV.
  ```

---

## Screenshot Assets (`2560 × 1600`, opaque RGB PNG)

Generated into `dist/appstore-assets/screenshots/` via:

```bash
GENERATE_APPSTORE_SCREENSHOTS=1 swift test --filter AppStoreScreenshotGeneratorTests
```

1. `01-remote-and-deck.png` — Dark mode Standard Remote + Expanded Companion Deck (Now Playing & App Launcher)
2. `02-live-tv-keyboard.png` — Dark mode automatic Live TV Keyboard (RTI)
3. `03-mini-remote-and-menubar.png` — Dark mode Floating PiP Mini Remote & Menu Bar Extra
4. `04-light-mode-and-shortcuts.png` — Light mode Standard Remote & Keyboard Shortcuts Cheat Sheet
