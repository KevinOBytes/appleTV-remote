# Distribution, Notarization & Mac App Store Guide

This guide covers signing and distributing **AppleTV Remote** using an active **Apple Developer Program** membership.

---

## Path A: Notarized GitHub DMG & Homebrew Cask (Recommended)

A notarized direct download avoids Gatekeeper warnings and lets you keep the app's full native capabilities (Carbon global hotkey, unsandboxed local network flexibility, direct GitHub updates).

### 1. Install Your Developer ID Certificate
1. Open **Xcode → Settings → Accounts**.
2. Sign in with your Apple Developer account.
3. Click **Manage Certificates… → `+` → Developer ID Application**.
4. Confirm in Terminal:
   ```bash
   security find-identity -v -p codesigning
   ```
   Copy the exact identity string, e.g. `"Developer ID Application: Your Name (TEAMID)"`.

### 2. Store Notarytool Credentials (One-Time)
```bash
xcrun notarytool store-credentials "appletv-remote-notary" \
  --apple-id "you@example.com" \
  --team-id "TEAMID" \
  --password "<app-specific-password>"
```

### 3. Build, Sign, Notarize & Staple the Universal DMG
```bash
DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAMID)" \
NOTARY_KEYCHAIN_PROFILE="appletv-remote-notary" \
./scripts/release-dmg.sh 1.0.1
```

### 4. Update Homebrew Cask & Publish GitHub Release
1. Copy the SHA-256 printed in `dist/AppleTVRemote-1.0.1-universal.dmg.sha256` into `Casks/appletv-remote.rb`.
2. Bump `version` in `Casks/appletv-remote.rb` and commit/push.
3. Upload to GitHub Releases:
   ```bash
   gh release create v1.0.1 \
     dist/AppleTVRemote-1.0.1-universal.dmg \
     dist/AppleTVRemote-1.0.1-universal.dmg.sha256 \
     --title "v1.0.1" --generate-notes
   ```

---

## Path B: Mac App Store Submission Checklist

You can also ship this app on the **Mac App Store** using your Apple Developer subscription. Note the following Apple review requirements before submitting:

1. **App Name & Trademarks (App Review Guideline 5.2.2):**
   - Apple generally rejects Mac App Store names beginning with `"AppleTV"` or `"Apple TV"`.
   - Use a descriptive, compliant display name such as **"Remote for Apple TV"** or **"TKO Remote for Apple TV"** in App Store Connect and `CFBundleDisplayName`.
2. **Mandatory App Sandbox (`AppleTVRemote.entitlements`):**
   - Set `com.apple.security.app-sandbox` to `true` and add:
     - `com.apple.security.network.client` = `true`
     - `com.apple.security.network.server` = `true` (if needed for AirPlay callbacks)
   - Re-test Bonjour discovery, Keychain, `NSPanel`, and `KeyboardShortcuts` inside the sandbox.
3. **Disable Self-Updater:**
   - Hide or disable the GitHub Releases `UpdateChecker` in Mac App Store builds (Guideline 2.5.2 — App Store handles updates).
4. **Encryption Export Compliance:**
   - Add `ITSAppUsesNonExemptEncryption = false` to `Info.plist` (standard OS-provided `CryptoKit` / local authentication).
5. **Protocol & Review Notes:**
   - In App Store Connect → **App Review Information**, include a short **demo video** showing auto-discovery, 4-digit PIN pairing, clickpad navigation, and live keyboard input against a real Apple TV (reviewers typically cannot test LAN pairing without seeing it work).
   - Provide your Privacy Policy URL: `https://github.com/KevinOBytes/appleTV-remote/blob/main/docs/PRIVACY.md` (or a page on `tkoresearch.com`).
6. **Archive & Upload:**
   - Run `./scripts/generate-xcodeproj.sh`, open `AppleTVRemote.xcodeproj` in Xcode, select **Automatically manage signing** with your Team, choose **Product → Archive**, and upload via **Organizer → Distribute App → App Store Connect**.
