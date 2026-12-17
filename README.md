<div align="center">

<a href="https://github.com/kav-sw19/dokutsu/releases/latest/download/Dokutsu.mp4"><img src="docs/images/dokutsu.webp" width="100%" alt="Dōkutsu’s music player cycling through picture themes. Watch the 60-second Mac demo."></a>

# Dōkutsu

### A little cave at the top of your Mac.

<sub>Dōkutsu (洞窟) is Japanese for cave, said doh-koo-tsoo. Formerly Isola.</sub>

The free, open-source notch app for Mac. **The tools you’d pay for in a notch app, plus a few you won’t find elsewhere, free.** Music, meetings, files, clipboard, timers, notes and system pop-ups, right where you’re already looking.

[**Download for Mac ↓**](https://github.com/kav-sw19/dokutsu/releases/latest/download/Dokutsu.dmg)　 · 　[**▶ Watch the 60s demo**](https://github.com/kav-sw19/dokutsu/releases/latest/download/Dokutsu.mp4)　 · 　[**User guide**](docs/Guide.md)　 · 　[**Website**](https://kav-sw19.github.io/dokutsu/)

macOS 14+　 · 　Apple silicon & Intel　 · 　[MIT licence](LICENSE)　 · 　No account or subscription

</div>

## Why Dōkutsu?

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
- **[26 built-in looks](docs/images/themes.webp).** Choose from 12 illustrated scenes and 14 colour and glass themes, or make your own.
- **One-click mic mute for every app.** It mutes your Mac’s microphone, not one meeting app.
- **Quiet by default.** Full-screen apps and films aren’t interrupted, and the volume, brightness and keyboard backlight pop-ups only show for changes you make, not ones macOS makes in the background.

## Install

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

## Will it work on my Mac?

| Your setup | What to expect |
| :--- | :--- |
| **MacBook with a notch** | The island wraps around the camera housing on the built-in display. |
| **Mac without a notch** | A virtual island sits at the top of the screen. Works with desktop Macs and external displays too. |
| **Multiple displays** | One island, not one per monitor. A notched screen takes priority; otherwise the app uses the main screen. |
| **Apple silicon or Intel** | Both are in the same download. Tested on Apple silicon; Intel builds are included but not hardware-tested. |
| **Managed Mac** | Your organisation may block non-notarised apps or restrict permissions. Check with your administrator. |
| **macOS 13 or earlier, iPhone, iPad, Windows or Linux** | Not supported. Requires macOS Sonoma 14 or newer. |

## What you can do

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

**Keep only what you use.** Press **⌃⌥N** to open the island from anywhere. Click the **pin** beside the cog to keep it open while you work or switch tabs. In Settings you can preview themes, reorder Home, choose an attached or floating island and adjust size, font, hover delay and motion. [Explore all controls →](docs/Guide.md#make-it-yours)

## Permissions & privacy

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

## Open source

Use it at home or work, modify it and redistribute it under the [MIT licence](LICENSE). Keep the licence and copyright notice with copies. There’s no separate Pro edition.

**Contributions are welcome.** Bug fixes, features, docs and testing on Intel Macs all help. Small changes don’t need permission first; for bigger ones, open an issue to agree the approach. See [CONTRIBUTING.md](CONTRIBUTING.md).

[Contribute](CONTRIBUTING.md) · [Build from source](docs/Development.md) · [Troubleshoot](docs/Guide.md#troubleshooting) · [Report a bug](https://github.com/kav-sw19/dokutsu/issues/new) · [All releases](https://github.com/kav-sw19/dokutsu/releases)
