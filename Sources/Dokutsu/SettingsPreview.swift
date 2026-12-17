import AppKit
import NotchCore

/// While Settings is open, the real island is the preview: it stays open (or closed, for pop-ups) so every
/// change shows on the notch as you make it.
final class IslandPreview: ObservableObject {
    static let shared = IslandPreview()

    weak var model: IslandModel?
    /// What the island shows while Settings is open: the open island, or the closed one (pop-ups, collapsed look).
    @Published var open = true { didSet { apply() } }
    private(set) var active = false

    /// Settings opened (or the switch was turned on).
    func begin() {
        guard Settings.shared.keepIslandOpenInSettings else { return }
        active = true
        apply()
    }

    /// Settings closed (or the switch was turned off).
    func end() {
        guard active, let model else { active = false; return }
        active = false
        model.pinned = false
        // Your own pin outlasts Settings, even if the preview had closed the island for a pop-up page.
        if model.userPinned { model.expanded = true; return }
        model.expanded = false
        model.tab = .home
    }

    /// Settings went behind another app: let the island close so it doesn't cover your work.
    func pause() {
        guard active, let model else { return }
        model.pinned = false
        if model.userPinned { model.expanded = true; return }
        if model.expanded && !model.hovering { model.expanded = false; model.tab = .home }
    }

    /// Settings is in front again.
    func resume() { apply() }

    /// Each pane picks the view that best shows its settings.
    func follow(_ pane: SettingsPane) {
        open = pane.previewsOpenIsland
    }

    private func apply() {
        guard active, let model else { return }
        // Only the open island is held; when closed, hovering opens and closes it as usual.
        model.pinned = open
        model.tab = .home
        model.previewExpansion(open)
    }

    // MARK: Sample pop-ups

    enum Sample: String, CaseIterable {
        case volume, brightness, keyboardLight, capsLock, airPods, charger, charged, copied, download, network, focus
    }

    /// Shows a made-up example of a pop-up on the closed island.
    func show(_ sample: Sample) {
        guard let model else { return }
        if open { open = false }
        let activity: Activity = switch sample {
        case .volume: .volume(level: 0.5, muted: false)
        case .brightness: .brightness(level: 0.7)
        case .keyboardLight: .keyboardLight(level: 0.45)
        case .capsLock: .capsLock(true)
        case .airPods: .airPods(AirPodsInfo(name: "AirPods Pro", left: 80, right: 75, caseLevel: 60, single: nil, isHeadphones: false))
        case .charger: .charger(ChargerRules.message(for: ChargerState(onAC: true, percent: 64, charging: true, charged: false)))
        case .charged: .charger(ChargerRules.fullMessage(level: max(Settings.shared.fullChargeLevel, 80)))
        case .copied: .clipboard(ClipItem(content: .text("An example of something you copied"), date: Date(), sourceIcon: nil))
        case .download: .download(DownloadInfo(url: URL(fileURLWithPath: "/tmp/Example report.pdf")))
        case .network:
            .network(NetRules.change(from: NetState(online: true, medium: .wifi, vpn: false),
                                     to: NetState(online: true, medium: .wifi, vpn: true))!)
        case .focus: .focus(FocusState(active: true, name: "Work", symbol: "briefcase.fill"))
        }
        // Let the island finish closing before the pop-up arrives.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { model.show(activity, duration: 2.5) }
    }
}
