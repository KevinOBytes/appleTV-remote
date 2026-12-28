---
name: macos-remote-ui
description: Design and implementation standards for AppleTV Remote SwiftUI/AppKit views, Siri Remote chassis, clickpad trackpad gestures, floating NSPanel Mini Remote, MenuBarExtra, haptics, and VoiceOver accessibility.
---

# macOS Remote UI Skill (`AppleTVRemoteUI` & `AppleTVRemoteApp`)

Use this skill whenever creating or modifying views, window controllers, input routers, themes, or animations. Read [`docs/DESIGN.md`](../../../docs/DESIGN.md) and [`docs/BRAND.md`](../../../docs/BRAND.md) first.

## Architectural Rules

1. **Single source of truth:** Bind all 3 surfaces (Standard Remote / Deck, Floating PiP Mini Remote, Menu Bar Extra) to one `@MainActor @Observable RemoteSessionStore`.
2. **No sockets or crypto in UI:** Dispatch intents through `RemoteSessionStore` to `AppleTVCore` actors. Never call `Network.framework` or `Security.framework` directly from views.
3. **Press/release symmetry:** Any press-and-hold control (`Up/Down/Left/Right`, `Volume +/-`, `Select`, `Home`, `Siri`) MUST cancel its repeat timer and send `.release` on `onDisappear`, window deactivation, or gesture cancel.

## Ergonomics & Polish Checklist

- **Surface Dimensions:**
  - Standard Remote: `320 × 660 pt`
  - Expanded Deck (`⌘⇧D`): `660 × 660 pt` (adds `340 pt` right Companion Drawer)
  - Floating PiP Mini Remote (`⌘⇧M`): `236 × 340 pt` borderless `NSPanel` (`floating` level, `canJoinAllSpaces`)
  - Menu Bar Extra: `288 × 380 pt` popover
- **Trackpad Clickpad:** Handle `NSEvent` scroll `phase` / `momentumPhase` cleanly so a quick two-finger flick produces crisp discrete navigation rather than runaway momentum scrolling.
- **Keyboard Suppression:** Disable global single-key shortcuts (`WASD`, `Space`, `H`, `M`, `J`, `L`, `?`) whenever a `TextField` / `SecureField` (RTI Live Keyboard or App Search) holds focus.
- **Materials & Themes:** Use `RemoteTheme` semantic tokens; provide solid opaque fallbacks for `accessibilityReduceTransparency`; replace bounce/scale springs with subtle fades when `accessibilityReduceMotion` is enabled.
- **Haptics & Sound:** Trigger `NSHapticFeedbackManager.defaultPerformer.perform(.alignment, ...)` / `.levelChange` on taps and volume steps. Keep mechanical click sound optional and off by default.
- **VoiceOver & Contrast:** Every button requires `accessibilityLabel`, helpful `accessibilityHint`, and `≥ 4.5:1` text contrast (`≥ 3:1` for UI controls) in Light and Dark modes.
- **Microcopy:** Keep copy calm and jargon-free (follow the table in `docs/BRAND.md`).

## Verification

Run both `./scripts/verify.sh` and:
```bash
xcodebuild -project AppleTVRemote.xcodeproj -scheme AppleTVRemote -configuration Debug -derivedDataPath .build/xcode-derived CODE_SIGN_IDENTITY="-" build
```
