import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import SwiftUI

// MARK: - Pure Coordinate & Label Mapping

struct MissionControlLabel: Equatable {
    let displayUUID: String
    let desktopIndex: Int
    let frame: CGRect // Quartz top-left coordinates
    let isSelected: Bool
}

struct MissionControlPill: Equatable {
    let frame: CGRect // Cocoa bottom-left coordinates
    let emoji: String
    let name: String
    let isSelected: Bool
}

func parseDesktopNumber(from label: String) -> Int? {
    let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    let parts = trimmed.split(whereSeparator: { ch in ch.isWhitespace })
    guard parts.count >= 2, let last = parts.last, let number = Int(last), number > 0 else {
        return nil
    }

    return number
}

func normalizeTahoeLabelFrame(_ frame: CGRect, displayMinY: CGFloat) -> CGRect {
    guard frame.minY < displayMinY else { return frame }

    var adjusted = frame
    adjusted.origin.y = displayMinY + 37

    return adjusted
}

func axRectToCocoa(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
    CGRect(
        x: rect.minX,
        y: primaryScreenHeight - rect.maxY,
        width: rect.width,
        height: rect.height
    )
}

func pillOverlaySize(fitting: CGSize, pillFrame: CGRect) -> CGSize {
    CGSize(
        width: max(fitting.width, pillFrame.width + 12),
        height: max(fitting.height, pillFrame.height + 4)
    )
}

func preciseLabelFrame(buttonFrame: CGRect, textFrame: CGRect?) -> CGRect {
    guard let textFrame, textFrame.intersects(buttonFrame) else {
        return buttonFrame
    }

    // macOS 26 Tahoe reporta el frame del botón desplazado del label real;
    // el hijo AXStaticText es la medida precisa. Se usa su extensión
    // horizontal y el span vertical del botón para tapar el chrome nativo.
    return CGRect(
        x: textFrame.minX,
        y: buttonFrame.minY,
        width: textFrame.width,
        height: buttonFrame.height
    )
}

func isNearScreenCorner(_ point: CGPoint, screens: [CGRect], threshold: CGFloat = 24) -> Bool {
    for screen in screens {
        let corners = [
            CGPoint(x: screen.minX, y: screen.minY),
            CGPoint(x: screen.maxX, y: screen.minY),
            CGPoint(x: screen.minX, y: screen.maxY),
            CGPoint(x: screen.maxX, y: screen.maxY),
        ]

        for corner in corners {
            if abs(point.x - corner.x) <= threshold && abs(point.y - corner.y) <= threshold {
                return true
            }
        }
    }

    return false
}

func resolveDesktopIndex(
    buttonIndex: Int,
    totalButtons: Int,
    title: String,
    display: Display
) -> Int? {
    // Primary path: positional match against display.spaces (locale-independent).
    if totalButtons == display.spaces.count, buttonIndex < display.spaces.count {
        let space = display.spaces[buttonIndex]
        guard space.isDesktop else { return nil }

        return display.desktops.firstIndex { s in s.id == space.id }
    }

    // Fallback: parse trailing number from localized "Desktop N" / "Escritorio N".
    guard let number = parseDesktopNumber(from: title) else { return nil }

    let index = number - 1
    guard index >= 0, index < display.desktops.count else { return nil }

    return index
}

func buildMissionControlPills(
    labels: [MissionControlLabel],
    displays: [Display],
    store: GroupStore,
    primaryScreenHeight: CGFloat
) -> [MissionControlPill] {
    let displaysByUUID = Dictionary(uniqueKeysWithValues: displays.map { d in (d.uuid, d) })

    return labels.compactMap { label in
        guard let display = displaysByUUID[label.displayUUID] else { return nil }

        let meta = store.meta(forGroup: label.desktopIndex, displays: [display])
        let resolvedMeta = meta.isEmpty
            ? store.meta(forGroup: label.desktopIndex, displays: displays)
            : meta

        guard !resolvedMeta.isEmpty else { return nil }

        let emoji = resolvedMeta.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = resolvedMeta.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmedName.isEmpty ? "Desktop \(label.desktopIndex + 1)" : trimmedName
        let cocoaFrame = axRectToCocoa(label.frame, primaryScreenHeight: primaryScreenHeight)

        return MissionControlPill(
            frame: cocoaFrame,
            emoji: emoji,
            name: name,
            isSelected: label.isSelected
        )
    }
}

// MARK: - Overlay Panels

private final class MissionControlPillPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct PillSurfaceModifier: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        // Base casi opaca: el texto nativo "Desktop N" detrás del panel no
        // debe trasluzcar a través de la cápsula translúcida.
        let base = content.background(
            Capsule().fill(Color(nsColor: .windowBackgroundColor).opacity(0.92))
        )

        if #available(macOS 26, *) {
            base
                .glassEffect(.regular, in: .capsule)
                .overlay(
                    Capsule()
                        .strokeBorder(.white.opacity(isSelected ? 0.55 : 0.18), lineWidth: isSelected ? 1.5 : 0.75)
                )
        } else {
            base
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(.white.opacity(isSelected ? 0.55 : 0.18), lineWidth: isSelected ? 1.5 : 0.75)
                )
        }
    }
}

private struct MissionControlPillView: View {
    let emoji: String
    let name: String
    let isSelected: Bool
    let minWidth: CGFloat

    var body: some View {
        HStack(spacing: 5) {
            if !emoji.isEmpty {
                Text(emoji)
                    .font(.system(size: 13))
            }

            Text(name)
                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(minWidth: minWidth)
        .modifier(PillSurfaceModifier(isSelected: isSelected))
        .padding(2)
    }
}

private final class MissionControlOverlay {
    private var panels: [MissionControlPillPanel] = []

    func update(pills: [MissionControlPill]) {
        guard !pills.isEmpty else {
            hideAll()
            return
        }

        while panels.count < pills.count {
            panels.append(makePanel())
        }

        for (index, pill) in pills.enumerated() {
            let panel = panels[index]
            let view = MissionControlPillView(
                emoji: pill.emoji,
                name: pill.name,
                isSelected: pill.isSelected,
                minWidth: pill.frame.width + 12
            )

            let hosting = NSHostingView(rootView: view)
            let fitting = hosting.fittingSize
            let size = pillOverlaySize(fitting: fitting, pillFrame: pill.frame)

            let origin = NSPoint(
                x: pill.frame.midX - size.width / 2,
                y: pill.frame.midY - size.height / 2
            )

            panel.contentView = hosting
            panel.setFrame(NSRect(origin: origin, size: size), display: true)

            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
        }

        if panels.count > pills.count {
            for index in pills.count..<panels.count {
                panels[index].orderOut(nil)
            }
        }
    }

    func hideAll() {
        for panel in panels where panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func makePanel() -> MissionControlPillPanel {
        let panel = MissionControlPillPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none

        return panel
    }
}

// MARK: - Zero-Polling Monitor & AX Reader

// Idle: 0 timers (passive read-only event triggers + Dock AXExposeShowAllWindows).
// Probing: 1 immediate CGWindowList check + 1 single-shot check after 350ms.
// Active: 20 Hz AX reader only while Mission Control is visibly open.
final class MissionControlMonitor {
    private let store: GroupStore
    private let overlay = MissionControlOverlay()

    private var isEnabled: Bool
    private var isPaused = false
    private var isActive = false
    private var activeTimer: Timer?
    private var probeWorkItem: DispatchWorkItem?
    private var lastProbeTime: CFAbsoluteTime = 0
    private var globalMonitor: Any?
    private var axObserver: AXObserver?
    private var axObserverSource: CFRunLoopSource?

    private static let dockExposeLayer = 18
    private static let windowManagerExposeLayer = 19

    init(store: GroupStore, enabled: Bool) {
        self.store = store
        self.isEnabled = enabled
    }

    func start() {
        guard isEnabled, !isPaused else { return }

        installPassiveTriggers()
    }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }

        isEnabled = enabled

        if isEnabled && !isPaused {
            installPassiveTriggers()
        } else {
            teardownAll()
        }
    }

    func setPaused(_ paused: Bool) {
        guard isPaused != paused else { return }

        isPaused = paused

        if isPaused {
            teardownAll()
        } else if isEnabled {
            installPassiveTriggers()
        }
    }

    private func installPassiveTriggers() {
        if globalMonitor == nil {
            let mask: NSEvent.EventTypeMask = [
                .keyDown,
                .gesture,
                .beginGesture,
                .otherMouseDown,
                .mouseMoved,
            ]

            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
                self?.handleGlobalEvent(event)
            }
        }

        if axObserver == nil {
            installDockExposeObserver()
        }
    }

    private func teardownAll() {
        exitActive()

        probeWorkItem?.cancel()
        probeWorkItem = nil

        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }

        if let source = axObserverSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            axObserverSource = nil
        }

        axObserver = nil
    }

    private func handleGlobalEvent(_ event: NSEvent) {
        guard isEnabled, !isPaused, !isActive else { return }

        if event.type == .mouseMoved {
            let screens = NSScreen.screens.map { s in s.frame }
            guard isNearScreenCorner(NSEvent.mouseLocation, screens: screens) else { return }
        }

        triggerProbe()
    }

    private func triggerProbe() {
        guard isEnabled, !isPaused, !isActive else { return }

        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastProbeTime >= 0.25 else { return }

        lastProbeTime = now

        if isMissionControlOpen() {
            enterActive()
            return
        }

        probeWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.isEnabled, !self.isPaused, !self.isActive else { return }

            self.probeWorkItem = nil

            if self.isMissionControlOpen() {
                self.enterActive()
            }
        }

        probeWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: workItem)
    }

    private func enterActive() {
        guard !isActive else { return }

        probeWorkItem?.cancel()
        probeWorkItem = nil
        isActive = true

        tickActive()

        activeTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.tickActive()
        }
    }

    private func exitActive() {
        activeTimer?.invalidate()
        activeTimer = nil
        isActive = false
        overlay.hideAll()
    }

    private func tickActive() {
        guard isEnabled, !isPaused, isMissionControlOpen() else {
            exitActive()
            return
        }

        guard let displays = getDisplays(), let primaryHeight = NSScreen.screens.first?.frame.height else {
            overlay.hideAll()
            return
        }

        let labels = readMissionControlLabels(displays: displays)
        let pills = buildMissionControlPills(
            labels: labels,
            displays: displays,
            store: store,
            primaryScreenHeight: primaryHeight
        )

        overlay.update(pills: pills)
    }

    private func isMissionControlOpen() -> Bool {
        let dockPID = processPID(bundleIdentifier: "com.apple.dock")
        let wmPID = processPID(bundleIdentifier: "com.apple.WindowManager")

        guard dockPID != nil || wmPID != nil else { return false }

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        for window in list {
            guard
                let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue
            else {
                continue
            }

            if let dockPID, pid == dockPID, layer == Self.dockExposeLayer {
                return true
            }

            if let wmPID, pid == wmPID, layer == Self.windowManagerExposeLayer {
                return true
            }
        }

        return false
    }

    private func processPID(bundleIdentifier: String) -> pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first?
            .processIdentifier
    }

    private func installDockExposeObserver() {
        guard let dockPID = processPID(bundleIdentifier: "com.apple.dock") else { return }

        var observer: AXObserver?
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }

            let monitor = Unmanaged<MissionControlMonitor>.fromOpaque(refcon).takeUnretainedValue()
            DispatchQueue.main.async {
                monitor.triggerProbe()
            }
        }

        guard AXObserverCreate(dockPID, callback, &observer) == .success, let observer else {
            return
        }

        let dockElement = AXUIElementCreateApplication(dockPID)
        let status = AXObserverAddNotification(
            observer,
            dockElement,
            "AXExposeShowAllWindows" as CFString,
            selfPtr
        )

        guard status == .success || status == .notificationAlreadyRegistered else {
            return
        }

        let source = AXObserverGetRunLoopSource(observer)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)

        self.axObserver = observer
        self.axObserverSource = source
    }

    private func readMissionControlLabels(displays: [Display]) -> [MissionControlLabel] {
        if let dockPID = processPID(bundleIdentifier: "com.apple.dock") {
            let dockLabels = readLabels(from: dockPID, displays: displays)
            if !dockLabels.isEmpty {
                return dockLabels
            }
        }

        if let wmPID = processPID(bundleIdentifier: "com.apple.WindowManager") {
            return readLabels(from: wmPID, displays: displays)
        }

        return []
    }

    private func readLabels(from pid: pid_t, displays: [Display]) -> [MissionControlLabel] {
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.5)

        let mcGroups = axChildren(appElement).filter { child in
            axString(child, kAXIdentifierAttribute) == "mc"
        }

        var results: [MissionControlLabel] = []

        for mcGroup in mcGroups {
            collectDisplayLabels(in: mcGroup, displays: displays, results: &results)
        }

        return results
    }

    private func collectDisplayLabels(
        in element: AXUIElement,
        displays: [Display],
        results: inout [MissionControlLabel]
    ) {
        if axString(element, kAXIdentifierAttribute) == "mc.display" {
            guard let displayFrame = axFrame(element),
                  let display = matchDisplay(for: element, frame: displayFrame, displays: displays)
            else {
                return
            }

            collectSpaceButtons(
                in: element,
                display: display,
                displayMinY: displayFrame.minY,
                results: &results
            )
            return
        }

        for child in axChildren(element) {
            collectDisplayLabels(in: child, displays: displays, results: &results)
        }
    }

    private func collectSpaceButtons(
        in element: AXUIElement,
        display: Display,
        displayMinY: CGFloat,
        results: inout [MissionControlLabel]
    ) {
        if axString(element, kAXIdentifierAttribute) == "mc.spaces.list" {
            let buttons = axChildren(element).filter { child in
                axString(child, kAXIdentifierAttribute) != "mc.spaces.add"
            }

            for (buttonIndex, button) in buttons.enumerated() {
                let title = [
                    axString(button, kAXTitleAttribute),
                    axString(button, kAXDescriptionAttribute),
                ].first { text in !text.isEmpty } ?? ""

                guard
                    let desktopIndex = resolveDesktopIndex(
                        buttonIndex: buttonIndex,
                        totalButtons: buttons.count,
                        title: title,
                        display: display
                    ),
                    let buttonFrame = axFrame(button)
                else {
                    continue
                }

                let textFrame = axChildren(button)
                    .first { axString($0, kAXRoleAttribute) == "AXStaticText" }
                    .flatMap { axFrame($0) }

                let rawFrame = preciseLabelFrame(buttonFrame: buttonFrame, textFrame: textFrame)
                let frame = normalizeTahoeLabelFrame(rawFrame, displayMinY: displayMinY)
                let selected = axBool(button, kAXSelectedAttribute)

                results.append(
                    MissionControlLabel(
                        displayUUID: display.uuid,
                        desktopIndex: desktopIndex,
                        frame: frame,
                        isSelected: selected
                    )
                )
            }

            return
        }

        for child in axChildren(element) {
            collectSpaceButtons(
                in: child,
                display: display,
                displayMinY: displayMinY,
                results: &results
            )
        }
    }

    private func matchDisplay(
        for element: AXUIElement,
        frame: CGRect,
        displays: [Display]
    ) -> Display? {
        if let displayID = axDisplayID(element),
           let cfUUID = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() {
            let uuid = CFUUIDCreateString(nil, cfUUID) as String
            if let matched = displays.first(where: { d in d.uuid == uuid }) {
                return matched
            }
        }

        return displays.first { display in
            guard let bounds = display.bounds else { return false }

            return bounds.intersects(frame)
        }
    }

    private func axChildren(_ element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else {
            return []
        }

        return value as? [AXUIElement] ?? []
    }

    private func axString(_ element: AXUIElement, _ attribute: String) -> String {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return ""
        }

        return value as? String ?? ""
    }

    private func axBool(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return false
        }

        return (value as? NSNumber)?.boolValue ?? false
    }

    private func axDisplayID(_ element: AXUIElement) -> CGDirectDisplayID? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXDisplayID" as CFString, &value) == .success else {
            return nil
        }

        return (value as? NSNumber).map { n in CGDirectDisplayID(n.uint32Value) }
    }

    private func axFrame(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?

        guard
            AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
            AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
            let posRef,
            let sizeRef,
            CFGetTypeID(posRef) == AXValueGetTypeID(),
            CFGetTypeID(sizeRef) == AXValueGetTypeID()
        else {
            return nil
        }

        var origin = CGPoint.zero
        var size = CGSize.zero

        // Safe because CFGetTypeID was verified above.
        let posVal = unsafeBitCast(posRef, to: AXValue.self)
        let sizeVal = unsafeBitCast(sizeRef, to: AXValue.self)

        guard
            AXValueGetValue(posVal, .cgPoint, &origin),
            AXValueGetValue(sizeVal, .cgSize, &size),
            size.width > 0,
            size.height > 0
        else {
            return nil
        }

        return CGRect(origin: origin, size: size)
    }
}
