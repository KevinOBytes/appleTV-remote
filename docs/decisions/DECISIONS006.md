# DECISIONS006 — Dual SPM + XcodeGen Layout & Agentic Verification Gates

- **Status:** Accepted
- **Date:** 2026-12-27

## Context
Autonomous coding agents work fastest and most reliably when core logic builds and tests headlessly via `swift build` / `swift test`, while shipping a real macOS `.app` bundle (with `Info.plist`, Bonjour keys, entitlements, icons, signing, and DMG packaging) requires Xcode. Committing binary `.xcodeproj` XML causes frequent merge conflicts.

## Decision
1. Maintain **`Package.swift`** for fast CLI/CI builds and unit tests (`AppleTVCore`, `AppleTVRemoteUI`, `AppleTVRemoteApp`, `AppleTVCoreTests`).
2. Maintain **`project.yml`** (generated via **XcodeGen** into gitignored `AppleTVRemote.xcodeproj/`) as the single source of truth for the macOS `.app` bundle, entitlements, `Info.plist`, and signing settings.
3. Enforce a single command — **`./scripts/verify.sh`** — as the mandatory completion gate validating required documentation, SVG XML validity, `AppleTVCore` zero-UI-import isolation, `swift build`, `swift test`, `xcodegen generate`, and optional `swiftlint`.

## Consequences
- **Positive:** Clean git diffs, zero `.pbxproj` merge conflicts, fast agent feedback loop, guaranteed parity between SPM and Xcode targets.
- **Trade-off:** Adding new SPM dependencies requires updating both `Package.swift` and `project.yml` (documented in `.agents/skills/verify-and-ship/SKILL.md`).
