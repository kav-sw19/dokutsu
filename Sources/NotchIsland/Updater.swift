import Combine
import Sparkle

/// Automatic updates with Sparkle. The feed is appcast.xml on the repository's main branch; every update in it
/// is signed with the project's EdDSA key, and Sparkle refuses anything that isn't.
final class Updater: ObservableObject {
    static let shared = Updater()

    private let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    @Published private(set) var canCheck = false
    @Published var automaticChecks: Bool {
        didSet { controller.updater.automaticallyChecksForUpdates = automaticChecks }
    }
    @Published var automaticDownloads: Bool {
        didSet { controller.updater.automaticallyDownloadsUpdates = automaticDownloads }
    }

    private init() {
        automaticChecks = controller.updater.automaticallyChecksForUpdates
        automaticDownloads = controller.updater.automaticallyDownloadsUpdates
        controller.updater.publisher(for: \.canCheckForUpdates).receive(on: DispatchQueue.main).assign(to: &$canCheck)
    }

    var lastCheck: Date? { controller.updater.lastUpdateCheckDate }

    func checkNow() { controller.checkForUpdates(nil) }
}
