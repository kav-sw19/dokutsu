import Foundation

/// Sparkle installs an update over the running app, so the folder keeps the old name (Isola.app, or
/// NotchIsland.app before that). Renaming it to Dokutsu.app lets Finder, Spotlight and Launchpad show the new
/// name; a link at the old path keeps Claude Code hooks, ~/.local/bin/notchctl links and scripts working.
public enum BundleRename {
    public static let name = "Dokutsu.app"
    public static let legacyNames = ["Isola.app", "NotchIsland.app"]

    /// Where `bundle` should move to, or nil when it already has the new name, is itself a link, Dokutsu.app
    /// already exists beside it, or its folder can't be written.
    public static func target(for bundle: URL, fileManager: FileManager = .default) -> URL? {
        guard legacyNames.contains(bundle.lastPathComponent),
              SupportFolder.isRealDirectory(bundle, fileManager) else { return nil }
        let folder = bundle.deletingLastPathComponent()
        let target = folder.appendingPathComponent(name, isDirectory: true)
        guard !SupportFolder.entryExists(target, fileManager), fileManager.isWritableFile(atPath: folder.path) else { return nil }
        return target
    }

    /// Moves `bundle` to `target` and leaves a relative link at the old path. Returns false if the move failed
    /// (nothing changed then). A failed link leaves the app moved, which still works from its new path.
    @discardableResult
    public static func move(_ bundle: URL, to target: URL, fileManager: FileManager = .default) -> Bool {
        guard (try? fileManager.moveItem(at: bundle, to: target)) != nil else { return false }
        if !SupportFolder.entryExists(bundle, fileManager) {
            try? fileManager.createSymbolicLink(atPath: bundle.path, withDestinationPath: target.lastPathComponent)
        }
        return true
    }
}
