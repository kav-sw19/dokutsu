import Foundation

public enum Format {
    /// 0:05, 4:59, 1:02:03.
    public static func clock(_ seconds: TimeInterval) -> String {
        let t = Int(max(0, seconds).rounded(.down))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }

    /// "in 4m", "in 1h 5m", or "now" once it has started.
    public static func until(_ date: Date, now: Date) -> String {
        let m = Int((date.timeIntervalSince(now) / 60).rounded(.up))
        if m <= 0 { return "now" }
        if m < 60 { return "in \(m)m" }
        return "in \(m / 60)h \(m % 60)m"
    }

    /// "42s", "3m 5s", "1h 2m".
    public static func duration(_ seconds: TimeInterval) -> String {
        let t = Int(max(0, seconds))
        if t < 60 { return "\(t)s" }
        if t < 3600 { return "\(t / 60)m \(t % 60)s" }
        return "\(t / 3600)h \(t % 3600 / 60)m"
    }
}

public enum MeetingLinks {
    static let hosts = ["teams.microsoft.com", "teams.live.com", "zoom.us", "meet.google.com", "webex.com",
                        "whereby.com", "chime.aws", "facetime.apple.com"]

    /// The first video-call link in an event's URL, location or notes.
    public static func find(in texts: [String]) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for text in texts {
            for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let url = match.url, let host = url.host?.lowercased() else { continue }
                if hosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return url }
            }
        }
        return nil
    }
}

/// One message from `notchctl`, as written to the inbox folder.
public enum InboxMessage: Equatable {
    case notify(title: String, subtitle: String?, symbol: String, color: String, duration: Double)
    case start(id: String, title: String, location: TerminalLocation? = nil)
    case done(id: String, ok: Bool, title: String?)
    /// A yes/no question (a coding agent's permission request); the answer is written back for `id`, which
    /// names the reply file and so must pass `MessageFiles.isSafeID`.
    case ask(id: String, title: String, detail: String?, source: String?, timeout: Double, location: TerminalLocation? = nil)
    /// The asker stopped waiting (answered in the terminal, or timed out).
    case cancel(id: String)

    public static func parse(_ data: Data) -> InboxMessage? {
        guard let msg = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        switch msg["type"] as? String {
        case "notify":
            guard let title = msg["title"] as? String, !title.isEmpty else { return nil }
            return .notify(title: title, subtitle: msg["subtitle"] as? String, symbol: msg["symbol"] as? String ?? "bell.fill",
                           color: msg["color"] as? String ?? "white", duration: min(max(msg["duration"] as? Double ?? 4, 1), 30))
        case "start":
            guard let id = msg["id"] as? String else { return nil }
            return .start(id: id, title: msg["title"] as? String ?? id, location: TerminalLocation(json: msg["where"]))
        case "done":
            guard let id = msg["id"] as? String else { return nil }
            return .done(id: id, ok: msg["ok"] as? Bool ?? true, title: msg["title"] as? String)
        case "ask":
            guard let id = msg["id"] as? String, MessageFiles.isSafeID(id),
                  let title = msg["title"] as? String, !title.isEmpty else { return nil }
            return .ask(id: id, title: title, detail: msg["detail"] as? String, source: msg["source"] as? String,
                        timeout: min(max(msg["timeout"] as? Double ?? 60, 5), 600), location: TerminalLocation(json: msg["where"]))
        case "cancel":
            guard let id = msg["id"] as? String, MessageFiles.isSafeID(id) else { return nil }
            return .cancel(id: id)
        default:
            return nil
        }
    }
}


/// One-line descriptions of a coding agent's tool call, for the approval island.
public enum ToolSummary {
    public static func describe(tool: String, input: [String: Any]) -> (title: String, detail: String?) {
        func file(_ key: String) -> String? { (input[key] as? String).map { ($0 as NSString).lastPathComponent } }
        switch tool {
        case "Bash":
            let command = (input["command"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let first = command.split(separator: "\n").first.map(String.init) ?? command
            return ("Run: \(first)", input["description"] as? String ?? (command.contains("\n") ? command : nil))
        case "Edit", "MultiEdit": return ("Edit \(file("file_path") ?? "a file")", input["file_path"] as? String)
        case "Write": return ("Write \(file("file_path") ?? "a file")", input["file_path"] as? String)
        case "NotebookEdit": return ("Edit notebook \(file("notebook_path") ?? "")", input["notebook_path"] as? String)
        case "WebFetch":
            let url = input["url"] as? String ?? ""
            return ("Fetch \(URL(string: url)?.host ?? url)", url)
        case "WebSearch": return ("Search the web", input["query"] as? String)
        default:
            if tool.hasPrefix("mcp__") {
                // mcp__<server>__<tool>
                let parts = tool.components(separatedBy: "__")
                return ("Use \(parts.last ?? tool)", parts.count > 2 ? "MCP server: \(parts[1])" : nil)
            }
            return ("Use \(tool)", nil)
        }
    }
}
