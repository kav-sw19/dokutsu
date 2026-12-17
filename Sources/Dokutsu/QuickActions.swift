import AppKit
import CoreAudio
import IOKit.pwr_mgt

struct AudioDevice: Identifiable, Hashable {
    let id: AudioObjectID
    let name: String
}

/// Keep Awake, system-wide mic mute, the colour picker and the audio output switch.
/// Nothing here runs in the background: Keep Awake holds one power assertion and one end-time timer.
final class QuickActions: ObservableObject {
    @Published private(set) var awakeUntil: Date?
    @Published private(set) var micMuted = false
    @Published private(set) var outputs: [AudioDevice] = []
    @Published private(set) var currentOutput: AudioObjectID = 0
    var onMicChange: ((Bool) -> Void)?
    var onColorPicked: ((String) -> Void)?

    private var assertion: IOPMAssertionID = 0
    private var endTimer: Timer?

    var isAwake: Bool { awakeUntil != nil }

    // MARK: Keep Awake

    /// "47m", "1h 20m": time left on a timed Keep Awake session.
    static func shortRemaining(_ until: Date, now: Date = Date()) -> String {
        let minutes = max(1, Int((until.timeIntervalSince(now) / 60).rounded(.up)))
        return minutes < 60 ? "\(minutes)m" : minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m"
    }

    /// Where Keep Awake is remembered across quits, restarts and updates: the end time in seconds since
    /// 1970, or 0 for "until I turn it off". Absent when it's off.
    private static let savedKey = "keepAwakeUntil"

    /// Keeps the display and Mac awake for `duration` seconds, or until turned off when nil.
    func keepAwake(for duration: TimeInterval?) {
        releaseAssertion()
        let reason = "Dōkutsu Keep Awake" as CFString
        guard IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString,
                                          IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &assertion) == kIOReturnSuccess else { return }
        awakeUntil = duration.map { Date().addingTimeInterval($0) } ?? .distantFuture
        UserDefaults.standard.set(duration == nil ? 0 : awakeUntil!.timeIntervalSince1970, forKey: Self.savedKey)
        if let duration {
            endTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in self?.stopAwake() }
        }
    }

    /// Turned off by you (or a timed session ended): forget it, so it doesn't come back at the next launch.
    func stopAwake() {
        releaseAssertion()
        UserDefaults.standard.removeObject(forKey: Self.savedKey)
    }

    /// Dōkutsu is quitting (or updating): let go of the assertion but remember the session.
    func suspendAwakeForQuit() { releaseAssertion() }

    /// At launch: pick up a session that was running when Dōkutsu last quit (a timed one with its time left),
    /// or start one if "Keep the Mac awake from launch" is on.
    func restoreAwake(alwaysOnLaunch: Bool) {
        if let saved = UserDefaults.standard.object(forKey: Self.savedKey) as? Double {
            if saved == 0 { keepAwake(for: nil); return }
            let left = saved - Date().timeIntervalSince1970
            if left > 5 { keepAwake(for: left); return }
            UserDefaults.standard.removeObject(forKey: Self.savedKey)
        }
        if alwaysOnLaunch { keepAwake(for: nil) }
    }

    private func releaseAssertion() {
        endTimer?.invalidate()
        endTimer = nil
        if assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0 }
        awakeUntil = nil
    }

    func toggleAwake() { isAwake ? stopAwake() : keepAwake(for: nil) }

    // MARK: Mic mute

    private static func defaultDevice(_ selector: AudioObjectPropertySelector) -> AudioObjectID {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return id
    }

    private static var inputMute = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)

    func refreshMic() {
        let device = Self.defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let muted = AudioObjectGetPropertyData(device, &Self.inputMute, 0, nil, &size, &value) == noErr && value != 0
        if muted != micMuted { micMuted = muted }
    }

    /// Mutes the default input device itself, so every meeting app goes quiet at once.
    func toggleMic() {
        let device = Self.defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &Self.inputMute, &settable) == noErr, settable.boolValue else {
            NSLog("Dokutsu: the current microphone can't be muted by software")
            return
        }
        var value: UInt32 = micMuted ? 0 : 1
        guard AudioObjectSetPropertyData(device, &Self.inputMute, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr else { return }
        micMuted = value == 1
        onMicChange?(micMuted)
    }

    // MARK: Colour picker

    func pickColor() {
        NSColorSampler().show { [weak self] color in
            guard let color = color?.usingColorSpace(.sRGB) else { return }
            let hex = String(format: "#%02X%02X%02X", Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255))
            // Copying is done by the clipboard monitor so the clip is labelled as the colour picker's.
            self?.onColorPicked?(hex)
        }
    }

    // MARK: Audio output

    func refreshOutputs() {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return }
        outputs = ids.compactMap { id in
            var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamSize) == noErr, streamSize > 0 else { return nil }
            var nameAddr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(id, &nameAddr, 0, nil, &nameSize, &name) == noErr, let cf = name?.takeRetainedValue() else { return nil }
            return AudioDevice(id: id, name: cf as String)
        }
        currentOutput = Self.defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
    }

    /// Makes `device` the output for sound and for system alerts.
    func setOutput(_ device: AudioDevice) {
        var id = device.id
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultSystemOutputDevice] {
            var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &id)
        }
        currentOutput = device.id
    }
}
