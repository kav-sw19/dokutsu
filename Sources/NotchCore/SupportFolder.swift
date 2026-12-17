import Foundation

/// ~/Library/Application Support/Dokutsu holds notchctl's inbox and replies. The app was called Isola before,
/// and NotchIsland before that, so an upgraded Mac may still have one of those folders.
public enum SupportFolder {
    public static let name = "Dokutsu"
    /// Older names, the most recent first. The first one found is moved to `name`.
    public static let legacyNames = ["Isola", "NotchIsland"]
    /// Left as a link to `name` so notchctl copies and scripts from before the rename still deliver.
    public static let compatibilityLinkName = "Isola"

    /// The folder inside `support` (~/Library/Application Support) after `migrate(in:)`.
    public static func url(in support: URL) -> URL {
        support.appendingPathComponent(name, isDirectory: true)
    }

    public static func inbox(in support: URL) -> URL {
        url(in: support).appendingPathComponent("inbox", isDirectory: true)
    }

    public static func replies(in support: URL) -> URL {
        url(in: support).appendingPathComponent("replies", isDirectory: true)
    }

    /// Moves the newest legacy folder to `name` if `name` doesn't exist yet, then links `compatibilityLinkName`
    /// to it when nothing is at that path. Never replaces anything, so it is safe to run on every launch and
    /// from every notchctl call, and it finishes the job on a later run if an earlier one was interrupted.
    @discardableResult
    public static func migrate(in support: URL, fileManager: FileManager = .default) -> URL {
        let target = url(in: support)
        if !entryExists(target, fileManager) {
            for legacy in legacyNames {
                let source = support.appendingPathComponent(legacy, isDirectory: true)
                guard isRealDirectory(source, fileManager) else { continue }
                if (try? fileManager.moveItem(at: source, to: target)) != nil { break }
            }
        }
        let link = support.appendingPathComponent(compatibilityLinkName, isDirectory: true)
        if isRealDirectory(target, fileManager), !entryExists(link, fileManager) {
            try? fileManager.createSymbolicLink(atPath: link.path, withDestinationPath: name)
        }
        return target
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
