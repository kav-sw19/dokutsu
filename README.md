<div align="center">

<a href="https://github.com/kav-sw19/isola/releases/download/v0.7.1/Isola.mp4"><img src="docs/images/isola.webp" width="100%" alt="Isola’s music player cycling through picture themes. Watch the 60-second Mac demo."></a>

# Isola

**A free, open-source alternative to paid Mac notch apps.**

Control music, join your next call and move files between apps without leaving the window you’re working in.

[**Download for Mac ↓**](https://github.com/kav-sw19/isola/releases/latest/download/Isola.dmg)　 · 　[**▶ 60s demo**](https://github.com/kav-sw19/isola/releases/download/v0.7.1/Isola.mp4)　 · 　[**30s vertical**](https://github.com/kav-sw19/isola/releases/download/v0.7.1/Isola-vertical.mp4)　 · 　[**User guide**](docs/Guide.md)

macOS 14+　 · 　Apple silicon & Intel　 · 　[MIT licence](LICENSE)　 · 　No account or subscription

</div>

## Install

1. [Download **Isola.dmg**](https://github.com/kav-sw19/isola/releases/latest/download/Isola.dmg), open it and drag **Isola** to **Applications**. Eject the disk image.
2. Open **Isola** from Applications. There’s no Dock icon. The first time, Settings opens on **Start** with a short welcome, and the island stays open above it so you see every change as you make it. Later, **hover over the top centre of your screen** or click there to open the island, and click the **cog on the right** for Settings.
3. Pick **Minimal** for music and a few indicators, **Everyday** for everyday tools, or **Everything** for Notes, screenshots and Claude Code. Turn on **Launch at login** if you want it there after a restart.

> [!IMPORTANT]
> The app is ad-hoc signed, **not notarised by Apple**. If macOS can’t verify the developer, check the [release and checksum](https://github.com/kav-sw19/isola/releases/latest) first. If you trust the app, use **System Settings → Privacy & Security → Open Anyway** after the first launch attempt. Don’t disable Gatekeeper. You can also [build from source](docs/Development.md).

**Prefer Homebrew?**

```bash
brew install --cask kav-sw19/tap/isola
```

**Updates:** Isola checks for new versions once a day and offers to install them. Turn this off, or check now, in **Settings → Advanced → Updates**. No Terminal, Xcode or paid developer account is needed.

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

**Keep only what you use.** Press **⌃⌥N** to open the island from anywhere. Settings keeps the island open as you change it, so you see each change live. Reorder Home, choose an attached or floating island, and try one of nine themes or six picture scenes (cherry blossom, a sea otter, aurora, koi, neon night and an autumn fox), or make your own. Adjust size, font, hover delay and motion. [Explore all controls →](docs/Guide.md#make-it-yours)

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

[Build & contribute](docs/Development.md) · [Troubleshoot](docs/Guide.md#troubleshooting) · [Report a bug](https://github.com/kav-sw19/isola/issues/new) · [All releases](https://github.com/kav-sw19/isola/releases)
