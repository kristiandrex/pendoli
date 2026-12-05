import AppKit
import Foundation

final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let store: GroupStore
    private let uiState: AppUIState
    private let onSelectGroup: (Int) -> Void
    private let onOpenSettings: () -> Void

    init(
        store: GroupStore,
        uiState: AppUIState,
        onSelectGroup: @escaping (Int) -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.store = store
        self.uiState = uiState
        self.onSelectGroup = onSelectGroup
        self.onOpenSettings = onOpenSettings

        super.init()

        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.image = makeMenuBarIcon()
        statusItem.button?.imagePosition = .imageOnly
        statusItem.isVisible = store.showMenuBarIcon
        refreshTitle()
    }

    func refreshTitle() {
        let label = store.label(forGroup: uiState.activeGroup, displays: uiState.displays)
        statusItem.button?.toolTip = label
    }

    func setVisible(_ visible: Bool) {
        statusItem.isVisible = visible
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        for index in 0..<uiState.groupCount {
            let title = store.label(forGroup: index, displays: uiState.displays)
            let item = NSMenuItem(title: title, action: #selector(selectGroup(_:)), keyEquivalent: "")

            item.target = self
            item.tag = index
            item.state = index == uiState.activeGroup ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let fullscreenItem = NSMenuItem(
            title: "Sync fullscreen apps",
            action: #selector(toggleSyncFullscreen),
            keyEquivalent: ""
        )
        fullscreenItem.target = self
        fullscreenItem.state = store.syncFullscreen ? .on : .off
        menu.addItem(fullscreenItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: "Settings...",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(
            title: "Quit",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func selectGroup(_ sender: NSMenuItem) {
        onSelectGroup(sender.tag)
    }

    @objc private func toggleSyncFullscreen() {
        store.syncFullscreen.toggle()
    }

    @objc private func openSettings() {
        onOpenSettings()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

private func makeMenuBarIcon() -> NSImage {
    let size = NSSize(width: 18, height: 18)

    let image = NSImage(size: size, flipped: true) { _ in
        guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

        let scale = size.width / 24.0
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -0.3, y: 0.8)
        ctx.scaleBy(x: 0.92, y: 0.92)

        NSColor.black.setStroke()
        NSColor.black.setFill()

        let bar = NSBezierPath()
        bar.move(to: NSPoint(x: 3, y: 6.8))
        bar.curve(
            to: NSPoint(x: 21.4, y: 3.4),
            controlPoint1: NSPoint(x: 8.2, y: 4.3),
            controlPoint2: NSPoint(x: 15.4, y: 2.5)
        )
        bar.lineWidth = 1.65
        bar.lineCapStyle = .round
        bar.lineJoinStyle = .round
        bar.stroke()

        drawPendulum(ctx, origin: NSPoint(x: 3.7, y: 6.5), cordLength: 7.4) { path in
            path.move(to: NSPoint(x: 0, y: 6.6))
            path.curve(
                to: NSPoint(x: 5.2, y: 10.3),
                controlPoint1: NSPoint(x: 1.6, y: 6.5),
                controlPoint2: NSPoint(x: 4.4, y: 8.5)
            )
            path.curve(
                to: NSPoint(x: 0.8, y: 14.2),
                controlPoint1: NSPoint(x: 5.9, y: 12),
                controlPoint2: NSPoint(x: 3.2, y: 13.5)
            )
            path.curve(
                to: NSPoint(x: -2.7, y: 11.7),
                controlPoint1: NSPoint(x: -1.6, y: 14.8),
                controlPoint2: NSPoint(x: -2.8, y: 13.7)
            )
            path.curve(
                to: NSPoint(x: 0, y: 6.6),
                controlPoint1: NSPoint(x: -2.7, y: 9.5),
                controlPoint2: NSPoint(x: -1.7, y: 6.7)
            )
            path.close()
        }

        drawPendulum(ctx, origin: NSPoint(x: 12.4, y: 3.8), cordLength: 6.0) { path in
            path.move(to: NSPoint(x: 0, y: 5.3))
            path.curve(
                to: NSPoint(x: 3.4, y: 9.3),
                controlPoint1: NSPoint(x: 1.7, y: 5.3),
                controlPoint2: NSPoint(x: 3.4, y: 7.5)
            )
            path.curve(
                to: NSPoint(x: 0, y: 12.2),
                controlPoint1: NSPoint(x: 3.4, y: 11),
                controlPoint2: NSPoint(x: 1.8, y: 12.2)
            )
            path.curve(
                to: NSPoint(x: -3.1, y: 9.3),
                controlPoint1: NSPoint(x: -1.8, y: 12.2),
                controlPoint2: NSPoint(x: -3.1, y: 11)
            )
            path.curve(
                to: NSPoint(x: 0, y: 5.3),
                controlPoint1: NSPoint(x: -3.1, y: 7.5),
                controlPoint2: NSPoint(x: -1.5, y: 5.3)
            )
            path.close()
        }

        drawPendulum(ctx, origin: NSPoint(x: 20.7, y: 3.3), cordLength: 4.2) { path in
            path.move(to: NSPoint(x: 0, y: 3.5))
            path.curve(
                to: NSPoint(x: 2.5, y: 6.7),
                controlPoint1: NSPoint(x: 1.4, y: 3.5),
                controlPoint2: NSPoint(x: 2.5, y: 5.2)
            )
            path.curve(
                to: NSPoint(x: 0, y: 9),
                controlPoint1: NSPoint(x: 2.5, y: 8.1),
                controlPoint2: NSPoint(x: 1.4, y: 9)
            )
            path.curve(
                to: NSPoint(x: -2.5, y: 6.7),
                controlPoint1: NSPoint(x: -1.4, y: 9),
                controlPoint2: NSPoint(x: -2.5, y: 8.1)
            )
            path.curve(
                to: NSPoint(x: 0, y: 3.5),
                controlPoint1: NSPoint(x: -2.5, y: 5.2),
                controlPoint2: NSPoint(x: -1.4, y: 3.5)
            )
            path.close()
        }

        return true
    }

    image.isTemplate = true
    image.accessibilityDescription = "pendoli"

    return image
}

private func drawPendulum(
    _ ctx: CGContext,
    origin: NSPoint,
    cordLength: CGFloat,
    buildBob: (NSBezierPath) -> Void
) {
    ctx.saveGState()
    ctx.translateBy(x: origin.x, y: origin.y)
    ctx.rotate(by: -10 * .pi / 180)

    let cord = NSBezierPath()
    cord.move(to: .zero)
    cord.line(to: NSPoint(x: 0, y: cordLength))
    cord.lineWidth = 1.2
    cord.lineCapStyle = .round
    cord.stroke()

    let bob = NSBezierPath()
    buildBob(bob)
    bob.fill()

    ctx.restoreGState()
}
