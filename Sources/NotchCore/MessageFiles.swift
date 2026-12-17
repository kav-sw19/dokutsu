import Foundation

/// The JSON message files notchctl and the app exchange through the inbox and replies folders. Only regular
/// files are read, written over or removed, and never through a symlink, so nothing else that ends up in those
/// folders (a directory, a link, a pipe) is followed or deleted.
public enum MessageFiles {
    /// An ask request's ID names its reply file, so it must be one safe path component: 1-128 characters of
    /// A-Z, a-z, 0-9, '.', '_' and '-', not starting with '.'.
    public static func isSafeID(_ id: String) -> Bool {
        let bytes = Array(id.utf8)
        guard (1...128).contains(bytes.count), bytes[0] != UInt8(ascii: ".") else { return false }
        return bytes.allSatisfy { b in
            (b >= UInt8(ascii: "A") && b <= UInt8(ascii: "Z")) || (b >= UInt8(ascii: "a") && b <= UInt8(ascii: "z"))
                || (b >= UInt8(ascii: "0") && b <= UInt8(ascii: "9"))
                || b == UInt8(ascii: ".") || b == UInt8(ascii: "_") || b == UInt8(ascii: "-")
        }
    }

    /// The entry at `url` itself (lstat, so a symlink is not followed) is a regular file.
    public static func isRegularFile(_ url: URL) -> Bool {
        lstatMode(url).map { $0 & S_IFMT == S_IFREG } ?? false
    }

    /// The `*.json` messages in `dir` that are regular files, oldest name first. Hidden names (temp files being
    /// written) and anything else in the folder are left out.
    public static func messages(in dir: URL, fileManager: FileManager = .default) -> [URL] {
        guard let entries = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        return entries
            .filter { $0.pathExtension == "json" && !$0.lastPathComponent.hasPrefix(".") && isRegularFile($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// The contents of `url` if it is a regular file, opened without following a symlink.
    public static func read(_ url: URL) -> Data? {
        // O_NONBLOCK so a pipe swapped in after the listing cannot block; the fstat below rejects it anyway.
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var st = stat()
        guard fstat(fd, &st) == 0, st.st_mode & S_IFMT == S_IFREG else { return nil }
        return try? handle.readToEnd() ?? Data()
    }

    /// Unlinks `url` if it is a regular file. Never removes a directory or follows a symlink.
    @discardableResult
    public static func remove(_ url: URL) -> Bool {
        isRegularFile(url) && unlink(url.path) == 0
    }

    /// Writes `data` to `destination` through an exclusively created 0600 temp file beside it, then renames
    /// it into place without replacing anything. Skips (returns false) when anything is already at `destination`.
    @discardableResult
    public static func write(_ data: Data, to destination: URL) -> Bool {
        if lstatMode(destination) != nil { return false }
        let tmp = destination.deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).\(UUID().uuidString).tmp")
        let fd = open(tmp.path, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return false }
        var ok = data.withUnsafeBytes { buffer -> Bool in
            var offset = 0
            while offset < buffer.count {
                let n = Darwin.write(fd, buffer.baseAddress! + offset, buffer.count - offset)
                if n < 0 { if errno == EINTR { continue }; return false }
                offset += n
            }
            return true
        }
        ok = close(fd) == 0 && ok
        if ok { ok = renamex_np(tmp.path, destination.path, UInt32(RENAME_EXCL)) == 0 }
        if !ok { unlink(tmp.path) }
        return ok
    }

    /// The request ID a reply file is named for: `<id>.json` with a safe ID, else nil.
    public static func replyID(fileName name: String) -> String? {
        guard name.hasSuffix(".json") else { return nil }
        let id = String(name.dropLast(5))
        return isSafeID(id) ? id : nil
    }

    /// A reply the app writes: a small JSON object whose only key is `decision`, one of allow, deny or terminal.
    public static func isReply(_ data: Data) -> Bool {
        guard data.count <= 256,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object.count == 1, let decision = object["decision"] as? String else { return false }
        return ["allow", "deny", "terminal"].contains(decision)
    }

    /// Unlinks the replies (`<id>.json` regular files with a safe ID whose contents are a reply) in `dir` last
    /// modified more than `age` seconds before `now`: answers nobody picked up. Anything else is left alone.
    /// Returns how many were removed.
    @discardableResult
    public static func removeStale(in dir: URL, olderThan age: TimeInterval, now: Date = Date(),
                                   fileManager: FileManager = .default) -> Int {
        let cutoff = now.timeIntervalSince1970 - age
        return messages(in: dir, fileManager: fileManager).filter { file in
            guard replyID(fileName: file.lastPathComponent) != nil else { return false }
            var st = stat()
            guard lstat(file.path, &st) == 0, st.st_mode & S_IFMT == S_IFREG else { return false }
            let modified = TimeInterval(st.st_mtimespec.tv_sec) + TimeInterval(st.st_mtimespec.tv_nsec) / 1e9
            guard modified < cutoff, let data = read(file), isReply(data) else { return false }
            return remove(file)
        }.count
    }

    private static func lstatMode(_ url: URL) -> mode_t? {
        var st = stat()
        return lstat(url.path, &st) == 0 ? st.st_mode : nil
    }
}
