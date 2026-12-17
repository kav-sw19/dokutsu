import AppKit
import NotchCore

/// Brings a coding agent's terminal tab to the front, or presses Esc in it. The methods follow whosup:
/// Terminal and iTerm2 are matched by tty over AppleScript; Ghostty by briefly reporting a marker working
/// directory on the tty (OSC 7) and asking Ghostty which terminal has it; tmux by selecting the pane first.
/// Anything else (VS Code, Cursor, Warp, WezTerm…) is brought forward as an app.
/// AppleScript runs through osascript off the main thread; macOS asks once for Automation permission.
enum TerminalFocus {
    /// Shown on the island when it didn't work.
    static var onError: ((String) -> Void)?

    static func focus(_ location: TerminalLocation) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try focusNow(location) }
            if case .failure(let error) = result { DispatchQueue.main.async { onError?("\(error)") } }
        }
    }

    /// Esc, to interrupt an agent's turn (tmux, Ghostty and iTerm2 only; see `TerminalLocation.canSendKeys`).
    static func sendEscape(_ location: TerminalLocation) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try escapeNow(location) }
            if case .failure(let error) = result { DispatchQueue.main.async { onError?("\(error)") } }
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ d: String) { description = d }
    }

    // MARK: Focus

    private static func focusNow(_ loc: TerminalLocation) throws {
        // Inside tmux: show the pane, then the terminal its client is in.
        var tty = loc.tty
        if let pane = loc.tmuxPane {
            _ = try tmux(loc, ["select-window", "-t", pane])
            _ = try tmux(loc, ["select-pane", "-t", pane])
            if let session = try? tmux(loc, ["display-message", "-p", "-t", pane, "#{session_name}"]).trimmingCharacters(in: .whitespacesAndNewlines),
               let clients = try? tmux(loc, ["list-clients", "-F", "#{client_tty} #{session_name}"]),
               let client = clients.split(separator: "\n").first(where: { $0.hasSuffix(" " + session) })?.split(separator: " ").first {
                tty = String(client).replacingOccurrences(of: "/dev/", with: "")
            }
        }
        switch loc.app {
        case .terminal:
            guard let tty else { return activate("com.apple.Terminal") }
            try expectOK(osascript("""
            tell application "Terminal"
            repeat with w in windows
            repeat with t in tabs of w
            if tty of t is "/dev/\(tty)" then
            set selected tab of w to t
            set index of w to 1
            activate
            return "ok"
            end if
            end repeat
            end repeat
            end tell
            return "missing"
            """), "Terminal has no tab for that session any more")
        case .iTerm:
            guard let tty else { return activate("com.googlecode.iterm2") }
            try expectOK(osascript("""
            tell application "iTerm2"
            repeat with w in windows
            repeat with t in tabs of w
            repeat with s in sessions of t
            if tty of s is "/dev/\(tty)" then
            select w
            tell t to select
            tell s to select
            activate
            return "ok"
            end if
            end repeat
            end repeat
            end repeat
            end tell
            return "missing"
            """), "iTerm2 has no session for that tab any more")
        case .ghostty:
            guard let tty else { return activate("com.mitchellh.ghostty") }
            let id = try ghosttyTerminal(tty)
            _ = try osascript("tell application \"Ghostty\"\nfocus (first terminal whose id is \"\(id)\")\nactivate\nend tell")
        case .other(let bundleID):
            // Editors and other terminals don't let another app pick a tab; bring the window forward.
            activate(bundleID)
        case .unknown:
            throw Failure("Dōkutsu doesn't know which app that terminal is in")
        }
    }

    private static func activate(_ bundleID: String) {
        DispatchQueue.main.async {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.activate()
        }
    }

    // MARK: Esc

    private static func escapeNow(_ loc: TerminalLocation) throws {
        if let pane = loc.tmuxPane {
            _ = try tmux(loc, ["send-keys", "-t", pane, "Escape"])
            return
        }
        guard let tty = loc.tty else { throw Failure("No terminal to press Esc in") }
        switch loc.app {
        case .ghostty:
            let id = try ghosttyTerminal(tty)
            _ = try osascript("tell application \"Ghostty\" to send key \"escape\" to (first terminal whose id is \"\(id)\")")
        case .iTerm:
            try expectOK(osascript("""
            tell application "iTerm2"
            repeat with w in windows
            repeat with t in tabs of w
            repeat with s in sessions of t
            if tty of s is "/dev/\(tty)" then
            tell s to write text (ASCII character 27) newline NO
            return "ok"
            end if
            end repeat
            end repeat
            end repeat
            end tell
            return "missing"
            """), "iTerm2 has no session for that tab any more")
        default:
            throw Failure("Dōkutsu can't press keys in that terminal")
        }
    }

    // MARK: Ghostty

    /// Ghostty's id for the terminal on `tty`. Its AppleScript has no tty, but it reports each terminal's
    /// working directory, which programs set with OSC 7: report a unique marker directory on the tty, ask
    /// which terminal has it, then put the real directory back.
    private static func ghosttyTerminal(_ tty: String) throws -> String {
        let listing = try osascript("""
        tell application "Ghostty"
        set out to ""
        repeat with t in terminals
        set out to out & (id of t) & (ASCII character 9) & (working directory of t) & linefeed
        end repeat
        return out
        end tell
        """)
        var dirs: [String: String] = [:]
        for line in listing.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            if parts.count == 2 { dirs[parts[0]] = parts[1] }
        }
        let marker = "/tmp/dokutsu-focus-\(getpid())-\(Int(Date().timeIntervalSince1970 * 1000))"
        try reportDirectory(marker, on: tty)
        let found = try? osascript("""
        set marker to "\(marker)"
        repeat 30 times
        tell application "Ghostty"
        try
        return id of (first terminal whose working directory is marker)
        end try
        end tell
        delay 0.03
        end repeat
        return ""
        """).trimmingCharacters(in: .whitespacesAndNewlines)
        let id = found.flatMap { $0.isEmpty ? nil : $0 }
        let previous = id.flatMap { dirs[$0] }.flatMap { $0.hasPrefix("/") ? $0 : nil } ?? NSHomeDirectory()
        try? reportDirectory(previous, on: tty)
        guard let id else { throw Failure("Ghostty didn't report a terminal for that session") }
        return id
    }

    private static func reportDirectory(_ path: String, on tty: String) throws {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/-_.~"))
        let encoded = path.addingPercentEncoding(withAllowedCharacters: allowed) ?? path
        guard let handle = FileHandle(forWritingAtPath: "/dev/\(tty)") else { throw Failure("Can't reach that terminal") }
        defer { try? handle.close() }
        handle.write(Data("\u{1B}]7;file://localhost\(encoded)\u{07}".utf8))
    }

    // MARK: Helpers

    private static func expectOK(_ result: String, _ message: String) throws {
        if result.trimmingCharacters(in: .whitespacesAndNewlines) != "ok" { throw Failure(message) }
    }

    @discardableResult
    private static func osascript(_ script: String) throws -> String {
        try run("/usr/bin/osascript", ["-e", script], failure: { err in
            err.contains("-1743") || err.contains("Not authorized")
                ? "Allow Dōkutsu under System Settings › Privacy & Security › Automation"
                : (err.split(separator: "\n").last.map(String.init) ?? "AppleScript failed")
        })
    }

    private static func tmux(_ loc: TerminalLocation, _ args: [String]) throws -> String {
        guard let path = ["/opt/homebrew/bin/tmux", "/usr/local/bin/tmux", "/usr/bin/tmux"].first(where: FileManager.default.isExecutableFile)
        else { throw Failure("tmux isn't installed where Dōkutsu can find it") }
        let socket = loc.tmuxSocket.map { ["-S", $0] } ?? []
        return try run(path, socket + args, failure: { $0.isEmpty ? "tmux failed" : $0 })
    }

    private static func run(_ tool: String, _ args: [String], failure: (String) -> String) throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw Failure(failure(String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        return String(decoding: data, as: UTF8.self)
    }
}
