import AppKit
import Carbon.HIToolbox
import ClipMP3Core

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let notifier = Notifier()
    private lazy var downloads = DownloadManager(notifier: notifier)
    private let hotKeys = HotKeys()
    private var statusItem: NSStatusItem!
    private var uiPending = false
    private var flashSymbol: String?
    private var flashReset: DispatchWorkItem?

    static var audioShortcut: String { Settings.shared.plainShortcut ? "⌘Y" : "⇧⌘Y" }
    static let videoShortcut = "⌃⌘Y"

    func applicationDidFinishLaunching(_ notification: Notification) {
        notifier.setUp()
        // Touch the download folder right away (off the main thread: the call blocks until answered), so
        // macOS asks for Downloads access now, at first launch, instead of in the middle of a download.
        let base = Settings.shared.folder("")
        DispatchQueue.global(qos: .utility).async {
            try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            DownloadManager.removeStalePartials(in: base)
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        downloads.onChange = { [weak self] in self?.scheduleUI() }
        downloads.onFinish = { [weak self] ok in self?.flash(ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill") }
        notifier.toast.onReleased = { Memory.relieve() }
        updateButton()

        let a = registerAudioHotKey()
        let v = hotKeys.register(keyCode: kVK_ANSI_Y, modifiers: cmdKey | controlKey, id: 2) { [weak self] in self?.grabClipboard(.video) }
        if !(a && v) {
            notifier.post(id: "hotkey", title: "Shortcut unavailable",
                          body: "Another app already uses \(a ? Self.videoShortcut : Self.audioShortcut). The menu still works.")
        }
        LoginItem.enableOnFirstLaunch()
    }

    @discardableResult
    private func registerAudioHotKey() -> Bool {
        hotKeys.unregister(id: 1)
        let mods = Settings.shared.plainShortcut ? cmdKey : cmdKey | shiftKey
        return hotKeys.register(keyCode: kVK_ANSI_Y, modifiers: mods, id: 1) { [weak self] in self?.grabClipboard(.audio) }
    }

    @objc private func togglePlainShortcut() {
        Settings.shared.plainShortcut.toggle()
        if !registerAudioHotKey() {
            notifier.post(id: "hotkey", title: "Shortcut unavailable",
                          body: "Another app already uses \(Self.audioShortcut). The menu still works.")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        downloads.cancelAll()
    }

    /// clipmp3://grab?url=<encoded link or text>&mode=audio|video — used by the `clipmp3` CLI and the bookmarklet.
    /// clipmp3://cancel and clipmp3://retry do the same as the menu items.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "clipmp3" {
            if url.host == "cancel" { downloads.cancelAll(); continue }
            if url.host == "retry" { downloads.retryFailed(); continue }
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let text = items.first { $0.name == "url" }?.value ?? ""
            let mode: Mode = items.first { $0.name == "mode" }?.value == "video" ? .video : .audio
            let links = Links.extract(from: text)
            if links.isEmpty { notifyNoLink(mode) } else { downloads.enqueue(links, mode: mode) }
        }
    }

    // MARK: - Actions

    private func grabClipboard(_ mode: Mode) {
        let pb = NSPasteboard.general
        let text = pb.string(forType: .string) ?? pb.string(forType: .URL) ?? ""
        let links = Links.extract(from: text)
        if links.isEmpty { notifyNoLink(mode) } else { downloads.enqueue(links, mode: mode) }
    }

    private func notifyNoLink(_ mode: Mode) {
        notifier.post(id: "nolink", title: "No link on the clipboard",
                      body: "Copy a link, then press \(mode == .audio ? Self.audioShortcut : Self.videoShortcut).")
    }

    @objc private func grabAudio() { grabClipboard(.audio) }
    @objc private func grabVideo() { grabClipboard(.video) }
    @objc private func cancelAll() { downloads.cancelAll() }
    @objc private func cancelOne(_ item: NSMenuItem) { (item.representedObject as? Job).map(downloads.cancel) }
    @objc private func retryFailed() { downloads.retryFailed() }
    @objc private func openFolder() {
        try? FileManager.default.createDirectory(at: Settings.shared.base, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Settings.shared.base)
    }
    @objc private func openRecent(_ item: NSMenuItem) {
        if let path = item.representedObject as? String { Finder.reveal(path) }
    }
    @objc private func openNotificationSettings() { notifier.openSettings() }
    @objc private func togglePlaylists() { Settings.shared.wholePlaylists.toggle() }
    @objc private func toggleLogin() { LoginItem.set(!LoginItem.isEnabled) }
    @objc private func openProject() { NSWorkspace.shared.open(URL(string: "https://github.com/MrHakan/clipmp3")!) }

    @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use Folder"
        panel.directoryURL = Settings.shared.base
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url { Settings.shared.base = url }
    }

    @objc private func updateTools() {
        notifier.post(id: "tools", title: "Updating download tools…", body: "yt-dlp, ffmpeg and aria2 via Homebrew")
        downloads.updateTools { [weak self] ok, message in
            self?.notifier.post(id: "tools", title: ok ? "Download tools ready ✓" : "Tool update failed", body: message)
        }
    }

    // MARK: - Status item

    /// The first change shows at once (instant feedback for ⌘Y), further ones at most twice a second.
    private func scheduleUI() {
        guard !uiPending else { return }
        uiPending = true
        updateButton()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.uiPending = false
            self?.updateButton()
        }
    }

    /// Shows the result in the menu bar for a moment, visible even when Focus hides notifications.
    private func flash(_ symbol: String) {
        flashReset?.cancel()
        flashSymbol = symbol
        let work = DispatchWorkItem { [weak self] in
            self?.flashSymbol = nil
            self?.updateButton()
        }
        flashReset = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: work)
        updateButton()
    }

    private func updateButton() {
        guard let button = statusItem.button else { return }
        let symbol = flashSymbol ?? (downloads.isBusy ? "arrow.down.circle.fill" : "arrow.down.circle")
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "ClipMP3")
        image?.isTemplate = true
        button.image = image
        if let job = downloads.running.first {
            let more = downloads.running.count + downloads.queued.count - 1
            button.title = " \(Int(job.percent))%" + (more > 0 ? " +\(more)" : "")
        } else {
            button.title = ""
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if downloads.running.isEmpty {
            menu.addItem(disabled("Copy a link, press \(Self.audioShortcut)"))
        }
        for job in downloads.running {
            let part = job.index.map { i in " (\(i)\(job.count.map { "/\($0)" } ?? ""))" } ?? ""
            let row = NSMenuItem(title: "\(job.kind) \(Int(job.percent))%  \(job.label)\(part)", action: nil, keyEquivalent: "")
            let cancel = item("Cancel This Download", #selector(cancelOne(_:)))
            cancel.representedObject = job
            row.submenu = NSMenu()
            row.submenu?.addItem(cancel)
            menu.addItem(row)
        }
        if !downloads.queued.isEmpty { menu.addItem(disabled("\(downloads.queued.count) waiting")) }
        menu.addItem(.separator())

        menu.addItem(item("Download Clipboard as MP3", #selector(grabAudio), key: "y",
                          mods: Settings.shared.plainShortcut ? [.command] : [.command, .shift]))
        menu.addItem(item("Download Clipboard as Video", #selector(grabVideo), key: "y", mods: [.command, .control]))
        if downloads.isBusy { menu.addItem(item("Cancel All Downloads", #selector(cancelAll))) }
        if !downloads.failed.isEmpty {
            menu.addItem(item("Retry Failed Downloads (\(downloads.failed.count))", #selector(retryFailed)))
        }

        if !downloads.recent.isEmpty {
            menu.addItem(.separator())
            menu.addItem(disabled("Recent"))
            for r in downloads.recent {
                let i = item(r.title.count > 48 ? String(r.title.prefix(47)) + "…" : r.title, #selector(openRecent(_:)))
                i.representedObject = r.path
                menu.addItem(i)
            }
        }

        menu.addItem(.separator())
        menu.addItem(item("Open Downloads Folder", #selector(openFolder)))
        menu.addItem(item("Change Folder…", #selector(chooseFolder)))
        let pl = item("Download Whole Playlists", #selector(togglePlaylists))
        pl.state = Settings.shared.wholePlaylists ? .on : .off
        menu.addItem(pl)
        let plain = item("Use ⌘Y Without Shift", #selector(togglePlainShortcut))
        plain.state = Settings.shared.plainShortcut ? .on : .off
        menu.addItem(plain)
        let login = item("Open at Login", #selector(toggleLogin))
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)
        menu.addItem(item("Install / Update Download Tools", #selector(updateTools)))
        if !notifier.allowed { menu.addItem(item("Turn On Notifications…", #selector(openNotificationSettings))) }
        menu.addItem(.separator())
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        menu.addItem(item("About ClipMP3 \(version)", #selector(openProject)))
        menu.addItem(NSMenuItem(title: "Quit ClipMP3", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "", mods: NSEvent.ModifierFlags = []) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        i.target = self
        return i
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }
}
