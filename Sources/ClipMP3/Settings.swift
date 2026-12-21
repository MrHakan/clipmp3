import Foundation
import ServiceManagement

final class Settings {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    private init() {
        defaults.register(defaults: ["wholePlaylists": true, "plainShortcut": true])
    }

    /// Root folder; MP3s go to Music/, videos to Video/, everything else to Files/.
    var base: URL {
        get {
            if let path = defaults.string(forKey: "folder") { return URL(fileURLWithPath: path, isDirectory: true) }
            return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/ClipMP3", isDirectory: true)
        }
        set { defaults.set(newValue.path, forKey: "folder") }
    }

    var wholePlaylists: Bool {
        get { defaults.bool(forKey: "wholePlaylists") }
        set { defaults.set(newValue, forKey: "wholePlaylists") }
    }

    /// true: MP3 shortcut is ⌘Y (takes ⌘Y over from other apps); false: ⇧⌘Y.
    var plainShortcut: Bool {
        get { defaults.bool(forKey: "plainShortcut") }
        set { defaults.set(newValue, forKey: "plainShortcut") }
    }

    /// Files shown under "Recent", newest first.
    var recentPaths: [String] {
        get { defaults.stringArray(forKey: "recent") ?? [] }
        set { defaults.set(newValue, forKey: "recent") }
    }

    func folder(_ name: String) -> URL { base.appendingPathComponent(name, isDirectory: true) }
}

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { NSLog("ClipMP3: login item: \(error.localizedDescription)") }
    }

    /// ClipMP3 is meant to live in the background, so it opts in once; the menu toggle turns it off.
    static func enableOnFirstLaunch() {
        let key = "loginItemConfigured"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        set(true)
    }
}
