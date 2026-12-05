import AppKit
import Foundation

final class SyncEngine {
    let store: GroupStore
    private(set) var displays: [Display]

    var onStateChanged: (([Display], Int) -> Void)?
    var onGroupChanged: ((Int, [Display]) -> Void)?
    var onPauseChanged: ((Bool) -> Void)?

    var activeGroup: Int { pairing.activeGroup }

    private var pairing: SpacePairing
    private var hotkeys: HotkeyListener?
    private var sessionGuard: SessionGuard?
    private let workerQueue = DispatchQueue(label: "pendoli.worker")
    private var isSwitching = false
    private var ignoreFollowUntil: CFAbsoluteTime = 0

    init(displays: [Display], store: GroupStore = GroupStore()) {
        self.displays = displays
        self.store = store
        self.pairing = SpacePairing(displays: displays, syncFullscreen: store.syncFullscreen)
    }

    func start() {
        printDisplays(displays, title: "Sync active (Group \(pairing.activeGroup + 1))")

        hotkeys = HotkeyListener { [weak self] step in
            self?.handleHotkey(step: step)
        }

        hotkeys?.start()

        sessionGuard = SessionGuard(
            onPause: { [weak self] in
                self?.handlePause()
            },
            onResume: { [weak self] in
                self?.handleResume()
            }
        )

        sessionGuard?.start()

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleSpaceChange()
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, let latest = getDisplays() else { return }

            self.displays = latest
            self.pairing.cleanupFullscreens(displays: latest)
            self.onStateChanged?(latest, self.pairing.activeGroup)
            printDisplays(latest, title: "Displays changed")
        }

        print("\nReady (Ctrl + Arrows or trackpad gestures; Ctrl+C to quit).\n")
        fflush(stdout)
    }

    func setSyncFullscreen(_ enabled: Bool) {
        pairing.syncFullscreen = enabled
    }

    func selectGroup(_ group: Int) {
        guard sessionGuard?.isPaused != true, !isSwitching, let current = getDisplays() else { return }

        displays = current

        guard let result = pairing.switchTo(group: group, displays: current) else { return }

        print("[Menu] -> Group \(result.group + 1) (\(result.moves.count) display(s))")
        fflush(stdout)

        onStateChanged?(current, result.group)
        onGroupChanged?(result.group, current)
        applyMoves(result.moves, displays: current)
    }

    private func handlePause() {
        hotkeys?.setEnabled(false)
        onPauseChanged?(true)
        print("[Session] Paused (screen locked or sleeping)")
        fflush(stdout)
    }

    private func handleResume() {
        hotkeys?.setEnabled(true)
        ignoreFollowUntil = CFAbsoluteTimeGetCurrent() + 0.8

        if let latest = getDisplays() {
            displays = latest
            pairing.resync(displays: latest)
            onStateChanged?(latest, pairing.activeGroup)
        }

        onPauseChanged?(false)
        print("[Session] Resumed (Group \(pairing.activeGroup + 1))")
        fflush(stdout)
    }

    private func handleHotkey(step: Int) {
        guard sessionGuard?.isPaused != true, !isSwitching, let current = getDisplays() else { return }

        displays = current

        guard let result = pairing.onHotkey(step: step, displays: current) else { return }

        let dir = step > 0 ? "Right" : "Left"
        print("[Ctrl+\(dir)] -> Group \(result.group + 1) (\(result.moves.count) display(s))")
        fflush(stdout)

        onStateChanged?(current, result.group)
        onGroupChanged?(result.group, current)
        applyMoves(result.moves, displays: current)
    }

    private func handleSpaceChange() {
        guard sessionGuard?.isPaused != true, let current = getDisplays() else { return }

        let previous = displays
        displays = current

        if isSwitching || CFAbsoluteTimeGetCurrent() < ignoreFollowUntil {
            return
        }

        let previousGroup = pairing.activeGroup

        guard let result = pairing.onDisplayChange(previous: previous, current: current) else { return }

        let suffix = result.moves.isEmpty ? "" : " -> moving \(result.moves.count) display(s)"
        print("[\(result.reason)]\(suffix)")
        fflush(stdout)

        onStateChanged?(current, pairing.activeGroup)

        if pairing.activeGroup != previousGroup {
            onGroupChanged?(pairing.activeGroup, current)
        }

        applyMoves(result.moves, displays: current)
    }

    private func applyMoves(_ moves: [DisplayMove], displays: [Display]) {
        guard !moves.isEmpty else { return }

        isSwitching = true
        ignoreFollowUntil = CFAbsoluteTimeGetCurrent() + 2.0

        workerQueue.async { [weak self] in
            switchDisplays(moves, displays: displays)

            DispatchQueue.main.async {
                guard let self else { return }

                self.ignoreFollowUntil = CFAbsoluteTimeGetCurrent() + 0.45
                self.isSwitching = false

                if let latest = getDisplays() {
                    self.displays = latest
                    self.onStateChanged?(latest, self.pairing.activeGroup)
                }
            }
        }
    }
}
