import AppKit
import UserNotifications

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()

    func setUp() {
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            DispatchQueue.main.async { self?.allowed = granted }
        }
    }

    let toast = Toast()
    /// Cached so the menu can offer "Turn On Notifications…" when they are off.
    private(set) var allowed = true

    /// Posting again with the same id replaces the banner ("Downloading…" -> "Downloaded").
    /// When notifications are off for ClipMP3, its own toast is shown instead, so feedback never gets lost.
    func post(id: String, title: String, body: String, reveal: String? = nil, sound: Bool = false) {
        center.getNotificationSettings { [weak self] settings in
            let ok = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            DispatchQueue.main.async {
                guard let self else { return }
                self.allowed = ok
                if ok {
                    let content = UNMutableNotificationContent()
                    content.title = title
                    content.body = body
                    if let reveal { content.userInfo = ["reveal": reveal] }
                    if sound { content.sound = .default }
                    self.center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
                } else {
                    self.toast.show(title: title, body: body, reveal: reveal, sound: sound)
                }
            }
        }
    }

    func openSettings() {
        let id = Bundle.main.bundleIdentifier ?? "io.github.mrhakan.clipmp3"
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }

    func remove(id: String) {
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }

    /// Clicking a "Downloaded" banner shows the file in Finder (or opens the playlist folder).
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        if let path = response.notification.request.content.userInfo["reveal"] as? String {
            DispatchQueue.main.async { Finder.reveal(path) }
        }
        done()
    }
}

enum Finder {
    static func reveal(_ path: String) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { return }
        let url = URL(fileURLWithPath: path)
        if isDir.boolValue { NSWorkspace.shared.open(url) } else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }
}
