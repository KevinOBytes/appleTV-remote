# Distribution, Notarization & Mac App Store Guide

This guide covers signing and distributing **AppleTV Remote** (direct DMG) and **TKO Remote for Apple TV** (Mac App Store) using your **TKOResearch LLC** Apple Developer Team (`499U9GZ6B4`).

---

## Path A: Notarized GitHub DMG & Homebrew Cask (Recommended)

A notarized direct download removes the macOS Gatekeeper warning and keeps full native capabilities.

### 1. Create Your `Developer ID Application` Certificate (One-Time)
1. Open **Xcode → Settings → Accounts → `TKOResearch LLC` (`499U9GZ6B4`)**.
2. Click **Manage Certificates… → `+` → Developer ID Application**.
3. Verify in Terminal:
   ```bash
   security find-identity -v -p codesigning
   ```
   *(Should list `"Developer ID Application: TKOResearch LLC (499U9GZ6B4)"`.)*

### 2. Store Notarytool Credentials (One-Time)
Create an app-specific password at [appleid.apple.com](https://appleid.apple.com) (Sign-In and Security → App-Specific Passwords), then run:
```bash
xcrun notarytool store-credentials "appletv-remote-notary" \
  --apple-id "<your-apple-id-email>" \
  --team-id "499U9GZ6B4" \
  --password "<app-specific-password>"
```

### 3. Build, Sign, Notarize & Staple the Universal DMG
`scripts/release-dmg.sh` automatically detects your `Developer ID Application` certificate and `appletv-remote-notary` profile:
```bash
./scripts/release-dmg.sh 1.0.1
```

### 4. Update Homebrew Cask & Publish GitHub Release
1. Copy the SHA-256 from `dist/AppleTVRemote-1.0.1-universal.dmg.sha256` into `Casks/appletv-remote.rb` and bump `version`.
2. Commit and push to `main`.
3. Upload to GitHub Releases:
   ```bash
   gh release create v1.0.1 \
     dist/AppleTVRemote-1.0.1-universal.dmg \
     dist/AppleTVRemote-1.0.1-universal.dmg.sha256 \
     --title "AppleTV Remote v1.0.1" --generate-notes
   ```

---

## Path B: Mac App Store Submission (`AppleTVRemoteAppStore` Target)

All Mac App Store compliance requirements are already wired into the dedicated **`AppleTVRemoteAppStore`** target in [`project.yml`](../project.yml):

- **Compliant Name (Guideline 5.2.2):** `CFBundleDisplayName = "TKO Remote for Apple TV"` (`TKORemoteForAppleTV.app`).
- **App Sandbox (`AppleTVRemote-AppStore.entitlements`):** `com.apple.security.app-sandbox = true`, `com.apple.security.network.client = true`, `com.apple.security.network.server = true`.
- **Self-Updater Disabled (Guideline 2.5.2):** Compiled with `-DMAC_APP_STORE`, hiding the update UI and suppressing `UpdateChecker`.
- **Export Compliance:** `ITSAppUsesNonExemptEncryption = false` set in both `Info.plist` and `Info-AppStore.plist`.
- **Privacy Policy URL:** `https://github.com/KevinOBytes/appleTV-remote/blob/main/docs/PRIVACY.md`.

### Archive & Upload to App Store Connect
1. In **Xcode → Settings → Accounts → `TKOResearch LLC` (`499U9GZ6B4`) → Manage Certificates… → `+`**, create an **Apple Distribution** certificate.
2. In [App Store Connect](https://appstoreconnect.apple.com), create a macOS app record for bundle ID `com.tkoresearch.appletv-remote` named **TKO Remote for Apple TV**.
3. Run:
   ```bash
   ./scripts/archive-appstore.sh
   open dist/TKORemoteForAppleTV.xcarchive
   ```
4. In Xcode Organizer, click **Distribute App → App Store Connect → Upload**.
5. In App Store Connect → **App Review Information**, attach a short **demo video** showing Bonjour auto-discovery, 4-digit PIN pairing, clickpad navigation, and live keyboard input against a real Apple TV.
