# DECISIONS002 — Companion Link Primary + AirPlay 2/MRP Secondary Protocol Stack

- **Status:** Accepted
- **Date:** 2026-12-27

## Context
Since **tvOS 15**, Apple closed standalone Media Remote Protocol (MRP) sockets (`_mediaremotetv._tcp`) and tunneled MRP over AirPlay 2. Meanwhile, Apple's **Companion Link** protocol (`_companion-link._tcp`, serviced by `rapportd`) remains the primary control channel used by iOS Control Center, providing discrete HID buttons (`_hidC`), continuous touch clickpad (`_hidT`), Remote Text Input (`_tiStart`/`_tiC`), installed app listing & launching (`_fetchApps`/`_launchApp`), media commands (`_mcc`), and system info (`_systemInfo`).

## Decision
Adopt a **two-tier protocol strategy**:
1. **Primary (MVP Phases 1–5):** Pure-Swift **Companion Link** (`OPACK` binary codec + `TLV8` + HAP pairing + `E_OPACK` encrypted framing) for all remote controls, touch gestures, live keyboard input, app launching, media transport, and power control.
2. **Secondary (Phase 8):** Optional **AirPlay 2 / Tunneled MRP** (`apple/swift-protobuf`) running as a separate `actor AirPlayMRPSession` solely to enrich Now Playing metadata, progress scrubber, and cover artwork.

## Consequences
- **Positive:** Core remote control ships faster with lower protocol complexity, works reliably across tvOS 15–27, and degrades gracefully if AirPlay metadata tunneling is unavailable.
- **Trade-off:** Full rich Now Playing artwork arrives in Phase 8 rather than Phase 4.
