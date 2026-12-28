# Architecture Decision Records (`docs/decisions/`)

Major architectural, protocol, cryptographic, UX, and operational decisions for **AppleTV Remote** are recorded as sequentially numbered `DECISIONS###.md` files.

## Index

| ADR | Title | Status | Date |
| :--- | :--- | :---: | :---: |
| [DECISIONS001](DECISIONS001.md) | Native macOS Swift 6 + SwiftUI + AppKit Hybrid | Accepted | 2026-12-27 |
| [DECISIONS002](DECISIONS002.md) | Companion Link Primary + AirPlay 2/MRP Secondary Protocol Stack | Accepted | 2026-12-27 |
| [DECISIONS003](DECISIONS003.md) | Cryptography (`CryptoKit` + SRP-6a N3072/SHA-512) & Keychain Storage | Accepted | 2026-12-27 |
| [DECISIONS004](DECISIONS004.md) | Multi-Mode macOS UX & MacBook Trackpad Input Architecture | Accepted | 2026-12-27 |
| [DECISIONS005](DECISIONS005.md) | Local-First Privacy & Optional `tkoresearch.com` Distribution Infrastructure | Accepted | 2026-12-27 |
| [DECISIONS006](DECISIONS006.md) | Dual SPM + XcodeGen Layout & Agentic Verification Gates | Accepted | 2026-12-27 |
| [DECISIONS007](DECISIONS007.md) | Programmatic `SwiftProtobuf` Messages & Synthesized Click Audio | Accepted | 2026-12-27 |

## ADR Template

```markdown
# DECISIONS### — <Short Decision Title>

- **Status:** Proposed | Accepted | Superseded by DECISIONS###
- **Date:** YYYY-MM-DD

## Context
What problem, constraint, or trade-off prompted this decision?

## Decision
What exact approach are we adopting?

## Consequences
- Positive outcomes
- Trade-offs and follow-up obligations
```
