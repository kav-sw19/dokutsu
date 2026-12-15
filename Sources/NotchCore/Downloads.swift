import Foundation

public enum DownloadFilter {
    /// Extensions browsers and download tools use while a file is still arriving.
    static let partialExtensions: Set<String> = [
        "crdownload", "download", "part", "partial", "tmp", "opdownload", "filepart", "aria2", "!ut", "unconfirmed",
    ]

    /// True when a new entry in ~/Downloads looks like a finished download worth announcing.
    public static func isFinished(name: String) -> Bool {
        if name.isEmpty || name.hasPrefix(".") || name.hasPrefix("~$") { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        if partialExtensions.contains(ext) { return false }
        if name.hasPrefix("Unconfirmed ") { return false } // Chrome's placeholder before the real name
        if name == "Icon\r" { return false }
        return true
    }
}

public enum RecentDownloads {
    /// The newest finished downloads from the last `window` seconds, newest first.
    public static func pick(_ entries: [(name: String, created: Date)], now: Date = Date(),
                            window: TimeInterval = 24 * 3600, limit: Int = 3) -> [String] {
        entries
            .filter { DownloadFilter.isFinished(name: $0.name) && now.timeIntervalSince($0.created) <= window }
            .sorted { $0.created > $1.created }
            .prefix(limit)
            .map(\.name)
    }
}
