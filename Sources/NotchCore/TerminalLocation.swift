import Foundation

/// Where a `notchctl` caller is running, so the island can bring that exact terminal tab forward.
/// Recorded by notchctl from its own process tree and environment (the same signals whosup uses).
public struct TerminalLocation: Equatable, Sendable {
    /// `ttys003`: the terminal device of the nearest ancestor that has one.
    public var tty: String?
    /// Bundle ID of the app the shell was started from (`com.mitchellh.ghostty`, `com.microsoft.VSCode`…).
    public var appBundleID: String?
    /// TERM_PROGRAM (`Apple_Terminal`, `iTerm.app`, `ghostty`, `vscode`, `WezTerm`, `tmux`…).
    public var program: String?
    /// Inside tmux: the pane (`%3`) and the server socket (from TMUX), to select the pane first.
    public var tmuxPane: String?
    public var tmuxSocket: String?

    public init(tty: String? = nil, appBundleID: String? = nil, program: String? = nil, tmuxPane: String? = nil, tmuxSocket: String? = nil) {
        self.tty = tty
        self.appBundleID = appBundleID
        self.program = program
        self.tmuxPane = tmuxPane
        self.tmuxSocket = tmuxSocket
    }

    public var isEmpty: Bool { tty == nil && appBundleID == nil && tmuxPane == nil }

    /// Which terminal app this is, as far as focusing goes.
    public enum App: Equatable, Sendable { case terminal, iTerm, ghostty, other(bundleID: String), unknown }

    public var app: App {
        switch appBundleID?.lowercased() {
        case "com.apple.terminal"?: return .terminal
        case "com.googlecode.iterm2"?: return .iTerm
        case "com.mitchellh.ghostty"?: return .ghostty
        case let id? where !id.isEmpty: return .other(bundleID: appBundleID!)
        default:
            switch program {
            case "Apple_Terminal": return .terminal
            case "iTerm.app": return .iTerm
            case "ghostty": return .ghostty
            default: return .unknown
            }
        }
    }

    /// Whether Dōkutsu can press Esc there to interrupt an agent (tmux, Ghostty, iTerm2).
    public var canSendKeys: Bool {
        if tmuxPane != nil { return true }
        switch app {
        case .ghostty, .iTerm: return tty != nil
        default: return false
        }
    }

    // MARK: Wire format (inside notchctl's JSON messages)

    public var json: [String: String] {
        var out: [String: String] = [:]
        out["tty"] = tty
        out["app"] = appBundleID
        out["program"] = program
        out["tmuxPane"] = tmuxPane
        out["tmuxSocket"] = tmuxSocket
        return out
    }

    public init?(json: Any?) {
        guard let d = json as? [String: Any] else { return nil }
        func clean(_ key: String) -> String? {
            guard let s = d[key] as? String else { return nil }
            let t = s.trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? nil : t
        }
        // Only plain device names: this ends up in a /dev path and an AppleScript string.
        let tty = clean("tty").flatMap { $0.range(of: #"^tty[a-z]*[0-9]+$"#, options: .regularExpression) != nil ? $0 : nil }
        let pane = clean("tmuxPane").flatMap { $0.range(of: #"^%[0-9]+$"#, options: .regularExpression) != nil ? $0 : nil }
        self.init(tty: tty, appBundleID: clean("app"), program: clean("program"), tmuxPane: pane,
                  tmuxSocket: pane == nil ? nil : clean("tmuxSocket"))
        if isEmpty { return nil }
    }

    /// From the caller's environment and the tty found by walking up its process tree.
    public static func from(environment env: [String: String], tty: String?) -> TerminalLocation? {
        // TMUX is "socket,pid,session".
        let socket = env["TMUX"].flatMap { $0.split(separator: ",").first.map(String.init) }
        let location = TerminalLocation(json: [
            "tty": tty ?? "", "app": env["__CFBundleIdentifier"] ?? "", "program": env["TERM_PROGRAM"] ?? "",
            "tmuxPane": env["TMUX_PANE"] ?? "", "tmuxSocket": socket ?? "",
        ] as [String: Any])
        return location
    }

    /// The tty column of `ps -o tty=` for one process: `ttys003`, or nil for `??`.
    public static func ttyName(fromPS column: String) -> String? {
        let t = column.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t != "??", t != "-" else { return nil }
        return t.hasPrefix("tty") ? t : "tty" + t
    }
}
