import AppKit
import SwiftUI
import Combine
import NotchCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = AppState()
    var island: IslandPanelController?
    var corners: ScreenCorners?
    var statusMenu: StatusMenu?
    let settingsWindow = SettingsWindowController()

    let brightness = BrightnessMonitor()
    let volume = VolumeMonitor()
    let capsLock = CapsLockMonitor()
    let mediaKeys = MediaKeyInterceptor()
    let airPods = AirPodsMonitor()
    let network = NetworkMonitor()
    let charger = ChargerMonitor()
    private var bag = Set<AnyCancellable>()
    private var debugTimer: Timer?

    private var model: IslandModel { state.model }
    private var settings: Settings { state.settings }

    /// Opening the app again (from Applications, Spotlight or the Dock) shows Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settingsWindow.show()
        return false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = Updater.shared // starts Sparkle's scheduled checks
        IslandPreview.shared.model = state.model
        TerminalFocus.onError = { [weak self] message in
            self?.model.show(.notify(NotifyInfo(title: "Couldn't switch", subtitle: message, symbol: "terminal.fill", color: "orange")), duration: 4)
        }
        Updater.shared.onUpdateFound = { [weak self] version in
            // Long enough to notice and click; hovering over it holds it there.
            self?.model.show(.updateReady(version), duration: 12)
        }
        HotKey.shared.onPress = { [weak self] in self?.island?.toggleFromKeyboard() }
        island = IslandPanelController(state: state)
        HotKey.shared.register(settings.openShortcut)
        corners = ScreenCorners()
        statusMenu = StatusMenu(openIsland: { [weak self] in self?.island?.toggleFromKeyboard() },
                                openSettings: { [weak self] in self?.settingsWindow.show() })
        state.openSettings = { [weak self] in self?.settingsWindow.show() }

        // Like Apple's, the volume and brightness pop-ups are for key presses. While the key interceptor is
        // active it shows them itself, so changes from anywhere else (apps, sliders, auto-brightness, dimming) are ignored.
        volume.onChange = { [weak self] level, muted in
            guard let self, self.settings.showVolumeHUD else { return }
            if self.mediaKeys.isActive && self.mediaKeys.handlesVolume() { return }
            self.model.show(.volume(level: level, muted: muted))
        }
        capsLock.onChange = { [weak self] on in
            guard let self, self.settings.showCapsLockHUD else { return }
            self.model.show(.capsLock(on), duration: 1.4)
        }
        mediaKeys.handlesVolume = { [weak self] in
            guard let s = self?.settings else { return false }
            return s.replaceSystemHUD && s.showVolumeHUD
        }
        mediaKeys.handlesBrightness = { [weak self] in
            guard let s = self?.settings else { return false }
            return s.replaceSystemHUD && s.showBrightnessHUD
        }
        mediaKeys.onVolume = { [weak self] level, muted in
            guard let self else { return }
            if self.model.expanded { self.model.showLevelFeedback(symbol: Symbols.speaker(level, muted), level: muted ? 0 : level) }
            else { self.model.show(.volume(level: level, muted: muted)) }
        }
        mediaKeys.handlesKeyboardLight = { [weak self] in
            guard let s = self?.settings else { return false }
            return s.replaceSystemHUD && s.showKeyboardLightHUD && KeyboardBacklight.shared.isAvailable
        }
        mediaKeys.onKeyboardLight = { [weak self] level in
            guard let self else { return }
            if self.model.expanded { self.model.showLevelFeedback(symbol: level <= 0 ? "light.min" : "light.max", level: level) }
            else { self.model.show(.keyboardLight(level: level)) }
        }
        // Changes from Control Centre (and the keys, when we're not handling them) arrive as notifications.
        KeyboardBacklight.shared.onChange = { [weak self] level in
            guard let self, self.settings.showKeyboardLightHUD else { return }
            if self.model.expanded { self.model.showLevelFeedback(symbol: level <= 0 ? "light.min" : "light.max", level: level) }
            else { self.model.show(.keyboardLight(level: level)) }
        }
        KeyboardBacklight.shared.start()
        mediaKeys.onBrightness = { [weak self] level in
            guard let self else { return }
            if self.model.expanded { self.model.showLevelFeedback(symbol: level < 0.3 ? "sun.min.fill" : "sun.max.fill", level: level) }
            else { self.model.show(.brightness(level: level)) }
        }
        brightness.onChange = { [weak self] old, new in
            guard let self, self.settings.showBrightnessHUD else { return }
            if self.mediaKeys.isActive && self.mediaKeys.handlesBrightness() { return }
            // Without the interceptor the key press is invisible to us; recognise it by its step instead.
            guard BrightnessFilter.looksLikeKeyPress(from: old, to: new) else { return }
            self.model.show(.brightness(level: new))
        }
        airPods.onConnect = { [weak self] device in
            guard let self, self.settings.showAirPodsHUD else { return }
            self.model.show(.airPods(device), duration: 4)
        }
        state.focus.onChange = { [weak self] f in
            guard let self, self.settings.showFocusHUD else { return }
            self.model.show(.focus(f), duration: 2.5)
        }
        state.downloads.onDownload = { [weak self] info in
            guard let self, self.settings.downloadsHUD else { return }
            self.model.show(.download(info), duration: 4)
        }
        state.clipboard.onCopy = { [weak self] item in
            guard let self, self.settings.clipboardHUD else { return }
            self.model.show(.clipboard(item), duration: 1.8)
        }
        network.onChange = { [weak self] change in
            guard let self, self.settings.networkHUD else { return }
            self.model.show(.network(change), duration: 3)
        }
        charger.onFull = { [weak self] level in
            self?.model.show(.charger(ChargerRules.fullMessage(level: level)), duration: 4)
        }
        charger.onChange = { [weak self] state in
            self?.model.show(.charger(ChargerRules.message(for: state)), duration: 2.5)
        }
        state.quick.onMicChange = { [weak self] muted in
            self?.model.show(.notify(NotifyInfo(title: muted ? "Microphone muted" : "Microphone on", subtitle: muted ? "All apps" : nil,
                                                symbol: muted ? "mic.slash.fill" : "mic.fill", color: muted ? "red" : "green")), duration: 2)
        }
        state.quick.onColorPicked = { [weak self] hex in
            guard let self else { return }
            let icon = NSImage(systemSymbolName: "eyedropper.halffull", accessibilityDescription: "Colour picker")
            self.state.clipboard.recordOwn(text: hex, sourceIcon: icon)
            self.model.show(.color(hex), duration: 2.5)
        }
        state.timer.onPomodoroPhase = { [weak self] step in
            let title = step.phase == .focus ? "Focus · round \(step.round)" : "\(step.phase.label) · \(Int(step.duration / 60)) min"
            self?.model.show(.notify(NotifyInfo(title: title, subtitle: step.phase == .focus ? "Back to it" : "Step away",
                                                symbol: step.phase == .focus ? "brain.head.profile" : "cup.and.saucer.fill",
                                                color: step.phase == .focus ? "blue" : "green")), duration: 4)
        }
        state.screenshots.onScreenshot = { [weak self] shot in self?.model.show(.screenshot(shot), duration: 6) }
        state.drives.onMount = { [weak self] drive in self?.model.show(.drive(drive), duration: 5) }
        state.drives.onEjected = { [weak self] name, ok in
            self?.model.show(.notify(NotifyInfo(title: name, subtitle: ok ? "Safe to remove" : "In use, can't eject",
                                                symbol: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                                                color: ok ? "green" : "orange")), duration: 3)
        }
        state.timer.onFinish = { [weak self] in self?.model.show(.timerDone, duration: 6) }
        state.inbox.onNotify = { [weak self] info, duration in self?.model.show(.notify(info), duration: duration) }

        settings.$nowPlayingEnabled.sink { [weak self] on in
            on ? self?.state.nowPlaying.start() : self?.state.nowPlaying.stop()
        }.store(in: &bag)
        // The calendar runs for the meeting countdown or the agenda row.
        Publishers.CombineLatest(settings.$calendarEnabled, settings.$homeShowAgenda)
            .map { $0 || $1 }
            .removeDuplicates()
            .sink { [weak self] on in on ? self?.state.calendar.start() : self?.state.calendar.stop() }
            .store(in: &bag)
        // The Downloads folder is watched while either the pop-up or the Home row wants it.
        Publishers.CombineLatest(settings.$downloadsHUD, settings.$recentDownloads)
            .map { $0 || $1 }
            .removeDuplicates()
            .sink { [weak self] on in on ? self?.state.downloads.start() : self?.state.downloads.stop() }
            .store(in: &bag)
        settings.$replaceSystemHUD.sink { [weak self] on in
            on ? self?.mediaKeys.start() : self?.mediaKeys.stop()
        }.store(in: &bag)
        settings.$showCapsLockHUD.sink { [weak self] on in
            on ? self?.capsLock.start() : self?.capsLock.stop()
        }.store(in: &bag)
        settings.$clipboardEnabled.sink { [weak self] on in
            on ? self?.state.clipboard.start() : self?.state.clipboard.stop()
        }.store(in: &bag)
        settings.$networkHUD.sink { [weak self] on in
            on ? self?.network.start() : self?.network.stop()
        }.store(in: &bag)
        // Full-screen quiet mode: on only while the setting is on and an app is full screen on the island's display.
        settings.$quietInFullScreen.sink { [weak self] on in
            on ? self?.state.fullscreen.start() : self?.state.fullscreen.stop()
        }.store(in: &bag)
        Publishers.CombineLatest(settings.$quietInFullScreen, state.fullscreen.$isFullscreen)
            .map { $0 && $1 }
            .removeDuplicates()
            .sink { [weak self] quiet in
                guard let self else { return }
                self.model.quiet = quiet
                if quiet { self.model.expanded = false; self.model.tab = .home }
            }
            .store(in: &bag)
        settings.$fullChargeLevel.sink { [weak self] level in self?.charger.watchFullCharge(level: level) }.store(in: &bag)
        settings.$chargerHUD.sink { [weak self] on in
            on ? self?.charger.start() : self?.charger.stop()
        }.store(in: &bag)
        settings.$screenshotShelf.sink { [weak self] on in on ? self?.state.screenshots.start() : self?.state.screenshots.stop() }.store(in: &bag)
        settings.$driveEject.sink { [weak self] on in on ? self?.state.drives.start() : self?.state.drives.stop() }.store(in: &bag)
        // Lyrics: one request when the track changes, only while the feature is on.
        Publishers.CombineLatest3(state.nowPlaying.$title, state.nowPlaying.$artist, settings.$lyricsEnabled)
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self] title, artist, enabled in
                guard let self else { return }
                if enabled { self.state.lyrics.update(title: title, artist: artist, album: self.state.nowPlaying.album, duration: self.state.nowPlaying.duration) }
                else { self.state.lyrics.clear() }
            }
            .store(in: &bag)
        settings.$agentApprovals.sink { [weak self] on in self?.state.inbox.approvalsEnabled = on }.store(in: &bag)
        settings.$roundedCorners.sink { [weak self] on in
            self?.corners?.setEnabled(on)
        }.store(in: &bag)

        if UserDefaults.standard.bool(forKey: "debugHooks") { installDebugHooks() }

        brightness.start()
        volume.start()
        airPods.start()
        state.focus.start()
        state.privacy.start()
        state.inbox.start()

        state.quick.restoreAwake(alwaysOnLaunch: settings.keepAwakeOnLaunch)

        // First launch: Settings opens on Start with a welcome card, which also asks for Accessibility.
        if !UserDefaults.standard.bool(forKey: "welcomeSeen") { settingsWindow.show(pane: .start) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.nowPlaying.stop()
        state.quick.suspendAwakeForQuit() // remembered, so it comes back after a restart or update
        brightness.stop()
    }

    /// `defaults write com.kav.isola debugHooks -bool true`, then write a command to the file named by
    /// `debugCommandFile` (default /tmp/dokutsu-debug). See README for the commands.
    private func installDebugHooks() {
        let path = UserDefaults.standard.string(forKey: "debugCommandFile") ?? "/tmp/dokutsu-debug"
        debugTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, let raw = try? String(contentsOfFile: path, encoding: .utf8) else { return }
            try? FileManager.default.removeItem(atPath: path)
            self.debug(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func debug(_ command: String) {
        switch command {
        case "expand": model.expanded = true
        case "collapse": model.expanded = false; model.tab = .home
        case "pin": model.userPinned.toggle()
        case let c where c.hasPrefix("tab:"):
            if let tab = IslandTab(rawValue: String(c.dropFirst(4))) { model.tab = tab; model.expanded = true }
        case let c where c.hasPrefix("timer:"): state.timer.start(TimeInterval(c.dropFirst(6)) ?? 300)
        case "timer-cancel": state.timer.cancel()
        case "pomodoro": state.timer.startPomodoro()
        case "pomodoro-skip": state.timer.skipPhase()
        case "stopwatch": state.stopwatch.toggle()
        case "stopwatch-reset": state.stopwatch.reset()
        case "drive-hud": model.show(.drive(DriveInfo(url: URL(fileURLWithPath: "/Volumes/SANDISK"), name: "SANDISK")), duration: 4)
        case "drives": state.drives.refresh(); NSLog("Dokutsu drives %@", state.drives.drives.map(\.name).joined(separator: ", "))
        case "airpods": model.show(.airPods(AirPodsInfo(name: "AirPods Pro", left: 80, right: 75, caseLevel: 60, single: nil, isHeadphones: false)), duration: 4)
        case "focus": model.show(.focus(FocusState(active: true, name: "Work", symbol: "briefcase.fill")), duration: 4)
        case "brightness": model.show(.brightness(level: 0.6), duration: 4)
        case "keyboard-light": model.show(.keyboardLight(level: 0.45), duration: 4)
        case "settings": settingsWindow.show()
        case "lyrics-long":
            state.lyrics.inject([LyricLine(time: 0, text: "This is a deliberately long lyric line that keeps going well past the width of the player so we can see it wrap onto a second line")])
        case let c where c.hasPrefix("shelf-add:"): state.shelf.add([URL(fileURLWithPath: String(c.dropFirst(10)))])
        case "shelf-clear": state.shelf.clear()
        case "notes-clear": state.notes.text = ""
        case let c where c.hasPrefix("notes:"): state.notes.text = String(c.dropFirst(6))
        case "approve": if let r = state.inbox.approvals.first { state.inbox.answer(r, allow: true) }
        case "deny": if let r = state.inbox.approvals.first { state.inbox.answer(r, allow: false) }
        case "awake": state.quick.keepAwake(for: 3600)
        case "awake-forever": state.quick.keepAwake(for: nil)
        case "awake-off": state.quick.stopAwake()
        case "mic": state.quick.toggleMic(); NSLog("Dokutsu mic muted=%d", state.quick.micMuted ? 1 : 0)
        case let c where c.hasPrefix("color:"):
            let hex = String(c.dropFirst(6))
            state.clipboard.recordOwn(text: hex, sourceIcon: NSImage(systemSymbolName: "eyedropper.halffull", accessibilityDescription: nil))
            model.show(.color(hex), duration: 4)
        case "outputs": state.quick.refreshOutputs(); NSLog("Dokutsu outputs %@ current %d", state.quick.outputs.map(\.name).joined(separator: ", "), state.quick.currentOutput)
        case let c where c.hasPrefix("settings:"): settingsWindow.show(pane: SettingsPane(rawValue: String(c.dropFirst(9))))
        case "settings-close": settingsWindow.close()
        case let c where c.hasPrefix("settings-search:"): settingsWindow.show(); SettingsNavigation.shared.query = String(c.dropFirst(16))
        case "settings-search-open":
            let nav = SettingsNavigation.shared
            if let first = SettingsIndex.search(nav.query).first { nav.open(first) }
        case "media-sample": state.nowPlaying.injectSample()
        case let c where c.hasPrefix("update-ready:"): model.show(.updateReady(String(c.dropFirst(13))), duration: 8)
        case "downloads-tuck":
            let d = UserDefaults.standard
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { d.set(!d.bool(forKey: "recentDownloadsTucked"), forKey: "recentDownloadsTucked") }
        case "focus-task": if let loc = state.inbox.tasks.last?.location { TerminalFocus.focus(loc) } else { NSLog("Dokutsu: no task location") }
        case "task-where": NSLog("Dokutsu task-where %@", String(describing: state.inbox.tasks.last?.location))
        case "check-updates": Updater.shared.checkNow()
        case let c where c.hasPrefix("theme:"): settings.themeID = String(c.dropFirst(6))
        case let c where c.hasPrefix("style:"): if let st = ExpandedStyle(rawValue: String(c.dropFirst(6))) { settings.expandedStyle = st }
        case let c where c.hasPrefix("look:"): if let l = CollapsedLook(rawValue: String(c.dropFirst(5))) { settings.collapsedLook = l }
        case let c where c.hasPrefix("preset:"): if let p = Preset(rawValue: String(c.dropFirst(7))) { settings.apply(p) }
        case let c where c.hasPrefix("font:"): if let f = FontStyle(rawValue: String(c.dropFirst(5))) { settings.fontStyle = f }
        case "charger-in": model.show(.charger(ChargerRules.message(for: ChargerState(onAC: true, percent: 79, charging: true, charged: false))), duration: 3)
        case "charger-hold": model.show(.charger(ChargerRules.message(for: ChargerState(onAC: true, percent: 80, charging: false, charged: false))), duration: 3)
        case "charger-out": model.show(.charger(ChargerRules.message(for: ChargerState(onAC: false, percent: 64, charging: false, charged: false))), duration: 3)
        case "charger-full": model.show(.charger(ChargerRules.fullMessage(level: 80)), duration: 3)
        case let c where c.hasPrefix("clip-pin"): if let first = state.clipboard.recent.first { state.clipboard.togglePin(first) }
        case "charger-state": NSLog("Dokutsu charger %@", String(describing: ChargerMonitor.read()))
        case "size": NSLog("Dokutsu size %.0f %.0f expanded=%d", model.islandSize.width, model.islandSize.height, model.expanded ? 1 : 0)
        case "net-offline": network.simulate(NetState(online: false, medium: .none, vpn: false))
        case "net-online": network.simulate(NetState(online: true, medium: .wifi, vpn: false))
        case "net-vpn": network.simulate(NetState(online: true, medium: .wifi, vpn: true))
        case "net-state": NSLog("Dokutsu: network state \(String(describing: network.state))")
        default: NSLog("Dokutsu: unknown debug command \(command)")
        }
    }
}
