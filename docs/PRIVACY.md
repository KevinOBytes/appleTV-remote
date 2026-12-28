# Privacy Policy — AppleTV Remote

**Effective Date:** December 28, 2026  
**Publisher:** TKO Research (`tkoresearch.com`)  
**Bundle Identifier:** `com.tkoresearch.appletv-remote`

## Summary

**AppleTV Remote collects no personal data, sends no analytics or telemetry, and communicates exclusively with Apple TV devices on your local network.**

## Data We Access (On-Device Only)

- **Local Network / Bonjour Discovery:** Used solely to discover and connect to Apple TV devices (`_companion-link._tcp`, `_airplay._tcp`) on your Wi-Fi or Ethernet network.
- **Pairing Credentials:** Cryptographic pairing identities created when you enter the 4-digit PIN on your Apple TV are stored exclusively in your **macOS Keychain** (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`). They never leave your Mac.
- **Preferences:** Device nicknames, pinned favorite apps, window positions, and input settings are stored locally in macOS `UserDefaults`.
- **Keyboard & Clipboard Input:** When you type or paste text into the TV Keyboard drawer, that text is transmitted directly over your encrypted local connection to your Apple TV and is never stored or logged. Password fields are masked and redacted.

## Data We Do Not Collect

- No accounts, sign-ins, emails, or identifiers.
- No analytics, crash reporting SDKs, tracking pixels, or advertising frameworks.
- No cloud servers or backend databases.
- No automatic external network requests (the optional GitHub Releases update checker runs only if you explicitly enable or click **Check for Updates** in Settings).

## Removing Your Data

To delete all stored credentials and preferences:
1. Click **Forget** next to any device in **Settings → Devices** (removes Keychain entry).
2. Or uninstall via Homebrew (`brew uninstall --zap appletv-remote`) or delete `AppleTVRemote.app` and remove entries under `com.tkoresearch.appletv-remote` in Keychain Access and `~/Library/Preferences/`.

## Contact

Questions regarding this privacy policy can be directed via GitHub Issues at <https://github.com/KevinOBytes/appleTV-remote/issues> or `tkoresearch.com`.
