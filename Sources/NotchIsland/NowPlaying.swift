import AppKit
import Combine

/// Now Playing state streamed from libNIMediaBridge running inside /usr/bin/perl.
final class NowPlaying: ObservableObject {
    @Published private(set) var title = ""
    @Published private(set) var artist = ""
    @Published private(set) var album = ""
    @Published private(set) var artwork: NSImage?
    @Published private(set) var isPlaying = false
    @Published private(set) var duration: Double = 0
    @Published private(set) var appIcon: NSImage?
    @Published private(set) var appBundleID: String?
    private var elapsedAtTimestamp: Double = 0
    private var timestamp: Date?
    private var rate: Double = 1

    var hasMedia: Bool { !title.isEmpty }

    private var process: Process?
    private var buffer = Data()
    private var wantRunning = false
    private var restartDelay: TimeInterval = 1

    // MediaRemote command numbers.
    enum Command: Int { case play = 0, pause = 1, togglePlayPause = 2, next = 4, previous = 5 }

    private var bridgePaths: (script: String, lib: String)? {
        let bundle = Bundle.main
        if let script = bundle.path(forResource: "media-bridge", ofType: "pl"),
           let lib = bundle.privateFrameworksPath.map({ $0 + "/libNIMediaBridge.dylib" }),
           FileManager.default.fileExists(atPath: lib) {
            return (script, lib)
        }
        // `swift run` during development: the dylib sits next to the executable.
        let exeDir = (bundle.executablePath! as NSString).deletingLastPathComponent
        let lib = exeDir + "/libNIMediaBridge.dylib"
        let script = (exeDir as NSString).appendingPathComponent("../../../Resources/media-bridge.pl")
        if FileManager.default.fileExists(atPath: lib), FileManager.default.fileExists(atPath: script) { return (script, lib) }
        return nil
    }

    func currentElapsed(at date: Date = Date()) -> Double {
        var value = elapsedAtTimestamp
        if isPlaying, let timestamp { value += date.timeIntervalSince(timestamp) * (rate == 0 ? 1 : rate) }
        return duration > 0 ? min(max(0, value), duration) : max(0, value)
    }

    func start() {
        wantRunning = true
        guard process == nil, let paths = bridgePaths else {
            if bridgePaths == nil { NSLog("NotchIsland: media bridge not found") }
            return
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [paths.script, paths.lib, "stream"]
        let out = Pipe()
        p.standardOutput = out
        p.standardInput = Pipe() // closed when we exit, which stops the bridge
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            DispatchQueue.main.async { self?.consume(data) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.process = nil
                guard self.wantRunning else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + self.restartDelay) { self.start() }
                self.restartDelay = min(self.restartDelay * 2, 30)
            }
        }
        do {
            try p.run()
            process = p
        } catch {
            NSLog("NotchIsland: cannot start media bridge: \(error)")
        }
    }

    func stop() {
        wantRunning = false
        process?.terminate()
        process = nil
        clear()
    }

    func send(_ command: Command) {
        if command == .togglePlayPause { isPlaying.toggle() } // optimistic; the stream corrects it
        runSend(["NI_CMD": String(command.rawValue)])
    }

    func seek(to seconds: Double) {
        elapsedAtTimestamp = seconds
        timestamp = Date()
        runSend(["NI_CMD": "seek", "NI_ARG": String(seconds)])
    }

    func openPlayerApp() {
        guard let id = appBundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    private func runSend(_ env: [String: String]) {
        guard let paths = bridgePaths else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [paths.script, paths.lib, "send"]
        p.environment = env
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }

    private func consume(_ data: Data) {
        guard !data.isEmpty else { return }
        buffer.append(data)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            if let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { apply(obj) }
        }
    }

    private func apply(_ obj: [String: Any]) {
        restartDelay = 1
        let info = obj["info"] as? [String: Any] ?? [:]
        title = info["Title"] as? String ?? ""
        artist = info["Artist"] as? String ?? ""
        album = info["Album"] as? String ?? ""
        duration = info["Duration"] as? Double ?? 0
        rate = info["PlaybackRate"] as? Double ?? 1
        elapsedAtTimestamp = info["ElapsedTime"] as? Double ?? 0
        if let ts = info["Timestamp"] as? Double { timestamp = Date(timeIntervalSince1970: ts) } else { timestamp = Date() }
        isPlaying = (obj["playing"] as? Bool) ?? ((obj["playing"] as? Int) == 1)

        switch obj["artwork"] as? String {
        case "new":
            if let b64 = obj["artworkData"] as? String, let data = Data(base64Encoded: b64) { artwork = NSImage(data: data) }
        case "none":
            artwork = nil
        default:
            break
        }

        let pid = obj["pid"] as? Int ?? 0
        if pid > 0, let running = NSRunningApplication(processIdentifier: pid_t(pid)) {
            appBundleID = running.bundleIdentifier
            appIcon = running.icon
        } else if !hasMedia {
            appBundleID = nil
            appIcon = nil
        }
    }

    private func clear() {
        title = ""; artist = ""; album = ""; artwork = nil; isPlaying = false; duration = 0
        appIcon = nil; appBundleID = nil
    }
}
