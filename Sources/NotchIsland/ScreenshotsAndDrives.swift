import AppKit
import DiskArbitration
import NotchCore

// MARK: - Screenshots

struct ScreenshotInfo: Equatable {
    var url: URL
    var thumbnail: NSImage?
    static func == (a: ScreenshotInfo, b: ScreenshotInfo) -> Bool { a.url == b.url }
}

/// Announces new screenshots, ready to drag. Watches the screenshot folder for writes on a private queue
/// (the Desktop is privacy-protected, so the first access waits for a permission prompt off the main thread).
final class ScreenshotMonitor {
    var onScreenshot: ((ScreenshotInfo) -> Void)?
    private let queue = DispatchQueue(label: "notchisland.screenshots", qos: .utility)
    private var source: DispatchSourceFileSystemObject?
    private var known: Set<String> = []
    private var dir: URL?
    private var scanWork: DispatchWorkItem?

    func start() {
        queue.async { [self] in
            guard source == nil else { return }
            let setting = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
            let folder = ScreenshotFilter.folder(setting: setting, home: FileManager.default.homeDirectoryForCurrentUser)
            dir = folder
            known = Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            let fd = open(folder.path, O_EVTONLY)
            guard fd >= 0 else { NSLog("NotchIsland: cannot watch the screenshot folder"); return }
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: queue)
            src.setEventHandler { [weak self] in self?.scheduleScan() }
            src.setCancelHandler { close(fd) }
            src.resume()
            source = src
        }
    }

    func stop() { queue.async { [self] in source?.cancel(); source = nil } }

    private func scheduleScan() {
        scanWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.scan() }
        scanWork = work
        queue.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func scan() {
        guard let dir else { return }
        let current = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
        let new = current.subtracting(known)
        known = current
        for name in new {
            let url = dir.appendingPathComponent(name)
            guard Self.isScreenshot(url) else { continue }
            let thumb = Self.thumbnail(url)
            DispatchQueue.main.async { self.onScreenshot?(ScreenshotInfo(url: url, thumbnail: thumb)) }
        }
    }

    /// macOS marks screenshots with kMDItemIsScreenCapture, whatever the language; the name is the fallback.
    private static func isScreenshot(_ url: URL) -> Bool {
        let size = getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0)
        return size > 0 || ScreenshotFilter.looksLikeScreenshot(name: url.lastPathComponent)
    }

    private static func thumbnail(_ url: URL) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                       kCGImageSourceThumbnailMaxPixelSize: 160] as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

// MARK: - External drives

struct DriveInfo: Identifiable, Equatable {
    var url: URL
    var name: String
    var id: URL { url }
}

/// External drives (USB sticks, SD cards, external disks), from mount notifications. Disk images are left out.
final class DriveMonitor: ObservableObject {
    @Published private(set) var drives: [DriveInfo] = []
    var onMount: ((DriveInfo) -> Void)?
    var onEjected: ((String, Bool) -> Void)?
    private var observers: [Any] = []
    private let session = DASessionCreate(kCFAllocatorDefault)

    func start() {
        guard observers.isEmpty else { return }
        let nc = NSWorkspace.shared.notificationCenter
        observers.append(nc.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL, let drive = self.drive(at: url) else { return }
            self.refresh()
            self.onMount?(drive)
        })
        observers.append(nc.addObserver(forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main) { [weak self] _ in self?.refresh() })
        refresh()
    }

    func stop() {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers.removeAll()
        drives = []
    }

    func refresh() {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        drives = urls.compactMap(drive(at:))
    }

    /// Unmount and eject off the main thread (it can take a few seconds), then say whether it's safe to remove.
    func eject(_ drive: DriveInfo) {
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = (try? NSWorkspace.shared.unmountAndEjectDevice(at: drive.url)) != nil
            DispatchQueue.main.async {
                self.refresh()
                self.onEjected?(drive.name, ok)
            }
        }
    }

    private func drive(at url: URL) -> DriveInfo? {
        guard let v = try? url.resourceValues(forKeys: [.volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeNameKey]),
              v.volumeIsInternal != true, v.volumeIsEjectable == true || v.volumeIsRemovable == true else { return nil }
        if let session, let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL),
           let desc = DADiskCopyDescription(disk) as? [String: Any] {
            let model = (desc[kDADiskDescriptionDeviceModelKey as String] as? String) ?? ""
            let proto = (desc[kDADiskDescriptionDeviceProtocolKey as String] as? String) ?? ""
            if model.contains("Disk Image") || proto == "Virtual Interface" { return nil }
        }
        return DriveInfo(url: url, name: v.volumeName ?? url.lastPathComponent)
    }
}

// MARK: - Bluetooth device batteries

import IOBluetooth
import IOKit

struct DeviceBattery: Identifiable, Equatable {
    var name: String
    var percent: Int
    var id: String { name }

    var symbol: String {
        let n = name.lowercased()
        if n.contains("keyboard") { return "keyboard" }
        if n.contains("mouse") { return "magicmouse" }
        if n.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpods.pro" }
        if n.contains("airpods") { return "airpods" }
        return "headphones"
    }
}

/// Magic Keyboard/Mouse/Trackpad (IORegistry) and connected Bluetooth headphones. Read when the Home tab opens.
final class DeviceBatteries: ObservableObject {
    @Published private(set) var devices: [DeviceBattery] = []

    func refresh() {
        DispatchQueue.global(qos: .utility).async {
            var found = Self.hidDevices()
            for d in Self.bluetoothAudio() where !found.contains(where: { $0.name == d.name }) { found.append(d) }
            DispatchQueue.main.async { if found != self.devices { self.devices = found } }
        }
    }

    private static func hidDevices() -> [DeviceBattery] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var result: [DeviceBattery] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let name = IORegistryEntryCreateCFProperty(service, "Product" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            let percent = IORegistryEntryCreateCFProperty(service, "BatteryPercent" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
            if let name, let percent, percent > 0 { result.append(DeviceBattery(name: name, percent: percent)) }
        }
        return result
    }

    private static func bluetoothAudio() -> [DeviceBattery] {
        guard CBManagerAuthorizationAllowed() else { return [] }
        let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return devices.compactMap { d in
            guard d.isConnected(), d.deviceClassMajor == 0x04 else { return nil }
            func level(_ key: String) -> Int? {
                guard d.responds(to: NSSelectorFromString(key)), let n = d.value(forKey: key) as? NSNumber, n.intValue > 0 else { return nil }
                return n.intValue
            }
            let values = [level("batteryPercentSingle"), level("batteryPercentLeft"), level("batteryPercentRight")].compactMap { $0 }
            guard let lowest = values.min() else { return nil }
            return DeviceBattery(name: d.name ?? "Headphones", percent: lowest)
        }
    }
}

import CoreBluetooth
/// IOBluetooth blocks until Bluetooth permission is decided; only touch it once granted.
func CBManagerAuthorizationAllowed() -> Bool { CBManager.authorization == .allowedAlways }
