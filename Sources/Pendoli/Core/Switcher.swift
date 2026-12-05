import CoreGraphics
import Darwin
import Foundation

// Undocumented CGEvent fields used by macOS Dock to switch Spaces horizontally.
private enum DockEventField {
    static let eventType = CGEventField(rawValue: 55)!
    static let hidType = CGEventField(rawValue: 110)!
    static let scrollY = CGEventField(rawValue: 119)!
    static let swipeMotion = CGEventField(rawValue: 123)!
    static let velocityX = CGEventField(rawValue: 129)!
    static let velocityY = CGEventField(rawValue: 130)!
    static let phase = CGEventField(rawValue: 132)!
    static let directionFlags = CGEventField(rawValue: 135)!
    static let zoomDeltaX = CGEventField(rawValue: 139)!
}

func switchDisplays(_ moves: [DisplayMove], displays: [Display]) {
    guard !moves.isEmpty else { return }

    let boundsByUUID = Dictionary(uniqueKeysWithValues: displays.compactMap { display in
        display.bounds.map { bounds in (display.uuid, bounds) }
    })

    let originalCursor = CGEvent(source: nil)?.location

    for move in moves {
        guard let bounds = boundsByUUID[move.displayUUID] else { continue }

        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let delta = resolveLiveDelta(for: move)
        guard delta != 0 else { continue }

        let steps = abs(delta)
        let goRight = delta > 0

        for step in 0..<steps {
            let confirmed = switchOnce(displayUUID: move.displayUUID, center: center, right: goRight)

            if !confirmed {
                print("  ! [\(move.displayName)] Dock did not confirm switch (step \(step + 1)/\(steps))")
                fflush(stdout)
                break
            }

            if step + 1 < steps {
                usleep(60_000)
            }
        }

        usleep(50_000)
    }

    if let originalCursor {
        CGWarpMouseCursorPosition(originalCursor)
    }
}

private func resolveLiveDelta(for move: DisplayMove) -> Int {
    guard
        move.targetSpaceId != 0,
        let liveDisplay = getDisplays()?.first(where: { d in d.uuid == move.displayUUID }),
        let currentIndex = liveDisplay.currentIndex,
        let targetIndex = liveDisplay.spaces.firstIndex(where: { s in s.id == move.targetSpaceId })
    else {
        return move.delta
    }

    return targetIndex - currentIndex
}

private func switchOnce(displayUUID: String, center: CGPoint, right: Bool) -> Bool {
    let beforeId = getCurrentSpaceId(displayUUID: displayUUID)

    for attempt in 1...2 {
        // Freeze mouse movement briefly so micro-nudges don't route the gesture to the other monitor.
        CGAssociateMouseAndMouseCursorPosition(0)
        CGWarpMouseCursorPosition(center)
        usleep(45_000)

        let posted = postHorizontalGesture(right: right)

        usleep(15_000)
        CGAssociateMouseAndMouseCursorPosition(1)

        guard posted else { return false }

        guard let beforeId else {
            usleep(120_000)
            return true
        }

        if waitForSpaceChange(displayUUID: displayUUID, from: beforeId, timeoutMs: 280) {
            return true
        }

        if attempt == 1 {
            usleep(40_000)
        }
    }

    return false
}

private func waitForSpaceChange(displayUUID: String, from oldId: UInt64, timeoutMs: Int) -> Bool {
    let polls = max(1, timeoutMs / 15)

    for _ in 0..<polls {
        usleep(15_000)

        if let currentId = getCurrentSpaceId(displayUUID: displayUUID), currentId != oldId {
            return true
        }
    }

    return false
}

private func postHorizontalGesture(right: Bool) -> Bool {
    guard
        let began = makeDockEvent(phase: 1, right: right),
        let changed = makeDockEvent(phase: 2, right: right),
        let ended = makeDockEvent(phase: 4, right: right)
    else {
        return false
    }

    ended.setDoubleValueField(DockEventField.velocityX, value: right ? 400.0 : -400.0)
    ended.setDoubleValueField(DockEventField.velocityY, value: 0)

    for dockEvent in [began, changed, ended] {
        guard let companion = CGEvent(source: nil) else { return false }

        companion.setIntegerValueField(DockEventField.eventType, value: 29) // gesture companion
        dockEvent.post(tap: .cgSessionEventTap)
        companion.post(tap: .cgSessionEventTap)
    }

    return true
}

private func makeDockEvent(phase: Int64, right: Bool) -> CGEvent? {
    guard let event = CGEvent(source: nil) else { return nil }

    let dirFloat: Float = right ? Float.leastNonzeroMagnitude : -Float.leastNonzeroMagnitude
    let dirBits = Int64(Int32(bitPattern: dirFloat.bitPattern))

    event.setIntegerValueField(DockEventField.eventType, value: 30)   // Dock control
    event.setIntegerValueField(DockEventField.hidType, value: 23)     // Dock swipe
    event.setIntegerValueField(DockEventField.phase, value: phase)
    event.setIntegerValueField(DockEventField.directionFlags, value: dirBits)
    event.setIntegerValueField(DockEventField.swipeMotion, value: 1)  // horizontal
    event.setDoubleValueField(DockEventField.scrollY, value: 0)

    // Required magic subnormal value: 0 causes macOS Dock to drop the event.
    event.setDoubleValueField(DockEventField.zoomDeltaX, value: Double(Float.leastNonzeroMagnitude))

    return event
}
