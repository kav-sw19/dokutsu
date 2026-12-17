import Foundation
import NotchCore

let usage = """
notchctl posts to Dōkutsu's notch from scripts, CI and coding agents.

usage:
  notchctl notify TITLE [--subtitle TEXT] [--symbol SF_SYMBOL] [--color green|red|orange|yellow|blue|purple|pink|cyan|white] [--duration SECONDS]
  notchctl start ID [TITLE]        show a running task (spinner + elapsed time)
  notchctl done ID [--fail] [--title TITLE]
  notchctl run [--title TITLE] -- COMMAND [ARGS...]   run a command and show it in the notch; exits with its status
  notchctl ask TITLE [--detail TEXT] [--source TEXT] [--timeout SECONDS]
                                   ask yes/no in the notch; prints allow|deny|terminal|timeout, exits 0/1/2
  notchctl claude [--timeout SECONDS]   Claude Code hook: use as the command for UserPromptSubmit, Stop,
                                   Notification and PermissionRequest (reads the hook JSON on stdin)
"""


let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

/// Set by `activeRoot()` on first use, and again if that folder stops being usable.
nonisolated(unsafe) var resolvedRoot: URL?

/// The folder this run delivers to and waits in, from the same decision the app makes. Also migrates, as the
/// app does at launch, so a post made before the app's first launch after the rename doesn't create an empty
/// Dokutsu folder and strand the old one. If another run moved the folder since, decides again. Exits when
/// there is no safe folder rather than write anywhere else.
func activeRoot() -> URL {
    guard let root = SupportFolder.resolve(pinned: resolvedRoot, in: support) else {
        unsafeFolder("no usable folder: \(support.appendingPathComponent(SupportFolder.name).path) is not a directory")
    }
    resolvedRoot = root
    return root
}

func unsafeFolder(_ message: String) -> Never {
    FileHandle.standardError.write("notchctl: \(message)\n".data(using: .utf8)!)
    exit(73) // EX_CANTCREAT
}

func post(_ message: [String: Any]) {
    let root = activeRoot()
    guard let inbox = SupportFolder.inbox(of: root) else { unsafeFolder("\(root.path)/inbox is not a directory") }
    guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
    let name = String(format: "%.6f-%@", Date().timeIntervalSince1970, UUID().uuidString)
    let tmp = inbox.appendingPathComponent(".\(name).tmp")
    do {
        try data.write(to: tmp)
        try FileManager.default.moveItem(at: tmp, to: inbox.appendingPathComponent("\(name).json"))
    } catch {
        FileHandle.standardError.write("notchctl: \(error.localizedDescription)\n".data(using: .utf8)!)
    }
}

/// Set from the signal handler; the wait loop sees it and withdraws the question.
nonisolated(unsafe) var interrupted: sig_atomic_t = 0

/// The terminal this was run from: the tty of the nearest ancestor that has one (hooks run with pipes,
/// not the tty, so look up the tree), plus the terminal app and tmux pane from the environment.
let callerLocation: TerminalLocation? = {
    let ps = Process()
    ps.executableURL = URL(fileURLWithPath: "/bin/ps")
    ps.arguments = ["-ax", "-o", "pid=,ppid=,tty="]
    let pipe = Pipe()
    ps.standardOutput = pipe
    ps.standardError = FileHandle.nullDevice
    var rows: [Int32: (ppid: Int32, tty: String)] = [:]
    if (try? ps.run()) != nil {
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        ps.waitUntilExit()
        for line in text.split(separator: "\n") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true)
            guard f.count >= 3, let pid = Int32(f[0]), let ppid = Int32(f[1]) else { continue }
            rows[pid] = (ppid, String(f[2]))
        }
    }
    var pid = getpid()
    var tty: String?
    for _ in 0..<12 {
        guard let row = rows[pid] else { break }
        if let t = TerminalLocation.ttyName(fromPS: row.tty) { tty = t; break }
        if row.ppid <= 1 { break }
        pid = row.ppid
    }
    return TerminalLocation.from(environment: ProcessInfo.processInfo.environment, tty: tty)
}()

func startMessage(id: String, title: String) -> [String: Any] {
    var msg: [String: Any] = ["type": "start", "id": id, "title": title]
    if let callerLocation { msg["where"] = callerLocation.json }
    return msg
}

/// Posts a question and waits for the notch's answer: "allow", "deny", "terminal" or "timeout".
func ask(title: String, detail: String?, source: String?, timeout: Double) -> String {
    let id = UUID().uuidString
    var msg: [String: Any] = ["type": "ask", "id": id, "title": title, "timeout": timeout]
    if let callerLocation { msg["where"] = callerLocation.json }
    if let detail { msg["detail"] = detail }
    if let source { msg["source"] = source }
    let root = activeRoot()
    guard SupportFolder.replies(of: root) != nil else { unsafeFolder("\(root.path)/replies is not a directory") }
    signal(SIGINT) { _ in interrupted = 1 }
    signal(SIGTERM) { _ in interrupted = 1 }
    post(msg)
    let replyName = "\(id).json"
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline && interrupted == 0 {
        // Checked again on every poll so a replies folder swapped for a symlink is never followed, and decided
        // again if another run moved the folder away; only a regular file is read and unlinked.
        let current = SupportFolder.resolve(pinned: resolvedRoot, in: support)
        if let current { resolvedRoot = current }
        if let current, let dir = SupportFolder.replies(of: current), let data = MessageFiles.read(dir.appendingPathComponent(replyName)) {
            if let dir = SupportFolder.replies(of: current) { MessageFiles.remove(dir.appendingPathComponent(replyName)) }
            let decision = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["decision"] as? String
            return decision ?? "terminal"
        }
        usleep(200_000)
    }
    post(["type": "cancel", "id": id])
    return "timeout"
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("\(message)\n\n\(usage)\n".data(using: .utf8)!)
    exit(64)
}

/// Splits `--flag value` options from positional arguments.
func parse(_ args: ArraySlice<String>, flags: Set<String> = []) -> (positional: [String], options: [String: String]) {
    var positional: [String] = []
    var options: [String: String] = [:]
    var i = args.startIndex
    while i < args.endIndex {
        let a = args[i]
        if a.hasPrefix("--") {
            let key = String(a.dropFirst(2))
            if flags.contains(key) { options[key] = "1" }
            else if i + 1 < args.endIndex { options[key] = args[i + 1]; i += 1 }
            else { fail("missing value for \(a)") }
        } else {
            positional.append(a)
        }
        i += 1
    }
    return (positional, options)
}

var args = CommandLine.arguments.dropFirst()
guard let command = args.popFirst() else { fail("missing command") }

switch command {
case "notify":
    let (pos, opt) = parse(args)
    guard let title = pos.first else { fail("notify needs a TITLE") }
    var msg: [String: Any] = ["type": "notify", "title": title]
    if let s = opt["subtitle"] { msg["subtitle"] = s }
    if let s = opt["symbol"] { msg["symbol"] = s }
    if let s = opt["color"] { msg["color"] = s }
    if let s = opt["duration"], let d = Double(s) { msg["duration"] = d }
    post(msg)

case "start":
    let (pos, _) = parse(args)
    guard let id = pos.first else { fail("start needs an ID") }
    post(startMessage(id: id, title: pos.dropFirst().joined(separator: " ").isEmpty ? id : pos.dropFirst().joined(separator: " ")))

case "done":
    let (pos, opt) = parse(args, flags: ["fail"])
    guard let id = pos.first else { fail("done needs an ID") }
    var msg: [String: Any] = ["type": "done", "id": id, "ok": opt["fail"] == nil]
    if let t = opt["title"] { msg["title"] = t }
    post(msg)

case "run":
    guard let sep = args.firstIndex(of: "--") else { fail("run needs -- before the command") }
    let (_, opt) = parse(args[args.startIndex..<sep])
    let cmd = Array(args[(sep + 1)...])
    guard !cmd.isEmpty else { fail("run needs a command") }
    let id = UUID().uuidString
    let title = opt["title"] ?? cmd.joined(separator: " ")
    post(startMessage(id: id, title: title))
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    p.arguments = cmd
    signal(SIGINT, SIG_IGN) // Ctrl-C reaches the child; we stay to report it.
    do { try p.run() } catch {
        post(["type": "done", "id": id, "ok": false])
        fail("cannot run \(cmd[0]): \(error.localizedDescription)")
    }
    p.waitUntilExit()
    post(["type": "done", "id": id, "ok": p.terminationStatus == 0])
    exit(p.terminationStatus)

case "ask":
    let (pos, opt) = parse(args)
    guard let title = pos.first else { fail("ask needs a TITLE") }
    let answer = ask(title: title, detail: opt["detail"], source: opt["source"], timeout: Double(opt["timeout"] ?? "") ?? 60)
    print(answer)
    exit(answer == "allow" ? 0 : answer == "deny" ? 1 : 2)

case "claude":
    // Claude Code hook adapter. Never blocks Claude: anything unexpected prints nothing and exits 0.
    let (_, opt) = parse(args)
    let input = FileHandle.standardInput.readDataToEndOfFile()
    guard let hook = try? JSONSerialization.jsonObject(with: input) as? [String: Any] else { exit(0) }
    let session = hook["session_id"] as? String ?? "session"
    let project = (hook["cwd"] as? String).map { ($0 as NSString).lastPathComponent } ?? "Claude"
    let taskID = "claude-\(session)"
    switch hook["hook_event_name"] as? String {
    case "UserPromptSubmit":
        post(startMessage(id: taskID, title: "Claude · \(project)"))
    case "Stop", "SessionEnd":
        post(["type": "done", "id": taskID, "ok": true])
    case "Notification":
        let message = hook["message"] as? String ?? "Claude is waiting for you"
        post(["type": "notify", "title": "Claude · \(project)", "subtitle": message, "symbol": "exclamationmark.bubble.fill", "color": "orange", "duration": 6])
    case "PermissionRequest":
        let tool = hook["tool_name"] as? String ?? "a tool"
        let summary = ToolSummary.describe(tool: tool, input: hook["tool_input"] as? [String: Any] ?? [:])
        let answer = ask(title: summary.title, detail: summary.detail, source: "Claude · \(project)", timeout: Double(opt["timeout"] ?? "") ?? 60)
        guard answer == "allow" || answer == "deny" else { exit(0) } // terminal or timeout: Claude asks as usual
        var decision: [String: Any] = ["behavior": answer]
        if answer == "deny" { decision["message"] = "Denied from the notch" }
        let out: [String: Any] = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]
        if let data = try? JSONSerialization.data(withJSONObject: out) { FileHandle.standardOutput.write(data) }
    default:
        break
    }
    exit(0)

case "-h", "--help", "help":
    print(usage)

default:
    fail("unknown command \(command)")
}
