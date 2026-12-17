import Foundation
import NotchCore
import ServiceManagement

/// Dōkutsu was called Isola, and NotchIsland (bundle com.kav.notchisland) before that. Isola kept the bundle
/// identifier com.kav.isola, so its settings carry over as they are. On launch, rename an updated app folder,
/// move the support folder (notchctl's inbox), and on the first launch after NotchIsland bring over its
/// settings, pins, notes and Shelf. Runs before anything reads the settings. macOS permissions belong to
/// NotchIsland and are asked for again.
enum Migration {
    private static let oldDomain = "com.kav.notchisland" as CFString
    private static let doneKey = "migratedFromNotchIsland"
    /// Set before a renamed app relaunches when it was a login item, so the new copy registers itself again.
    private static let reregisterLoginItemKey = "reregisterLoginItemAfterRename"
    /// Launches that tried and failed to re-register; after `reregisterLoginItemMaxAttempts` it gives up.
    private static let reregisterLoginItemAttemptsKey = "reregisterLoginItemAttempts"
    private static let reregisterLoginItemMaxAttempts = 3

    static func run() {
        renameOldBundle()
        reregisterLoginItem()
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        SupportFolder.migrate(in: support)

        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        defer { defaults.set(true, forKey: doneKey) }

        // Only if this is a fresh install: never overwrite settings made since.
        let mine = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        if mine.isEmpty,
           let keys = CFPreferencesCopyKeyList(oldDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String],
           let old = CFPreferencesCopyMultiple(keys as CFArray, oldDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String: Any] {
            // Not window positions, and not "already asked for permission" flags: macOS permissions belong to
            // the old app, so Dōkutsu has to ask for them itself.
            for (key, value) in old where !key.hasPrefix("NSWindow Frame") && !key.hasPrefix("asked") {
                defaults.set(value, forKey: key)
            }
        }
    }

    /// An update installed over the old app keeps its folder name (Isola.app or NotchIsland.app). Rename it to
    /// Dokutsu.app, link the old name to it, and start again from there.
    private static func renameOldBundle() {
        let current = Bundle.main.bundleURL
        guard let target = BundleRename.target(for: current) else { return }
        let wasLoginItem = SMAppService.mainApp.status == .enabled
        guard BundleRename.move(current, to: target) else { return }
        if wasLoginItem {
            UserDefaults.standard.set(true, forKey: reregisterLoginItemKey)
            UserDefaults.standard.removeObject(forKey: reregisterLoginItemAttemptsKey)
            UserDefaults.standard.synchronize() // exit(0) follows straight away
        }
        // The running copy keeps working from its open files; open the renamed one and quit this once the
        // helper that opens it has started.
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", target.path]
        do {
            try relaunch.run()
        } catch {
            // Nothing would open the renamed copy, so keep running from the moved bundle instead of quitting.
            NSLog("Dokutsu: could not relaunch \(target.path) after the rename: \(error)")
            return
        }
        exit(0)
    }

    /// The login item was registered for the old path. The link there still opens the app, but registering
    /// from the new path makes System Settings and later launches point at Dokutsu.app.
    private static func reregisterLoginItem() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: reregisterLoginItemKey) else { return }
        let attempts = defaults.integer(forKey: reregisterLoginItemAttemptsKey) + 1
        let registered: Bool
        do {
            try SMAppService.mainApp.register()
            registered = true
        } catch {
            let status = SMAppService.mainApp.status
            registered = status == .enabled || status == .requiresApproval
            if !registered {
                NSLog("Dokutsu: re-registering launch at login after the rename failed (attempt \(attempts) of \(reregisterLoginItemMaxAttempts)): \(error)")
            }
        }
        if registered || attempts >= reregisterLoginItemMaxAttempts {
            defaults.removeObject(forKey: reregisterLoginItemKey)
            defaults.removeObject(forKey: reregisterLoginItemAttemptsKey)
        } else {
            defaults.set(attempts, forKey: reregisterLoginItemAttemptsKey)
        }
    }
}
