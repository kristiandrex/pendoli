import AppKit
import SwiftUI

private final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct HUDSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.primary.opacity(0.12), lineWidth: 1))
        }
    }
}

private struct HUDContentView: View {
    let emoji: String
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            if !emoji.isEmpty {
                Text(emoji)
                    .font(.system(size: 24))
            }

            Text(title)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .modifier(HUDSurfaceModifier())
        .padding(8)
    }
}

final class HUDController {
    private var panel: HUDPanel?
    private var hideWorkItem: DispatchWorkItem?

    func show(meta: GroupMeta, fallbackIndex: Int) {
        hideWorkItem?.cancel()

        let emoji = meta.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawName = meta.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = rawName.isEmpty ? "Desktop \(fallbackIndex + 1)" : rawName

        let hosting = NSHostingView(rootView: HUDContentView(emoji: emoji, title: title))
        let size = hosting.fittingSize

        let hudPanel = panel ?? makePanel()
        panel = hudPanel

        hudPanel.contentView = hosting
        hudPanel.setContentSize(size)
        position(hudPanel, size: size)

        hudPanel.alphaValue = 0
        hudPanel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            hudPanel.animator().alphaValue = 1
        }

        let workItem = DispatchWorkItem { [weak self] in
            self?.fadeOut()
        }

        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: workItem)
    }

    private func fadeOut() {
        guard let panel else { return }

        NSAnimationContext.runAnimationGroup(
            { context in
                context.duration = 0.25
                panel.animator().alphaValue = 0
            },
            completionHandler: { [weak self] in
                guard let self, self.panel?.alphaValue == 0 else { return }

                self.panel?.orderOut(nil)
            }
        )
    }

    private func makePanel() -> HUDPanel {
        let panel = HUDPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.animationBehavior = .none

        return panel
    }

    private func position(_ panel: HUDPanel, size: NSSize) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { s in s.frame.contains(mouse) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let frame = screen?.visibleFrame else { return }

        let x = frame.midX - size.width / 2
        let y = frame.minY + 88

        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
