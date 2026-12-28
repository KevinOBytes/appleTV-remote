# Design System & Interaction Guidelines (`appleTV-remote`)

**AppleTV Remote** draws direct inspiration from the **3rd-generation Apple Siri Remote** and the **iOS Control Center Apple TV Remote** — reimagined for the precision, trackpad, keyboard, and windowing environment of a MacBook.

---

## 1. Design Principles

1. **Tactile Precision:** Controls look and respond like machined aluminum and glass hardware — crisp circular clickpad, balanced spacing, and instantaneous spring depression.
2. **Trackpad-First Native:** The clickpad is a live gesture surface tuned for two-finger MacBook trackpad swipes, not just clickable arrow triangles.
3. **Calm Utility:** High contrast, restrained chrome, zero cluttered grids, and zero ads or telemetry banners.
4. **Always Reachable, Never In The Way:** Switch seamlessly between the full deck, a tiny floating PiP remote, and the Menu Bar Extra.

---

## 2. Window & Surface Modes

| Mode | Default Size | Window Type | Purpose |
| :--- | :---: | :--- | :--- |
| **Standard Remote** | `320 × 660 pt` | Standard resizable-height `WindowGroup` (min `300×600`) | Authentic single-column Siri Remote silhouette |
| **Expanded Command Deck** | `660 × 660 pt` | Same window with collapsible `340 pt` right Companion Drawer (`⌘⇧D`) | Adds Live TV Keyboard, Searchable App Launcher, Pinned Favorites, Extended Controls, & Now Playing |
| **Floating PiP Mini Remote** | `236 × 340 pt` | Borderless floating `NSPanel` (`floating` level, `canJoinAllSpaces`, `⌘⇧M`) | Ultra-compact clickpad + Back/Home/Play-Pause/Mute/Vol over fullscreen video |
| **Menu Bar Extra** | `288 × 380 pt` | `MenuBarExtra` `.window` style popover | One-click access from anywhere; works with "Hide Dock Icon" mode |

---

## 3. Standard Remote Anatomy (Top → Bottom)

1. **Top Status & Device Header (`48 pt` height):**
   - Left: Connection status dot + active device switcher pill (`Living Room 4K ▾`)
   - Right: Deck toggle button, Mini Mode button (`⌘⇧M`), Sleep Timer badge (visible only when active)
2. **Circular Touch Clickpad (`184 × 184 pt`):**
   - Outer brushed-ring bezel with subtle directional tick indicators (`▲`, `▼`, `◀`, `▶`)
   - Elevated matte center `Select` button well (`68 pt` diameter)
   - Soft inner specular highlight ring (`1 pt` stroke)
   - Live radial ripple / subtle directional glow on trackpad swipe or drag
3. **Primary 2×3 Button Cluster (`52 pt` circular buttons, `20 pt` gap):**
   - Row 1: `Back / Menu` (`chevron.left`) · `TV / Home` (`tv`)
   - Row 2: `Siri / Search` (`mic.fill`) · `Mute` (`speaker.slash.fill`)
   - Row 3: `Play / Pause` (`playpause.fill`) · Vertical `Volume + / −` capsule pill (`52 × 116 pt`)
4. **Bottom Utility Strip (`40 pt`):**
   - Left: Sleep / Wake power button (deliberate press/confirm)
   - Center: Live RTI Keyboard pill indicator (illuminates when TV focuses a text field)
   - Right: Keyboard shortcuts hint (`?`) & Settings gear (`⌘,`)

---

## 4. Materials & Depth

- **Background Material:** macOS native vibrancy (`.ultraThinMaterial` / `.hudWindow` on Mini Remote) with solid high-contrast fallback when `Reduce Transparency` is enabled.
- **Dark Mode (Default Aesthetic):** Space Black obsidian chassis (`#111318`) with elevated graphite buttons (`#1E222B`) and `1 pt` top-lit specular border (`rgba(255,255,255,0.09)`).
- **Light Mode:** Anodized silver aluminum chassis (`#F2F4F7`) with clean ceramic buttons (`#FFFFFF`), crisp slate glyphs (`#151921`), and soft ambient shadow (`y: 6, radius: 14, opacity: 0.08`).

---

## 5. Motion & Micro-Interactions

| Interaction | Curve / Timing | Reduced Motion Behavior |
| :--- | :--- | :--- |
| **Button Press / Release** | `.spring(response: 0.16, dampingFraction: 0.72)`, scale `0.95` | Opacity tint shift only (no scale bounce) |
| **Clickpad Touch Ripple** | Ease-out `220 ms` expand + fade | Subtle static border accent |
| **Companion Deck Expand (`⌘⇧D`)** | `.spring(response: 0.28, dampingFraction: 0.86)` | Instant layout swap / `100 ms` crossfade |
| **RTI Keyboard Auto-Reveal** | `.spring(response: 0.24, dampingFraction: 0.84)` slide-in | `100 ms` opacity fade |
| **Connection State Pulse** | Gentle `1.4 s` opacity pulse while connecting/pairing | Static amber/blue dot |
| **Hover Highlight** | `120 ms` ease-out surface lift | Instant background tint |

---

## 6. MacBook Trackpad Gestures & Keyboard Shortcuts

### Trackpad Gestures (over Clickpad & Volume Pill)
- **Two-finger swipe / scroll on Clickpad:** Navigates Up / Down / Left / Right (uses `NSEvent` scroll phase so momentum flings don't over-scroll).
- **Click-and-drag on Clickpad:** Streams smooth relative touch movement (`_hidT`) for timeline scrubbing.
- **Two-finger vertical scroll on Volume Pill (optional toggle):** Steps TV volume up/down with `~130 ms` throttle and subtle haptic tick.

### Physical Keyboard Shortcuts (Disabled When Text Field Focused)

| Shortcut | Action | Shortcut | Action |
| :--- | :--- | :--- | :--- |
| `↑` `↓` `←` `→` or `W` `A` `S` `D` | D-Pad Navigation | `J` / `L` or `[` / `]` | Skip Back / Forward (±10s) |
| `Return` / `Enter` | Select / OK | `C` | Toggle Captions |
| `Esc` / `Backspace` | Back / Menu | `⌘V` | Paste & Stream Clipboard to TV |
| `H` | TV / Home (hold: Control Center) | `⌘L` / `⌘F` | Focus App Launcher Search |
| `Space` / `K` | Play / Pause | `⌘R` | Rescan LAN Devices |
| `M` | Mute / Unmute | `⌘⇧D` | Toggle Companion Deck |
| `+` / `=` and `-` | Volume Up / Down | `⌘⇧M` | Toggle Floating Mini Remote |
| `⌘⇧T` (customizable) | Global Summon / Hide App | `?` / `⌘/` | Keyboard Shortcuts Cheat-Sheet |

---

## 7. Haptics, Audio & Accessibility

- **Haptics:** Uses `NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)` on discrete presses/ticks and `.levelChange` on volume steps and swipe thresholds.
- **Mechanical Click Sound (Optional, Off by Default):** Crisp, low-volume short click waveform generated locally (`AVAudioEngine` / bundled tiny `.caf`), toggleable in Settings and header.
- **VoiceOver:** Every control declares a clear `accessibilityLabel` (e.g., `"Navigate Up"`, `"TV and Home button"`, `"Volume Up"`), contextual `accessibilityHint` (e.g., `"Hold to open Control Center"`), and dynamic `accessibilityValue` (e.g., sleep timer countdown, connection state).
- **Contrast:** All foreground glyphs and text meet WCAG 2.1 AA (`≥ 4.5:1` for text, `≥ 3:1` for icons/control rings).
