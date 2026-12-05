import AppKit
import Foundation

enum SessionTransition: Equatable {
    case paused
    case resumed
    case unchanged
}

struct SessionState: Equatable {
    private(set) var isLocked = false
    private(set) var isSleeping = false

    var isPaused: Bool { isLocked || isSleeping }

    mutating func lock() -> SessionTransition {
        let wasPaused = isPaused
        isLocked = true
        return transition(from: wasPaused)
    }

    mutating func unlock() -> SessionTransition {
        let wasPaused = isPaused
        isLocked = false
        return transition(from: wasPaused)
    }

    mutating func sleep() -> SessionTransition {
        let wasPaused = isPaused
        isSleeping = true
        return transition(from: wasPaused)
    }

    mutating func wake() -> SessionTransition {
        let wasPaused = isPaused
        isSleeping = false
        return transition(from: wasPaused)
    }

    private func transition(from wasPaused: Bool) -> SessionTransition {
        if !wasPaused && isPaused { return .paused }
        if wasPaused && !isPaused { return .resumed }

        return .unchanged
    }
}

final class SessionGuard {
    private var state = SessionState()
    private let onPause: () -> Void
    private let onResume: () -> Void

    var isPaused: Bool { state.isPaused }

    init(onPause: @escaping () -> Void, onResume: @escaping () -> Void) {
        self.onPause = onPause
        self.onResume = onResume
    }

    func start() {
        let distributed = DistributedNotificationCenter.default()

        distributed.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handle(self?.state.lock())
        }

        distributed.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handle(self?.state.unlock())
        }

        let workspace = NSWorkspace.shared.notificationCenter

        workspace.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handle(self?.state.sleep())
        }

        workspace.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handle(self?.state.wake())
        }
    }

    private func handle(_ transition: SessionTransition?) {
        switch transition {
        case .paused:
            onPause()
        case .resumed:
            onResume()
        case .unchanged, nil:
            break
        }
    }
}
