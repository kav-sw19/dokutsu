# Using Dōkutsu

[Installation & compatibility](../README.md#install) · [Customisation](#make-it-yours) · [CLI](#notchctl) · [Claude Code](#claude-code) · [Upgrading from Isola](#upgrading-from-isola) · [Troubleshooting](#troubleshooting)

Hover over or click the top centre of your display, or press **⌃⌥N** from anywhere (change it in Settings → Behaviour). With the keyboard, ← and → switch tabs and Esc closes the island. Click the **pin** next to the cog to keep the island open: you can still switch tabs, and it stays put when the pointer leaves or you click another app. Click the pin again, press Esc or press ⌃⌥N to let it close. Click the cog on the right to open Settings. The menu bar capsule has **Open Island** and **Settings…**, and opening the app again from Applications also opens Settings. The first time you open Dōkutsu, Settings opens on Start with a short welcome.

Not sure where something is? Type in the search field at the top of the Settings sidebar (for example "lyrics", "sleep" or "shortcut"), then click a result to jump to it. Settings has seven sections, each described in the sidebar: **Start**, **Look**, **Home**, **Tabs**, **Pop-ups**, **Behaviour** and **Advanced**. Each part of the island has one place: Home for the first tab, music and the clock; Tabs for the other tabs; Pop-ups for everything on the closed island; Advanced for updates, reset, notchctl and Claude Code. While Settings is in front, the island stays open so changes show on the notch as you make them. **Live preview** along the bottom switches the preview between the open and closed island, or turns it off. On the Pop-ups page, **Show** plays an example of each pop-up.

## Tabs

| Tab | What's in it |
|---|---|
| **Home** | The music player (artwork, seekable progress, the current lyric line wrapping to two lines, shuffle, back and forward 10 seconds, repeat), or the clock. Below it, as you enable them: Claude Code approval cards, your next meeting with **Join**, running tasks, the timer, quick actions, external drives with Eject, Bluetooth device batteries, your last three downloads, and (off by default) today's agenda, weather, your next to-do, a world clock, Mac battery and system stats. Arrange them in Settings → Home. |
| **Timer** | Three modes. **Timer**: 1 to 45 minute presets, +1 min, pause. **Pomodoro**: 25 minutes of focus and 5 of break, with 15 after every fourth round; each phase starts by itself. **Stopwatch**: tenths of a second, with pause and reset. |
| **Shelf** | Files you dropped on the notch, or new screenshots you sent there. Drag them out, double-click to open, AirDrop them or reveal them in Finder. The shelf survives restarts. |
| **Clipboard** | The last 20 things you copied; click one to copy it again. Pin a clip to keep it, even after Clear. Links get **Open**, email addresses get **Email**, and hex colours show a swatch. Known concealed pasteboard types are skipped, but not all secrets are marked. |
| **Notes** | One scratchpad, saved as you type. |
| **To-do** | Type and press Return to add; tick to finish (finished items move to the end); **Clear done** tidies up. Turn it on in Settings → Tabs. |
| **Mirror** | Your camera, mirrored, to check how you look before a call. The camera runs only while this tab is open. Turn it on in Settings → Tabs. |

**Quick actions** on Home:
- **Stay awake**: stops your Mac going to sleep. Click to turn it on until you turn it off, or use the ▾ for 15 minutes to 4 hours. While it's on, the button reads **Awake** (with the time left) and a cup shows on the closed island. It survives quitting, restarts and updates (a timed one resumes with the time left), and **Settings → Behaviour → Keep the Mac awake from launch** turns it on whenever Dōkutsu starts.
- **Mic**: mutes the microphone itself, so apps using that input go quiet on supported devices.
- **Colour**: the system eyedropper, which copies the hex value.
- **Output**: switch between speakers, AirPods and monitors.

### Live activities and pop-ups

**Live activities** stay in the notch while they last. If there's more than one, the most important wins:

1. a Claude Code permission request
2. a running `notchctl` task
3. the timer or Pomodoro (green during breaks)
4. the stopwatch
5. a meeting starting within 10 minutes
6. music
7. mic or camera in use

**Pop-ups** appear for a moment when something changes:

- volume, brightness and Caps Lock
- AirPods connected, with left and right battery
- charger plugged in or out, and "Charged to 80% · unplug" at a level you choose
- a new screenshot: drag its thumbnail anywhere, or click to add it to the Shelf
- a USB drive mounted, with **Eject**
- something copied, a download finished, a colour picked
- offline, back online, VPN connected or disconnected
- Focus on or off, Pomodoro phase changes, timer finished, task done or failed

**Off by default, in Settings**:
- Home modules: today's agenda, a world clock, Mac battery (with time left), and system stats (CPU and memory, sampled only while on screen).
- Quick actions: Lock screen, Screenshot, Sleep display, Dark mode.
- Options: the current lyric in the collapsed island (long lines scroll instead of being cut off) and seconds on the clock, in Settings → Home, and trackpad haptics in Settings → Behaviour.

**Gestures**: scroll over the island to change the volume, and swipe sideways over the player to skip tracks. Turn them off in Settings → Behaviour.

**Full screen**: while an app is full screen on the built-in display, the island goes quiet. It keeps what you cause (volume, brightness, Caps Lock), the timer, `notchctl` messages, Claude Code approvals and a meeting starting within 2 minutes. Most other activity is suppressed.

## Make it yours

![Appearance settings with theme gallery and preview](images/settings.png)

Open **Settings** from the cog at the right of the open island, or from the menu bar capsule.

- **Presets**:
  - **Minimal** is music plus the volume, brightness, charger and AirPods pop-ups.
  - **Everyday** adds meetings, Shelf, clipboard, downloads, quick actions, lyrics and more pop-ups.
  - **Everything** adds Notes, screenshots on the Shelf and Claude Code approvals. To-do, Mirror and the extra Home rows are separate: turn them on in Tabs and Home.
  - Change any switch and you're on **Custom**. Picking a preset then asks before it replaces your switches.
- **Themes**: go to **Settings → Look** to [preview all 30 looks](images/themes.webp): 16 colour and glass themes and 14 scenes. For a light background, try Paper, Linen, Seafoam or Washi. For a dark one, choose Midnight, Graphite, Nord, Dracula, Rosé Pine, Solarized, Forest, Ink Blue, Mulberry, Espresso or Sumi. Liquid Glass lets the desktop show through.
- **Scenes**: Cherry Blossom, Sea Otter, Aurora, Koi Pond, Neon Night, Autumn Fox, Moon Cat, Sunset Dunes, Moon Jelly, Alpine Express, Rainy Café, Hummingbird, Torii at Dusk and Snow Lantern. Lyrics use white text with shading behind the words so they stay readable against the artwork.
- **Custom themes**: right-click a theme or scene and choose **Duplicate**. Rename the copy and change its accent. On plain themes you can also edit the background and text colours. Right-click a copy to delete it.
- **Home layout**: arrange the Home tab like Control Centre, in Settings → Home. **On Home** lists the rows that are on (music or clock, next meeting, running tasks, timer, quick actions, USB drives, device batteries, recent downloads), in order; move them up or down, or switch them off. **Add to Home** lists the rest; a row you add goes to the bottom. Rows with settings of their own, like quick actions and weather, have an Options button that jumps to them.
- **Open island**: Attached (grows out of the notch as one shape, the default) or Floating (the notch stays notch-sized and a rounded card drops just below it).
- **Collapsed island**: Black (blends with the notch), Theme (the sides take the theme's colours), or Accent outline (a thin glowing edge).
- **Details**: your own accent colour, font (System, Rounded, Mono, Serif), island size, motion (Snappy, Smooth, Bouncy, Reduced) and hover delay, all shown in a live preview.
- **Privacy**: request exclusion from captures. Some screen-sharing and recording tools can still include the island. Hide sensitive content before sharing.
- **Advanced**: to hide **Support on Ko-fi** at the bottom of the Settings sidebar, turn off **Show Ko-fi link in Settings** under **Support**; the **Ko-fi** link there stays available.

### Weather

Turn on **Weather** in Settings → Home. It shows the temperature now, today's high and low and the chance of rain, from [Open-Meteo](https://open-meteo.com) (free, no account). The place starts as the city in your Mac's time zone, so no location permission is needed. Search for another city in Settings → Home. It refreshes at most every 30 minutes, and only while Home is open.

## notchctl

The command-line tool is inside the app. No extra installation is required. With Dōkutsu running from Applications, try this in Terminal:

```bash
alias notchctl='/Applications/Dokutsu.app/Contents/MacOS/notchctl'
notchctl notify "Hello from Terminal" --subtitle "Ready" --color green
notchctl run -- sleep 3
```

The alias lasts for this shell only. To use the command in other shells, use **Settings → Advanced → notchctl → Copy** and run the copied command. It creates a symlink in `~/.local/bin`; make sure that directory is on your PATH. If a link already exists, inspect it before replacing anything.

```bash
notchctl run -- swift test       # returns the test command’s exit status
notchctl start review "Review"
notchctl done review             # add --fail for an unsuccessful task
notchctl ask "Continue?"         # 0 allow, 1 deny, 2 no answer
notchctl --help
```

Enable **Settings → Pop-ups → Claude Code approvals** to see interactive requests. Messages use local JSON files in `~/Library/Application Support/Dokutsu/inbox`. Replies use the neighbouring `replies` folder. Treat this as a convenience for trusted local programs, not proof of a request’s origin.

## Claude Code

![Sample Claude Code permission request with Deny and Allow](images/approvals.png)

1. Put Dōkutsu in its permanent location. Enable **Settings → Pop-ups → Claude Code approvals**.
2. Choose **Settings → Advanced → Copy hooks**. Back up your existing `~/.claude/settings.json` and merge the copied hooks into it. Keep existing entries. The hooks use the bundled executable’s full path, so no PATH change is needed.
3. Start a new Claude Code session. The island can now show activity, notifications and permission requests. Review the full command in your terminal if the compact view is shortened.

Choose **Deny** or **Allow** on the island. **Terminal** or a 60-second timeout returns the decision to Claude Code.

**Terminal** also brings the exact tab forward in Terminal, iTerm2 or Ghostty, including a tmux pane inside one. Editors and other terminals come to the front as an app. While Claude is working, its row on Home does the same when clicked. Hover over the row to see **Stop**, which presses Esc in that terminal to interrupt the turn (Ghostty, iTerm2 and tmux only). The first time, macOS asks to let Dōkutsu control your terminal app (Automation). Remove the added hooks before moving or deleting the app.

## Upgrading from Isola

Dōkutsu was called Isola. The first time the new version opens, it renames itself from Isola.app to Dokutsu.app. It leaves a link at the old Isola.app path and at the old `~/Library/Application Support/Isola` folder, so Claude Code hooks and notchctl links you added before keep working. Settings, notes, pins and the Shelf carry over. If you remove the app later, remove those links too.

## Troubleshooting

- **Nothing in the Dock?** That’s expected. Look for the menu bar capsule. Check the built-in screen first if you have several displays. Exit full screen, then click at the top centre.
- **Two volume indicators?** Dōkutsu needs Accessibility access to replace Apple's. Click **Allow…** on the welcome card or in Settings → Pop-ups, or check Accessibility under System Settings → Privacy & Security, and turn on the replacement in Settings → Pop-ups. Outputs without software volume controls may leave the keys to macOS.
- **No music or lyrics?** Start playback in an app that publishes Now Playing metadata. Check Settings → Home → Music and clock. Music relies on a private macOS interface, a bundled bridge and the system Perl runtime. macOS updates can break it. Lyrics also need an internet connection and a matching timed track.
- **No Join button?** Check Calendar access, then the event URL, location and notes for a supported meeting link.
- **Permissions changed after an update?** An ad-hoc build can be treated as a new app. Recheck only the permissions you want under Privacy & Security.
- **Removing the app?** Remove any hooks and CLI link you added, disable Launch at login, quit via the menu bar and move the app to the Bin. This leaves preferences, saved notes, pins and local support files in your account. Clearing the Shelf does not delete the original files.
