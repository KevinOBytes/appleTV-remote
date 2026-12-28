# DECISIONS004 — Multi-Mode macOS UX & MacBook Trackpad Input Architecture

- **Status:** Accepted
- **Date:** 2026-12-27

## Context
A desktop remote has different ergonomics depending on context: sometimes the user wants a full Command Deck (keyboard, apps, Now Playing), sometimes a tiny floating remote while watching video in fullscreen, and sometimes a single click from the Menu Bar.

## Decision
Drive **three synchronized macOS surfaces** from one `@MainActor @Observable RemoteSessionStore`:
1. **Standard Remote (`320×660 pt`) / Expanded Deck (`660×660 pt`, `⌘⇧D`)** — authentic Siri Remote chassis with collapsible Companion Drawer.
2. **Floating PiP Mini Remote (`236×340 pt`, `⌘⇧M`)** — borderless AppKit `NSPanel` with `canJoinAllSpaces` and floating window level.
3. **Menu Bar Extra (`288×380 pt`)** — `MenuBarExtra` popover keeping controls resident when the window is closed, plus optional "Hide Dock Icon" mode.

Route MacBook two-finger trackpad scroll/swipe directly through `NSEvent` phase handling on the clickpad (preventing momentum overshoot) and register a user-customizable global summon hotkey (`⌘⇧T`) via `sindresorhus/KeyboardShortcuts` (Carbon hotkey API, avoiding Accessibility/Input Monitoring permissions).

## Consequences
- **Positive:** Effortless everyday utility on a MacBook; zero state drift across window modes; respects macOS privacy boundaries by avoiding broad Input Monitoring prompts.
- **Trade-off:** Requires careful window-bounds restoration across multi-display changes and strict press/release cancellation when a window loses focus mid-hold.
