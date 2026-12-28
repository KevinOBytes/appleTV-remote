---
name: verify-and-ship
description: End-to-end verification, XcodeGen sync, app packaging, and living-documentation update procedure for AppleTV Remote.
---

# Verify & Ship Skill (`appleTV-remote`)

Run this workflow before finishing any implementation task, PR, or release build.

## 1. Dual Manifest Sync Check

Whenever you add a Swift target, external SPM dependency, resource, entitlement, or `Info.plist` key:
- Update **`Package.swift`** AND **`project.yml`** together so SPM and Xcode stay in 1:1 parity.
- Keep `AppleTVRemote.xcodeproj/` generated (gitignored) — never hand-edit `.pbxproj`.

## 2. Mandatory Automated Gates

```bash
# Step A: Full repo, doc, SVG, module boundary, SPM build, swift test, and xcodegen gate
./scripts/verify.sh

# Step B: Verify full macOS .app bundle compiles cleanly via Xcode (required for UI/App/plist changes)
xcodebuild -project AppleTVRemote.xcodeproj -scheme AppleTVRemote -configuration Debug -derivedDataPath .build/xcode-derived CODE_SIGN_IDENTITY="-" build
```

Fix **all** errors and compiler warnings before proceeding.

## 3. Packaging a Release `.app` (Phase 9)

```bash
./scripts/build-app.sh Release
```

Output lands in `dist/AppleTVRemote.app` (gitignored). Never upload releases, trigger notarization, or push to git remotes unless the user explicitly asks.

## 4. Living Documentation Update

Before delivering your final response:
- **`TODO.md`** — Check off completed items (`[x]`) and capture newly discovered follow-ups.
- **`DIDTHIS.md`** — Append a dated entry summarizing changes and exact verification commands + pass/fail output.
- **`MEMORY.md`** — Record durable invariants, tvOS quirks, or Xcode/macOS gotchas discovered.
- **`docs/decisions/DECISIONS###.md`** — Add a sequential ADR if a major architectural, dependency, or security choice was made (and update `docs/decisions/README.md`).
- **`README.md` & `STACK.md`** — Update if features, commands, dependencies, or active cloud services changed.
