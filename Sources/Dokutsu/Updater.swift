import AppKit
import Combine
import Sparkle

/// Automatic updates with Sparkle. The feed is appcast.xml on the repository's main branch; every update in it
/// is signed with the project's EdDSA key, and Sparkle refuses anything that isn't.
final class Updater: NSObject, ObservableObject, SPUStandardUserDriverDelegate {
    static let shared = Updater()

    private var controller: SPUStandardUpdaterController!
    @Published private(set) var canCheck = false
    @Published var automaticChecks = true {
        didSet { controller.updater.automaticallyChecksForUpdates = automaticChecks }
    }
    @Published var automaticDownloads = false {
        didSet { controller.updater.automaticallyDownloadsUpdates = automaticDownloads }
    }
    /// A scheduled check found an update: say so on the island, since Sparkle's window may be behind others.
    var onUpdateFound: ((String) -> Void)?

    private override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        automaticChecks = controller.updater.automaticallyChecksForUpdates
        automaticDownloads = controller.updater.automaticallyDownloadsUpdates
        controller.updater.publisher(for: \.canCheckForUpdates).receive(on: DispatchQueue.main).assign(to: &$canCheck)
        checkSoonAfterLaunch()
    }

    var lastCheck: Date? { controller.updater.lastUpdateCheckDate }

    func checkNow() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    /// From the island's "is ready" pop-up: bring the update window forward (a user-initiated check shows the
    /// update that was just found, with its release notes and Install button).
    func showUpdate() { checkNow() }

    /// Soon after launch, check if the last check was a while ago, so someone who rarely quits or restarts still
    /// hears about an update promptly, and a new install learns about one on its first day.
    private func checkSoonAfterLaunch() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, self.controller.updater.automaticallyChecksForUpdates, self.controller.updater.canCheckForUpdates else { return }
            let last = self.controller.updater.lastUpdateCheckDate ?? .distantPast
            if Date().timeIntervalSince(last) > 6 * 3600 { self.controller.updater.checkForUpdatesInBackground() }
        }
    }

    // MARK: Gentle reminders

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        guard !state.userInitiated else { return }
        onUpdateFound?(update.displayVersionString)
        NSApp.activate()
    }
}
