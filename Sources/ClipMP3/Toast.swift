import AppKit

/// Fallback banner for when macOS notifications are turned off for ClipMP3: a small, non-activating
/// panel in the top-right corner. One panel is reused while messages keep coming and released
/// shortly after the last one fades, so an idle ClipMP3 holds no window at all.
final class Toast {
    private var panel: NSPanel?
    private var titleLabel: NSTextField?
    private var bodyLabel: NSTextField?
    private var reveal: String?
    private var hideWork: DispatchWorkItem?
    private var releaseWork: DispatchWorkItem?
    var onReleased: (() -> Void)?

    func show(title: String, body: String, reveal: String?, sound: Bool) {
        hideWork?.cancel()
        releaseWork?.cancel()
        self.reveal = reveal
        let panel = self.panel ?? makePanel()
        self.panel = panel
        titleLabel?.stringValue = title
        bodyLabel?.stringValue = body
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: f.maxX - panel.frame.width - 14, y: f.maxY - panel.frame.height - 10))
        }
        if !panel.isVisible || panel.alphaValue < 1 {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        }
        if sound { NSSound(named: "Glass")?.play() }
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
    }

    func hide() {
        hideWork?.cancel()
        hideWork = nil
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().alphaValue = 0 }) { [weak self] in
            panel.orderOut(nil)
            let work = DispatchWorkItem { [weak self] in
                self?.panel = nil
                self?.titleLabel = nil
                self?.bodyLabel = nil
                self?.onReleased?()
            }
            self?.releaseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
        }
    }

    private func makePanel() -> NSPanel {
        let size = NSSize(width: 344, height: 74)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        let root = ClickView(frame: NSRect(origin: .zero, size: size))
        root.onClick = { [weak self] in
            if let reveal = self?.reveal { Finder.reveal(reveal) }
            self?.hide()
        }
        let blur = NSVisualEffectView(frame: root.bounds)
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 16
        blur.layer?.masksToBounds = true
        root.addSubview(blur)

        let icon = NSImageView(frame: NSRect(x: 14, y: 17, width: 40, height: 40))
        icon.image = NSApp.applicationIconImage
        root.addSubview(icon)   // outside the blur view so vibrancy does not grey it out

        let titleLabel = NSTextField(labelWithString: "")
        titleLabel.font = .boldSystemFont(ofSize: 13)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.frame = NSRect(x: 64, y: 40, width: size.width - 78, height: 18)
        blur.addSubview(titleLabel)

        let bodyLabel = NSTextField(wrappingLabelWithString: "")
        bodyLabel.font = .systemFont(ofSize: 12)
        bodyLabel.textColor = .secondaryLabelColor
        bodyLabel.maximumNumberOfLines = 2
        bodyLabel.lineBreakMode = .byTruncatingTail
        bodyLabel.frame = NSRect(x: 64, y: 8, width: size.width - 78, height: 32)
        blur.addSubview(bodyLabel)

        self.titleLabel = titleLabel
        self.bodyLabel = bodyLabel
        panel.contentView = root
        return panel
    }
}

private final class ClickView: NSView {
    var onClick: (() -> Void)?
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
