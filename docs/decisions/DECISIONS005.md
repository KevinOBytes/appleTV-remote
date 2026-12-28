# DECISIONS005 — Local-First Privacy & Optional `tkoresearch.com` Distribution Infrastructure

- **Status:** Accepted
- **Date:** 2026-12-27

## Context
The organization maintains Vercel, `tkoresearch.com` (Cloudflare DNS), shared Neon Postgres, Upstash Redis, and two \$5 Cloudflare subscriptions (Workers, R2, Images). At the same time, a LAN TV remote should never depend on the cloud to pause a movie or leak viewing habits.

## Decision
1. The **AppleTV Remote** macOS desktop app is **strictly 100% LAN-local** with zero telemetry, zero required accounts, and zero cloud runtime dependencies.
2. Any future companion marketing/download site (`appletv-remote.tkoresearch.com`), signed DMG/appcast CDN (Cloudflare R2), screenshot resizing (Cloudflare Images), or web API (Vercel + shared Neon Postgres with dedicated `appletv_remote` schema + Upstash Redis) must live **decoupled** from the desktop app target and be explicitly recorded in `README.md`.

## Consequences
- **Positive:** Complete user privacy, offline LAN resilience, zero operational cloud cost for v1.0, and clean alignment with organization infrastructure rules if a web portal is launched later.
- **Trade-off:** No cloud sync of nicknames/favorites across multiple Macs (can be re-evaluated later via optional iCloud/CloudKit if requested).
