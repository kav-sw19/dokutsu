# Contributing to NotchIsland

Use macOS 14+ and a recent Xcode with Swift and the macOS SDK. The package declares Swift tools 5.9. The universal release was built with Xcode 26.5. No third-party Swift packages are required.

```bash
git clone https://github.com/kav-sw19/notch-island.git
cd notch-island
swift test
./scripts/build-app.sh
open build/NotchIsland.app
```

Run the bundle, not just the executable: Now Playing needs its packaged bridge. Quit any installed instance first. Development builds share preferences with the installed app. The local build is ad-hoc signed unless you already have the optional local signing identity. Inspect [the certificate script](../scripts/make-signing-cert.sh) before running it: it adds a self-signed identity to your login keychain to help preserve permissions across rebuilds. It is **not** required to install or build.

## Where to start

| Path | Responsibility |
| --- | --- |
| [NotchIsland](../Sources/NotchIsland) | SwiftUI views, AppKit panel, settings, system monitors |
| [NotchCore](../Sources/NotchCore) | Pure logic for parsing, gestures, timers and system events |
| [Tests](../Tests/NotchCoreTests) | Unit tests for NotchCore |
| [NIMediaBridge](../Sources/NIMediaBridge) | Optional Now Playing integration with private macOS APIs |
| [notchctl](../Sources/notchctl) | Terminal commands and Claude Code hooks |

For a pull request, keep changes focused. Include a regression test for logic changes. For UI work, check light and dark themes, narrow layouts, long text and Reduced motion. Include screenshots with **sample data**, not your real clipboard, calendar or command history.

## Packaging

```bash
./scripts/package.sh
(cd build && shasum -a 256 -c NotchIsland.dmg.sha256)
```

Builds arm64 and x86_64 slices separately, verifies both architectures, signs ad hoc, then creates and verifies a compressed disk image with an Applications link. The outputs are `build/NotchIsland.dmg` and its checksum. This does not notarise, install or upload anything.

<details>
<summary><b>Debug hooks</b></summary>

Run these from the repository root **before** launching your test build. Commands can modify real settings, notes and Shelf entries or answer an active approval. Use a separate test account with sample data, never a shared folder.

```bash
defaults write com.kav.notchisland debugHooks -bool true
defaults write com.kav.notchisland debugCommandFile "$PWD/build/debug-cmd"
open build/NotchIsland.app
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

Quit the test app, then run `defaults delete com.kav.notchisland debugHooks` and `defaults delete com.kav.notchisland debugCommandFile` before launching again.

</details>
