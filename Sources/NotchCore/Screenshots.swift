import Foundation

public enum ScreenshotFilter {
    static let extensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "pdf", "mov"]
    static let prefixes = ["Screenshot ", "Screen Shot ", "Screen Recording ", "CleanShot "]

    /// Name-based fallback for when the screenshot marker (kMDItemIsScreenCapture) isn't readable.
    public static func looksLikeScreenshot(name: String) -> Bool {
        guard !name.hasPrefix("."), extensions.contains((name as NSString).pathExtension.lowercased()) else { return false }
        return prefixes.contains { name.hasPrefix($0) }
    }

    /// The folder macOS saves screenshots to: the `location` setting, or the Desktop.
    public static func folder(setting: String?, home: URL) -> URL {
        guard let setting, !setting.isEmpty else { return home.appendingPathComponent("Desktop", isDirectory: true) }
        let expanded = setting.hasPrefix("~") ? home.path + setting.dropFirst() : setting
        return URL(fileURLWithPath: expanded, isDirectory: true)
    }
}
