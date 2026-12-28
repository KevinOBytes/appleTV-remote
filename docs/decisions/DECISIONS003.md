# DECISIONS003 — Cryptography (`CryptoKit` + SRP-6a N3072/SHA-512) & Keychain Storage

- **Status:** Accepted
- **Date:** 2026-12-27

## Context
Companion Link pairing uses HomeKit Accessory Protocol (HAP) mechanics: SRP-6a (`N3072`, `SHA-512`) during `Pair-Setup`, X25519 + Ed25519 signatures during `Pair-Verify`, HKDF-SHA512 key derivation, and ChaCha20-Poly1305 AEAD transport encryption. Implementing cryptographic primitives from scratch risks subtle timing, padding, endianness, and security bugs.

## Decision
1. Use **Apple `CryptoKit`** exclusively for Ed25519, X25519, ChaCha20-Poly1305 AEAD, HKDF-SHA512, and SHA-512.
2. Adopt vetted **`adam-fowler/swift-srp`** (configured with RFC 5054 `N3072` and `SHA-512`) in Phase 2 for HAP `Pair-Setup` SRP-6a — zero hand-rolled big-integer or modular exponentiation code.
3. Persist controller Ed25519 private keys and paired TV public keys exclusively in **macOS Keychain** using `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` under service `com.tkoresearch.appletv-remote`.
4. Enforce strict redaction of PINs, shared secrets, private keys, nonces, and secure RTI text from all logs and diagnostics.

## Consequences
- **Positive:** Hardware-accelerated FIPS-backed Apple primitives, minimal attack surface, strong compliance with org policy ("always use existing validated and popular libraries for cryptography").
- **Trade-off:** Adds one focused SPM dependency (`swift-srp`) in Phase 2; requires exact HAP test-vector verification for salt/padding/byte-order compatibility.
