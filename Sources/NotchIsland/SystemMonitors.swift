import AppKit
import AudioToolbox
import CoreAudio
import CoreBluetooth
import CoreMediaIO
import IOBluetooth

// Every monitor here is event-driven: no timers run while nothing changes.

// MARK: - Output volume (read/write; used by scroll-to-change-volume)

enum SystemVolume {
    private static var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)

    private static var defaultDevice: AudioObjectID {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return id
    }

    static var level: Float? {
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(defaultDevice, &volumeAddress, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)

    static var isMuted: Bool {
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(defaultDevice, &muteAddress, 0, nil, &size, &value) == noErr && value != 0
    }

    @discardableResult
    static func setMuted(_ muted: Bool) -> Bool {
        var value: UInt32 = muted ? 1 : 0
        let device = defaultDevice
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &muteAddress, &settable) == noErr, settable.boolValue else { return false }
        return AudioObjectSetPropertyData(device, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    /// Returns false when the output device has no settable volume (e.g. some HDMI outputs).
    @discardableResult
    static func set(_ level: Float) -> Bool {
        var value = Float32(min(max(level, 0), 1))
        let device = defaultDevice
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &volumeAddress, &settable) == noErr, settable.boolValue else { return false }
        return AudioObjectSetPropertyData(device, &volumeAddress, 0, nil, UInt32(MemoryLayout<Float32>.size), &value) == noErr
    }
}

/// Volume and mute changes on the default output device, from CoreAudio property listeners.
final class VolumeMonitor {
    var onChange: ((Float, Bool) -> Void)?
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var last: (Float, Bool)?
    private let queue = DispatchQueue.main
    private var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private lazy var deviceListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.attach() }
    private lazy var valueListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.read(notify: true) }

    func start() {
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, queue, deviceListener)
        attach()
    }

    private func attach() {
        if device != kAudioObjectUnknown {
            AudioObjectRemovePropertyListenerBlock(device, &volumeAddress, queue, valueListener)
            AudioObjectRemovePropertyListenerBlock(device, &muteAddress, queue, valueListener)
        }
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, 0, nil, &size, &id)
        device = id
        AudioObjectAddPropertyListenerBlock(device, &volumeAddress, queue, valueListener)
        AudioObjectAddPropertyListenerBlock(device, &muteAddress, queue, valueListener)
        read(notify: false) // switching device is not a volume change
    }

    private func read(notify: Bool) {
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        AudioObjectGetPropertyData(device, &volumeAddress, 0, nil, &size, &volume)
        var mute: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &size, &mute)
        let value = (volume, mute != 0)
        defer { last = value }
        if notify, let last, last == value { return }
        if notify { onChange?(value.0, value.1) }
    }
}

/// Caps Lock from the global flagsChanged event; no polling. macOS only delivers it once
/// NotchIsland is allowed under Privacy & Security → Accessibility.
final class CapsLockMonitor {
    var onChange: ((Bool) -> Void)?
    private var monitor: Any?
    private var on = NSEvent.modifierFlags.contains(.capsLock)

    var isTrusted: Bool { AXIsProcessTrusted() }

    func start() {
        guard monitor == nil else { return }
        NSLog("NotchIsland: Caps Lock monitor, accessibility trusted = \(AXIsProcessTrusted())")
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self else { return }
            let now = event.modifierFlags.contains(.capsLock)
            if now != self.on { self.on = now; self.onChange?(now) }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

// MARK: - Brightness (private DisplayServices change notification)

final class BrightnessMonitor {
    /// (previous level, new level). Fires for every change, automatic ones included; callers filter.
    var onChange: ((Float, Float) -> Void)?
    private var last: Float?
    private typealias RegisterFn = @convention(c) (CGDirectDisplayID, UnsafeRawPointer?, CFNotificationCallback) -> Int32
    private typealias UnregisterFn = @convention(c) (CGDirectDisplayID, UnsafeRawPointer?) -> Int32
    private var display: CGDirectDisplayID?
    private var unregister: UnregisterFn?

    func start() {
        guard display == nil,
              let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let sym = dlsym(handle, "DisplayServicesRegisterForBrightnessChangeNotifications"),
              let id = Self.builtInDisplay() else { return }
        let register = unsafeBitCast(sym, to: RegisterFn.self)
        if let un = dlsym(handle, "DisplayServicesUnregisterForBrightnessChangeNotifications") { unregister = unsafeBitCast(un, to: UnregisterFn.self) }
        last = DisplayBrightness.level
        let observer = Unmanaged.passUnretained(self).toOpaque()
        let rc = register(id, observer) { _, observer, _, _, info in
            guard let observer, let info = info as? [String: Any] else { return }
            let monitor = Unmanaged<BrightnessMonitor>.fromOpaque(observer).takeUnretainedValue()
            let value = (info["value"] as? NSNumber)?.floatValue ?? Float(info["value"] as? String ?? "") ?? 0
            DispatchQueue.main.async {
                let previous = monitor.last ?? value
                monitor.last = value
                monitor.onChange?(previous, value)
            }
        }
        if rc == 0 { display = id }
    }

    func stop() {
        guard let display else { return }
        _ = unregister?(display, Unmanaged.passUnretained(self).toOpaque())
        self.display = nil
    }

    private static func builtInDisplay() -> CGDirectDisplayID? {
        for screen in NSScreen.screens {
            if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
               CGDisplayIsBuiltin(id) != 0 { return id }
        }
        return nil
    }
}

// MARK: - AirPods (IOBluetooth connect notifications + private battery properties)

struct AirPodsInfo: Equatable {
    var name: String
    var left: Int?
    var right: Int?
    var caseLevel: Int?
    var single: Int?
    var isHeadphones: Bool
}

final class AirPodsMonitor: NSObject, CBCentralManagerDelegate {
    var onConnect: ((AirPodsInfo) -> Void)?
    private var notification: IOBluetoothUserNotification?
    private var central: CBCentralManager?

    /// IOBluetooth blocks the calling thread until Bluetooth permission is decided, so only register once it is granted.
    func start() {
        switch CBManager.authorization {
        case .allowedAlways: register()
        case .notDetermined: central = CBCentralManager(delegate: self, queue: DispatchQueue.global(qos: .utility))
        default: NSLog("NotchIsland: Bluetooth permission denied; AirPods HUD off")
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard CBManager.authorization == .allowedAlways else { return }
        DispatchQueue.main.async { [weak self] in
            self?.register()
            self?.central = nil
        }
    }

    private func register() {
        guard notification == nil else { return }
        notification = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
    }

    @objc private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        guard device.deviceClassMajor == 0x04 else { return } // audio devices only
        // Battery values arrive shortly after the connection.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.onConnect?(Self.info(for: device))
        }
    }

    private static func info(for device: IOBluetoothDevice) -> AirPodsInfo {
        func level(_ key: String) -> Int? {
            guard device.responds(to: NSSelectorFromString(key)),
                  let n = device.value(forKey: key) as? NSNumber, n.intValue > 0 else { return nil }
            return n.intValue
        }
        let name = device.name ?? "Headphones"
        return AirPodsInfo(name: name,
                           left: level("batteryPercentLeft"), right: level("batteryPercentRight"),
                           caseLevel: level("batteryPercentCase"), single: level("batteryPercentSingle"),
                           isHeadphones: name.localizedCaseInsensitiveContains("max") || device.deviceClassMinor == 0x06)
    }
}

// MARK: - Focus (DoNotDisturb database, watched for writes)

struct FocusState: Equatable {
    var active: Bool
    var name: String
    var symbol: String
}

final class FocusMonitor: ObservableObject {
    var onChange: ((FocusState) -> Void)?
    @Published private(set) var state: FocusState?
    private var source: DispatchSourceFileSystemObject?
    private var debounce: DispatchWorkItem?
    private let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB")

    /// Needs Full Disk Access; without it the Focus HUD stays off.
    func start() {
        guard source == nil, (try? Data(contentsOf: dir.appendingPathComponent("Assertions.json"))) != nil else {
            NSLog("NotchIsland: Focus files not readable; grant Full Disk Access to enable the Focus HUD")
            return
        }
        read(notify: false)
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        src.setEventHandler { [weak self] in
            // The file is rewritten in several steps; read once it settles.
            self?.debounce?.cancel()
            let work = DispatchWorkItem { self?.read(notify: true) }
            self?.debounce = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    private func read(notify: Bool) {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("Assertions.json")),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let records = (json["data"] as? [[String: Any]])?.first?["storeAssertionRecords"] as? [[String: Any]] ?? []
        let modeID = (records.first?["assertionDetails"] as? [String: Any])?["assertionDetailsModeIdentifier"] as? String
        var name = "Focus", symbol = "moon.fill"
        if let modeID, let mode = Self.mode(id: modeID, dir: dir) { name = mode.name; symbol = mode.symbol }
        let newState = FocusState(active: !records.isEmpty, name: name, symbol: symbol)
        let previous = state
        state = newState
        if notify, let previous, previous != newState { onChange?(newState) }
    }

    private static func mode(id: String, dir: URL) -> (name: String, symbol: String)? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("ModeConfigurations.json")),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let configs = (json["data"] as? [[String: Any]])?.first?["modeConfigurations"] as? [String: Any],
              let mode = (configs[id] as? [String: Any])?["mode"] as? [String: Any] else { return nil }
        return (mode["name"] as? String ?? "Focus", mode["symbolImageName"] as? String ?? "moon.fill")
    }
}

// MARK: - Mic and camera in use (CoreAudio / CoreMediaIO property listeners)

final class PrivacyMonitor: ObservableObject {
    @Published private(set) var micInUse = false
    @Published private(set) var cameraInUse = false
    private var audioDevices: [AudioObjectID] = []
    private var cameras: [CMIOObjectID] = []
    private let queue = DispatchQueue.main

    private lazy var audioChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.refresh() }
    private lazy var audioListChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.attach() }
    private lazy var cameraChanged: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in self?.refresh() }
    private lazy var cameraListChanged: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in self?.attach() }

    private var audioRunning = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                                                          mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private var audioDevicesAddr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private var cameraRunning = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                                          mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                                                          mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
    private var cameraDevicesAddr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                                              mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                              mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))

    func start() {
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &audioDevicesAddr, queue, audioListChanged)
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &cameraDevicesAddr, queue, cameraListChanged)
        attach()
    }

    private func attach() {
        for id in audioDevices { AudioObjectRemovePropertyListenerBlock(id, &audioRunning, queue, audioChanged) }
        for id in cameras { CMIOObjectRemovePropertyListenerBlock(id, &cameraRunning, queue, cameraChanged) }
        audioDevices = Self.inputDevices()
        cameras = Self.cameraDevices(&cameraDevicesAddr)
        for id in audioDevices { AudioObjectAddPropertyListenerBlock(id, &audioRunning, queue, audioChanged) }
        for id in cameras { CMIOObjectAddPropertyListenerBlock(id, &cameraRunning, queue, cameraChanged) }
        refresh()
    }

    private func refresh() {
        let mic = audioDevices.contains { id in
            var value: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(id, &audioRunning, 0, nil, &size, &value) == noErr && value != 0
        }
        let cam = cameras.contains { id in
            var value: UInt32 = 0
            var used: UInt32 = 0
            return CMIOObjectGetPropertyData(id, &cameraRunning, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &value) == noErr && value != 0
        }
        if mic != micInUse { micInUse = mic }
        if cam != cameraInUse { cameraInUse = cam }
    }

    private static func inputDevices() -> [AudioObjectID] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter { id in
            var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
            var streamSize: UInt32 = 0
            return AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamSize) == noErr && streamSize > 0
        }
    }

    private static func cameraDevices(_ addr: inout CMIOObjectPropertyAddress) -> [CMIOObjectID] {
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, size, &used, &ids) == noErr else { return [] }
        return ids
    }
}
