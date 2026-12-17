import Foundation

/// The folders `SupportFolder.migrate(in:)` settled on. Every URL is a real directory (not a symlink) directly
/// inside ~/Library/Application Support.
public struct SupportRoots: Equatable {
    /// Where notchctl delivers and waits for replies, and where the app reads.
    public var active: URL
    /// Older folders that pre-rename notchctl copies may still write to: the app reads their inboxes too and
    /// writes approval answers into their replies folders.
    public var legacy: [URL]

    public init(active: URL, legacy: [URL] = []) {
        self.active = active
        self.legacy = legacy
    }

    public var all: [URL] { [active] + legacy }
}

/// ~/Library/Application Support/Dokutsu holds notchctl's inbox and replies. The app was called Isola before,
/// and NotchIsland before that, so an upgraded Mac may still have one of those folders.
public enum SupportFolder {
    public static let name = "Dokutsu"
    /// Older names, the most recent first. The first one that is a real directory is moved to `name`.
    public static let legacyNames = ["Isola", "NotchIsland"]
    /// Left as a link to `name` so notchctl copies and scripts from before the rename still deliver. When it
    /// is a real directory next to a real `name`, it is read as a legacy root.
    public static let compatibilityLinkName = "Isola"

    /// Decides the folder the app and notchctl use, moving or creating it where that is safe:
    /// - `name` is a real directory: it is active, and a real `compatibilityLinkName` directory beside it is a
    ///   legacy root (an old notchctl recreated it, or both existed before).
    /// - Nothing is at `name`: the newest real legacy directory is moved there and `name` is active. If that
    ///   move fails, the legacy directory stays active and `name` is not created. With no legacy directory,
    ///   `name` is created.
    /// - Something other than a real directory is at `name` (a symlink, a file): it is left alone and never
    ///   followed; the newest real legacy directory is active instead, if there is one.
    /// Returns nil when no real directory can be used, including when `support` itself is not a real directory
    /// (it is created if missing). Links `compatibilityLinkName` to `name` when nothing is
    /// at that path. Never replaces or deletes anything, so it is safe to run on every launch and from every
    /// notchctl call, and it finishes the job on a later run if an earlier one was interrupted.
    @discardableResult
    public static func migrate(in support: URL, fileManager: FileManager = .default) -> SupportRoots? {
        if !entryExists(support, fileManager) {
            try? fileManager.createDirectory(at: support, withIntermediateDirectories: true)
        }
        guard isRealDirectory(support, fileManager) else { return nil }
        let target = support.appendingPathComponent(name, isDirectory: true)
        let newestLegacy = legacyNames.lazy
            .map { support.appendingPathComponent($0, isDirectory: true) }
            .first { isRealDirectory($0, fileManager) }

        let active: URL
        if isRealDirectory(target, fileManager) {
            active = target
        } else if entryExists(target, fileManager) {
            guard let newestLegacy else { return nil }
            return SupportRoots(active: newestLegacy)
        } else if let newestLegacy {
            try? fileManager.moveItem(at: newestLegacy, to: target)
            // Check the result rather than the move: if the app and notchctl migrate at the same moment, the
            // other process may have made the move, which still leaves a real Dokutsu folder.
            if isRealDirectory(target, fileManager) {
                active = target
            } else if isRealDirectory(newestLegacy, fileManager) {
                return SupportRoots(active: newestLegacy)
            } else {
                return nil
            }
        } else {
            try? fileManager.createDirectory(at: target, withIntermediateDirectories: true)
            guard isRealDirectory(target, fileManager) else { return nil }
            active = target
        }

        let link = support.appendingPathComponent(compatibilityLinkName, isDirectory: true)
        if !entryExists(link, fileManager) {
            try? fileManager.createSymbolicLink(atPath: link.path, withDestinationPath: name)
        }
        let legacy = isRealDirectory(link, fileManager) ? [link] : []
        return SupportRoots(active: active, legacy: legacy)
    }

    /// `root`'s inbox, created if missing. Nil if `root`, its parent or the inbox is anything but a real directory.
    public static func inbox(of root: URL, fileManager: FileManager = .default) -> URL? {
        realSubdirectory("inbox", of: root, fileManager)
    }

    /// `root`'s replies folder, created if missing. Nil if `root`, its parent or the folder is anything but a real
    /// directory.
    public static func replies(of root: URL, fileManager: FileManager = .default) -> URL? {
        realSubdirectory("replies", of: root, fileManager)
    }

    /// `pinned` while it and its parent are still real directories, else the folder `migrate(in:)` settles on
    /// now (another notchctl run may have moved a legacy folder away mid-wait). Nil when no folder is usable.
    public static func resolve(pinned: URL?, in support: URL, fileManager: FileManager = .default) -> URL? {
        if let pinned, isRealDirectory(pinned.deletingLastPathComponent(), fileManager), isRealDirectory(pinned, fileManager) {
            return pinned
        }
        return migrate(in: support, fileManager: fileManager)?.active
    }

    private static func realSubdirectory(_ component: String, of root: URL, _ fileManager: FileManager) -> URL? {
        // The parent (Application Support) is checked every time too, not only when migrating.
        guard isRealDirectory(root.deletingLastPathComponent(), fileManager), isRealDirectory(root, fileManager) else { return nil }
        let dir = root.appendingPathComponent(component, isDirectory: true)
        if !entryExists(dir, fileManager) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: false)
        }
        return isRealDirectory(dir, fileManager) ? dir : nil
    }

    /// Something is at `url`, including a symlink whose destination is missing.
    static func entryExists(_ url: URL, _ fileManager: FileManager) -> Bool {
        (try? fileManager.attributesOfItem(atPath: url.path)) != nil
    }

    /// A directory itself, not a symlink to one.
    static func isRealDirectory(_ url: URL, _ fileManager: FileManager) -> Bool {
        (try? fileManager.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType == .typeDirectory
    }
}

/// Which directory a path names (device and inode), to notice when a watched folder was replaced or moved.
public struct DirectoryIdentity: Equatable {
    public var device: dev_t
    public var inode: ino_t

    /// The real directory at `url` (lstat, so not a symlink to one).
    public init?(path url: URL) {
        var st = stat()
        guard lstat(url.path, &st) == 0, st.st_mode & S_IFMT == S_IFDIR else { return nil }
        device = st.st_dev
        inode = st.st_ino
    }

    /// The directory open at `fd`.
    public init?(fileDescriptor fd: Int32) {
        var st = stat()
        guard fstat(fd, &st) == 0, st.st_mode & S_IFMT == S_IFDIR else { return nil }
        device = st.st_dev
        inode = st.st_ino
    }
}
