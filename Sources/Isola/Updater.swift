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
    }

    var lastCheck: Date? { controller.updater.lastUpdateCheckDate }

    func checkNow() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    // MARK: Gentle reminders

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        guard !state.userInitiated else { return }
        onUpdateFound?(update.displayVersionString)
        NSApp.activate()
    }
}
