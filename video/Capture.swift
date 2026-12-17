import AppKit
import NotchCore
import SwiftUI

let domain = "dokutsu.film." + UUID().uuidString
let fixtureDefaults = UserDefaults(suiteName: domain)!
let fixtureBoard = NSPasteboard.withUniqueName()
defer {
  fixtureDefaults.removePersistentDomain(forName: domain)
  fixtureBoard.releaseGlobally()
}
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let s = AppState()
let prefs = s.settings
prefs.motion = .reduced
prefs.notesEnabled = true
prefs.clipboardEnabled = true
prefs.shelfEnabled = true
prefs.quickActions = true
prefs.recentDownloads = false
prefs.deviceBatteries = false
prefs.todoEnabled = false
prefs.nowPlayingEnabled = true
prefs.accentHex = "5EE6D8"
let geo = NotchGeometry(
  screen: NSScreen.screens[0], hasNotch: true, notchSize: CGSize(width: 156, height: 32))
let output = URL(fileURLWithPath: "video/public", isDirectory: true)
@MainActor func shot(_ id: String, _ tab: IslandTab? = nil) {
  s.model.tab = tab ?? .home
  s.model.expanded = tab != nil
  let view = IslandView(state: s, geometry: geo).environment(
    \.colorScheme, prefs.style.isLight ? .light : .dark)
  let host = NSHostingView(rootView: view)
  let bounds = NSRect(origin: .zero, size: host.fittingSize)
  let window = NSWindow(
    contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
  window.isOpaque = false
  window.backgroundColor = .clear
  window.contentView = host
  window.appearance = NSAppearance(named: prefs.style.isLight ? .aqua : .darkAqua)
  RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
  host.layoutSubtreeIfNeeded()
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(bounds.width) * 3, pixelsHigh: Int(bounds.height) * 3,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  bitmap.size = bounds.size
  host.cacheDisplay(in: bounds, to: bitmap)
  print(id, bitmap.pixelsWide, bitmap.pixelsHigh)
  try! bitmap.representation(using: .png, properties: [:])!.write(
    to: output.appendingPathComponent(id + ".png"))
}
MainActor.assumeIsolated {
  shot("idle")
  s.model.dropTargeted = true
  shot("target", .shelf)
  s.model.dropTargeted = false
  s.shelf.items = [output.appendingPathComponent("Coast.png")]
  shot("shelf", .shelf)
  s.clipboard.items = ["#5EE6D8", "hello@example.com", "Coast • Summer edition"].enumerated().map {
    ClipItem(
      content: .text($0.element), date: Date().addingTimeInterval(-Double($0.offset * 120 + 3)),
      sourceIcon: nil)
  }
  shot("clips", .clipboard)
  s.clipboard.items[0].pinned = true
  shot("pinned", .clipboard)
  s.clipboard.items.swapAt(1, 2)
  shot("recalled", .clipboard)
  s.notes.text = "Send the cover by Friday."
  shot("notes", .notes)
  shot("timer", .timer)
  s.timer.start(1500)
  shot("running", .timer)
  s.timer.startPomodoro()
  shot("pomodoro", .timer)
  for i in 1...6 {
    s.timer.start(1500 - Double(i))
    shot("tick\(i)")
  }
  s.timer.cancel()
  s.nowPlaying.injectSample()
  s.nowPlaying.artwork = NSImage(contentsOf: output.appendingPathComponent("Coast.png"))
  shot("home", .home)
  s.quick.awakeUntil = .distantFuture
  shot("awake", .home)
  s.quick.awakeUntil = nil
  s.quick.micMuted = true
  shot("muted", .home)
  s.quick.micMuted = false
  s.nowPlaying.isPlaying = true
  shot("playing", .home)
  shot("live")
  prefs.accentHex = ""
  for id in [
    "paper", "scene-aurora", "scene-koi", "scene-blossom", "scene-neon", "scene-fox", "scene-otter",
    "scene-torii", "scene-lantern", "sumi", "midnight",
  ] {
    prefs.themeID = id
    shot(id, .home)
  }
  s.model.show(
    .notify(
      NotifyInfo(
        title: "Microphone muted", subtitle: "All apps", symbol: "mic.slash.fill", color: "red")))
  shot("mic")
  s.model.show(.volume(level: 0.68, muted: false))
  shot("volume")
  s.model.show(
    .airPods(
      AirPodsInfo(
        name: "AirPods Pro", left: 80, right: 75, caseLevel: 60, single: nil, isHeadphones: false)))
  shot("airpods")
  s.model.show(
    .charger(
      ChargerRules.message(
        for: ChargerState(onAC: true, percent: 79, charging: true, charged: false))))
  shot("charge")
  prefs.agentApprovals = true
  s.inbox.approvals = [
    ApprovalRequest(
      id: "demo", title: "Run the tests?", detail: "npm test", source: "Claude Code",
      expires: Date().addingTimeInterval(60), timeout: 60)
  ]
  shot("approval", .home)
}
