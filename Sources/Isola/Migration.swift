import Foundation

/// The app used to be called NotchIsland (bundle com.kav.notchisland). On the first launch as Isola, bring
/// over its settings, pins, notes and Shelf, and its support folder (notchctl's inbox), so nothing is lost.
/// Runs before anything reads the settings. macOS permissions belong to the old app and are asked for again.
enum Migration {
    private static let oldDomain = "com.kav.notchisland" as CFString
    private static let doneKey = "migratedFromNotchIsland"

    static func run() {
        renameOldBundle()
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        defer { defaults.set(true, forKey: doneKey) }

        // Only if this is a fresh Isola: never overwrite settings made in Isola itself.
        let mine = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        if mine.isEmpty,
           let keys = CFPreferencesCopyKeyList(oldDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String],
           let old = CFPreferencesCopyMultiple(keys as CFArray, oldDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String: Any] {
            // Not window positions, and not "already asked for permission" flags: macOS permissions belong to
            // the old app, so Isola has to ask for them itself.
            for (key, value) in old where !key.hasPrefix("NSWindow Frame") && !key.hasPrefix("asked") {
                defaults.set(value, forKey: key)
            }
        }

        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let from = support.appendingPathComponent("NotchIsland", isDirectory: true)
        let to = support.appendingPathComponent("Isola", isDirectory: true)
        if FileManager.default.fileExists(atPath: from.path), !FileManager.default.fileExists(atPath: to.path) {
            try? FileManager.default.moveItem(at: from, to: to)
        }
    }

    /// An update installed over the old app keeps its folder name (NotchIsland.app). Rename it to Isola.app and
    /// start again from there, so Finder, Spotlight and Launchpad show the new name.
    private static func renameOldBundle() {
        let current = Bundle.main.bundleURL
        guard current.lastPathComponent == "NotchIsland.app" else { return }
        let target = current.deletingLastPathComponent().appendingPathComponent("Isola.app")
        let fm = FileManager.default
        guard !fm.fileExists(atPath: target.path), fm.isWritableFile(atPath: current.deletingLastPathComponent().path),
              (try? fm.moveItem(at: current, to: target)) != nil else { return }
        // The running copy keeps working from its open files; open the renamed one and quit this.
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", target.path]
        try? relaunch.run()
        exit(0)
    }
}
