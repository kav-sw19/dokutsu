<p align="center">
  <a href="https://kav-sw19.github.io/dokutsu/"><img src="docs/images/banner.webp" width="100%" alt="Dōkutsu (洞窟, Japanese for cave): a little cave at the top of your Mac. The notch panel shows a music player over a koi pond picture."></a>
</p>

<p align="center">
  <a href="https://github.com/kav-sw19/dokutsu/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/kav-sw19/dokutsu?style=flat-square&label=release&labelColor=0D1F36&color=D8462E"></a>
  <a href="https://github.com/kav-sw19/dokutsu/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/kav-sw19/dokutsu/total?style=flat-square&label=downloads&labelColor=0D1F36&color=2F6F73"></a>
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-F3EDE2?style=flat-square&labelColor=0D1F36&logo=apple&logoColor=F3EDE2">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-native-F3EDE2?style=flat-square&labelColor=0D1F36&logo=swift&logoColor=F3EDE2">
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-F3EDE2?style=flat-square&labelColor=0D1F36"></a>
  <a href="https://ko-fi.com/kav19"><img alt="Support on Ko-fi" src="https://img.shields.io/badge/Ko--fi-support-F3EDE2?style=flat-square&labelColor=0D1F36&logo=kofi&logoColor=F3EDE2"></a>
</p>

<p align="center">
  <a href="https://github.com/kav-sw19/dokutsu/releases/latest/download/Dokutsu.dmg"><b>Download for Mac</b></a>　·　<a href="https://github.com/kav-sw19/dokutsu/releases/latest/download/Dokutsu.mp4"><b>Watch the 60s demo</b></a>　·　<a href="docs/Guide.md"><b>User guide</b></a>　·　<a href="https://kav-sw19.github.io/dokutsu/"><b>Website</b></a>
</p>

<p align="center"><sub><b>Dōkutsu</b> (洞窟) is Japanese for <i>cave</i>, said doh-koo-tsoo. Formerly Isola.</sub></p>

The free, open-source notch app for Mac. Your MacBook’s notch becomes a quiet little cave for music, files, your clipboard, timers, notes and system pop-ups, right where you’re already looking. No account, no trial, no Pro tier.

## A short tour <sub>案内</sub>

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/images/tour/home.webp" alt="Home: the music player with album art, progress, playback controls and quick actions"><br><b>Now Playing.</b> Scrub, skip and read synced lyrics without leaving your window.</td>
    <td width="50%" valign="top"><img src="docs/images/tour/shelf.webp" alt="Shelf: a dropped file with AirDrop, Reveal and Clear buttons"><br><b>Shelf.</b> Drop a file on the notch, switch apps, drag it back out.</td>
  </tr>
  <tr>
    <td valign="top"><img src="docs/images/tour/clips.webp" alt="Clipboard: a pinned hex colour, an email address and a title"><br><b>Clipboard.</b> Your last 20 copies. Pin the ones you reuse.</td>
    <td valign="top"><img src="docs/images/tour/pomodoro.webp" alt="Focus: a 24:59 Pomodoro countdown with pause, skip and stop"><br><b>Focus.</b> Timer, Pomodoro or stopwatch, visible even when closed.</td>
  </tr>
  <tr>
    <td valign="top"><img src="docs/images/tour/notes.webp" alt="Notes: a one-line scratchpad"><br><b>Notes.</b> One scratchpad, saved as you type.</td>
    <td valign="top"><img src="docs/images/tour/approval.webp" alt="A Claude Code request to run the tests, with Terminal, Deny and Allow"><br><b>Claude Code and <code>notchctl</code>.</b> Answer an agent or follow a build from the notch.</td>
  </tr>
</table>

<p align="center">
  <a href="https://github.com/kav-sw19/dokutsu/releases/latest/download/Dokutsu.mp4"><img src="docs/images/dokutsu.webp" width="100%" alt="The music player cycling through picture themes. Watch the 60-second Mac demo."></a>
</p>

## Why Dōkutsu? <sub>なぜ</sub>

Notch apps such as NotchNook, Alcove, DynamicLake and Canopy are good, but they cost around $10–20 a licence, cap how many Macs you can use, and give you a 2–3 day trial to decide. Dōkutsu is free, for good.

| | **Dōkutsu** | Typical paid notch app |
| :--- | :---: | :---: |
| Price | **Free, forever** | About $10–20 one-time, or a monthly plan |
| Macs per licence | **Unlimited** | 2–3 |
| Trial | **None needed** | 48–72 hours |
| Source code | **Open (MIT)**: read it, change it, build it yourself | Closed |
| Account or analytics | **None** | Varies |
| Intel Macs and macOS 14 | **Yes** | Often Apple silicon or a newer macOS only |
| Pro tier or locked features | **None**: every feature is in the one download | Some |

<sub>Competitor prices and terms are taken from their own sites and published comparisons in December 2026, and change often. Check each developer’s site for current details.</sub>

**What makes it different:**
- **Claude Code in your notch.** Approve or deny an agent’s request from the island, then jump straight to its terminal tab in Terminal, iTerm2, Ghostty or tmux.
- **`notchctl` for your scripts.** Show a running build or task, and a message when it’s done, from any shell script.
- **[30 built-in looks](docs/images/themes.webp).** 14 illustrated scenes, including Torii at Dusk and Snow Lantern, and 16 colour and glass themes such as Sumi and Washi. Or make your own.
- **One-click mic mute for every app.** It mutes your Mac’s microphone, not one meeting app.
- **Quiet by default.** Full-screen apps and films aren’t interrupted, and the volume, brightness and keyboard backlight pop-ups only show for changes you make, not ones macOS makes in the background.

## Install <sub>導入</sub>

1. [Download **Dokutsu.dmg**](https://github.com/kav-sw19/dokutsu/releases/latest/download/Dokutsu.dmg), open it and drag **Dōkutsu** to **Applications**. Eject the disk image.
2. Open **Dōkutsu** from Applications. There’s no Dock icon. The first time, Settings opens on **Start** with a short welcome, and the island stays open above it so you see every change as you make it. Later, **hover over the top centre of your screen** or click there to open the island, and click the **cog on the right** for Settings.
3. Pick **Minimal** for music and a few indicators, **Everyday** for everyday tools, or **Everything** for Notes, screenshots and Claude Code. Turn on **Launch at login** if you want it there after a restart.

> [!IMPORTANT]
> Dōkutsu is signed with its own certificate but **not notarised by Apple**, because notarisation needs a paid Apple developer account. If macOS can’t verify the developer, check the [release and checksum](https://github.com/kav-sw19/dokutsu/releases/latest) first. If you trust the app, use **System Settings → Privacy & Security → Open Anyway** after the first launch attempt. Don’t disable Gatekeeper. You can also [build from source](docs/Development.md).

**Prefer Homebrew?**

```bash
brew tap kav-sw19/tap
brew trust --cask kav-sw19/tap/dokutsu   # Homebrew 7 asks before loading casks from other taps
brew install --cask dokutsu
```

**Updates:** Dōkutsu checks for new versions once a day and offers to install them. Turn this off, or check now, in **Settings → Advanced → Updates**. No Terminal, Xcode or paid developer account is needed.

**Upgrading from Isola?** The first time the new version opens, it renames itself to Dokutsu.app and leaves a link at the old Isola.app and support-folder paths, so existing Claude Code hooks and notchctl links keep working. Settings, notes, pins and the Shelf carry over. [More in the guide](docs/Guide.md#upgrading-from-isola).

## Will it work on my Mac? <sub>対応</sub>

| Your setup | What to expect |
| :--- | :--- |
| **MacBook with a notch** | The island wraps around the camera housing on the built-in display. |
| **Mac without a notch** | A virtual island sits at the top of the screen. Works with desktop Macs and external displays too. |
| **Multiple displays** | One island, not one per monitor. A notched screen takes priority; otherwise the app uses the main screen. |
| **Apple silicon or Intel** | Both are in the same download. Tested on Apple silicon; Intel builds are included but not hardware-tested. |
| **Managed Mac** | Your organisation may block non-notarised apps or restrict permissions. Check with your administrator. |
| **macOS 13 or earlier, iPhone, iPad, Windows or Linux** | Not supported. Requires macOS Sonoma 14 or newer. |

## What you can do <sub>機能</sub>

| Tool | What it does |
| :--- | :--- |
| **Now Playing** | Read synced lyrics, scrub through a song, jump 10 seconds, shuffle or repeat. Swipe to skip or scroll to change volume. When playback stops, the clock takes over. |
| **Your day** | See the next meeting and join Teams, Zoom or Google Meet from Home. Add today’s agenda, the weather, a to-do list and clocks for other cities. Check your camera in Mirror before a call. |
| **Focus** | Start a countdown, work in Pomodoro rounds or run a stopwatch. The timer stays visible when the island closes. |
| **Shelf** | Drop files on the notch, switch apps and drag them back out. Send via AirDrop, grab a screenshot or find your last three downloads. |
| **Clipboard, Notes & To-do** | Reuse recent copies, pin text and links, preview colours, jot down an idea in an autosaved scratchpad, or tick things off a to-do list. |
| **Quick actions** | Mute the mic, keep your Mac awake, switch audio output or pick a colour. Add lock, capture, display sleep and Dark Mode. |
| **System status** | See volume, brightness, keyboard backlight, AirPods, charging, drives, network, VPN and Focus changes. Add battery, CPU and memory to Home. Quiet mode cuts interruptions in full screen. |
| **Developer tools** | Follow builds with [notchctl](docs/Guide.md#notchctl) and review [Claude Code requests](docs/Guide.md#claude-code). One click jumps to the exact terminal tab, in Terminal, iTerm2, Ghostty or tmux, and Stop interrupts the agent. |

### Make it yours <sub>好み</sub>

<p align="center"><a href="docs/images/themes.webp"><img src="docs/images/themes.webp" width="80%" alt="The theme gallery: 16 colour and glass themes, including Sumi and Washi, and 14 illustrated scenes, including Torii at Dusk and Snow Lantern"></a></p>

**Keep only what you use.** Press **⌃⌥N** to open the island from anywhere. Click the **pin** beside the cog to keep it open while you work or switch tabs. In Settings you can preview themes, reorder Home, choose an attached or floating island and adjust size, font, hover delay and motion. [Explore all controls →](docs/Guide.md#make-it-yours)

## Permissions & privacy <sub>許可</sub>

The default **Everyday** preset enables clipboard history and synced lyrics. Some permission prompts can appear at first launch. You can decline them and still use the other tools.

- **Clipboard:** the last 20 unpinned copies stay in memory. Known sensitive pasteboard markers are skipped, but unmarked secrets can still appear. Turn off **Settings → Tabs → Clipboard history** if you don’t want this. Notes, pins and Shelf paths are saved locally.
- **Lyrics:** song and artist names, plus album and duration when available, are sent to [LRCLIB](https://lrclib.net/) for matching. Turn off **Settings → Home → Synced lyrics** to stop lookups. Now Playing uses private macOS APIs and may break after an OS update.

<details>
<summary><strong>Which permissions do I actually need?</strong></summary>

| Permission | Only needed for |
| :--- | :--- |
| Accessibility | Replacing the system volume and brightness indicators and handling Caps Lock. Without it, Apple’s indicators may also appear. |
| Calendar | Meeting countdowns, Join and agenda. |
| Bluetooth | Supported headphone connections and battery information. |
| Downloads / screenshot folder | Recent downloads and new screenshot detection, respectively. |
| Automation | The optional Dark Mode action (System Events), and switching to an agent's terminal (Terminal, iTerm2 or Ghostty). |
| Camera | The optional Mirror tab, only while it's open. |
| Full Disk Access | Optional Focus status detection on restricted systems. Leave this broad permission off unless you specifically want that feature. |

Screen-sharing tools can still capture the island. Hide sensitive content before presenting.

</details>

## Open source <sub>公開</sub>

Use it at home or work, modify it and redistribute it under the [MIT licence](LICENSE). Keep the licence and copyright notice with copies. There’s no separate Pro edition.

**Like it?** Dōkutsu is free and always will be. If it saves you time, you can [buy me a coffee on Ko-fi](https://ko-fi.com/kav19) ☕. A star on GitHub helps other people find it too.

**Contributions are welcome.** Bug fixes, features, docs and testing on Intel Macs all help. Small changes don’t need permission first; for bigger ones, open an issue to agree the approach. See [CONTRIBUTING.md](CONTRIBUTING.md).

[Contribute](CONTRIBUTING.md) · [Build from source](docs/Development.md) · [Troubleshoot](docs/Guide.md#troubleshooting) · [Report a bug](https://github.com/kav-sw19/dokutsu/issues/new) · [All releases](https://github.com/kav-sw19/dokutsu/releases)

<p align="center"><br><img src="docs/images/seal.png" width="40" alt=""><br><sub>洞窟 · made with Swift on a Mac</sub></p>
