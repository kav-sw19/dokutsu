# Contributing to Dōkutsu

Use macOS 14+ and a recent Xcode with Swift and the macOS SDK. The package declares Swift tools 5.9. The universal release was built with Xcode 26.5. No third-party Swift packages are required.

```bash
git clone https://github.com/kav-sw19/dokutsu.git
cd dokutsu
swift test
./scripts/build-app.sh
open build/Dokutsu.app
```

Run the bundle, not just the executable: Now Playing needs its packaged bridge. Quit any installed instance first. Development builds share preferences with the installed app. The local build is ad-hoc signed unless you already have the optional local signing identity. Inspect [the certificate script](../scripts/make-signing-cert.sh) before running it: it adds a self-signed identity to your login keychain to help preserve permissions across rebuilds. It is **not** required to install or build.

## Where to start

| Path | Responsibility |
| --- | --- |
| [Dokutsu](../Sources/Dokutsu) | SwiftUI views, AppKit panel, settings, system monitors |
| [NotchCore](../Sources/NotchCore) | Pure logic for parsing, gestures, timers and system events |
| [Tests](../Tests) | NotchCore logic, theme contrast, Settings search and pin behaviour |
| [NIMediaBridge](../Sources/NIMediaBridge) | Optional Now Playing integration with private macOS APIs |
| [notchctl](../Sources/notchctl) | Terminal commands and Claude Code hooks |

For a pull request, keep changes focused. Include a regression test for logic changes. For UI work, check light and dark themes, narrow layouts, long text and Reduced motion. Include screenshots with **sample data**, not your real clipboard, calendar or command history.

## Release signing

Releases are code-signed with the **Isola Local Signing** certificate, never ad hoc. macOS remembers each app's permissions (Accessibility, Calendar, Bluetooth, Camera, Automation) by its signing identity. An ad-hoc build is a different app to macOS every time, so every update would make people grant everything again. `scripts/release.sh` refuses to build without the certificate.

The certificate and the Sparkle update key live only in the maintainer's keychain, with an encrypted backup (`Isola signing keys backup.dmg`). Restore from that backup rather than making a new certificate: a new one makes every installed copy lose its permissions once, and a new Sparkle key means installed copies reject updates. The README inside the backup has the restore commands.

### Names kept from Isola

Dōkutsu was called Isola up to 0.8.0. The certificate name, the Sparkle key account (`isola`), the bundle identifier and preferences domain `com.kav.isola` keep the old name: changing them would cost installed copies their permissions, updates or settings. On launch, [Migration.swift](../Sources/Dokutsu/Migration.swift) renames an updated `Isola.app` (or `NotchIsland.app`) to `Dokutsu.app` and moves `~/Library/Application Support/Isola` to `Dokutsu`, leaving links at both old paths so existing hooks and scripts keep working. The bundle folder and the base `CFBundleDisplayName` are ASCII `Dokutsu`; Finder, Spotlight and Launchpad show "Dōkutsu" from `Resources/en.lproj/InfoPlist.strings` (with `LSHasLocalizedDisplayName`).

## Packaging

```bash
./scripts/package.sh
(cd build && shasum -a 256 -c Dokutsu.dmg.sha256)
```

Builds arm64 and x86_64 slices separately, verifies both architectures, signs with the local certificate when it is in the keychain (ad hoc otherwise), then creates and verifies a compressed disk image with an Applications link. The outputs are `build/Dokutsu.dmg` and its checksum. This does not notarise, install or upload anything.

<details>
<summary><b>Debug hooks</b></summary>

Run these from the repository root **before** launching your test build. Commands can modify real settings, notes and Shelf entries or answer an active approval. Use a separate test account with sample data, never a shared folder.

```bash
defaults write com.kav.isola debugHooks -bool true
defaults write com.kav.isola debugCommandFile "$PWD/build/debug-cmd"
open build/Dokutsu.app
# Once the island is running:
echo tab:timer > "$PWD/build/debug-cmd"
```

**Commands:**
- Island: `expand`, `collapse`, `tab:<name>`
- Look: `theme:<id>`, `preset:<name>`, `font:<name>`
- Settings window: `settings`, `settings:<pane>`, `settings-close`
- Timers: `timer:SECONDS`, `timer-cancel`, `pomodoro`, `pomodoro-skip`, `stopwatch`, `stopwatch-reset`
- Sample pop-ups: `airpods`, `focus`, `brightness`, `charger-in`, `charger-hold`, `charger-out`, `charger-full`, `color:#HEX`, `drive-hud`
- Network: `net-offline`, `net-online`, `net-vpn`, `net-state`
- Quick actions and approvals: `awake`, `awake-off`, `mic`, `approve`, `deny`
- Information: `outputs`, `drives`, `size`, `charger-state`
- Test data: `lyrics-long`, `shelf-add:<path>`, `shelf-clear`, `notes:<text>`, `notes-clear`, `style:<attached|floating>`, `look:<black|theme|accent>`

Quit the test app, then run `defaults delete com.kav.isola debugHooks` and `defaults delete com.kav.isola debugCommandFile` before launching again.

</details>
