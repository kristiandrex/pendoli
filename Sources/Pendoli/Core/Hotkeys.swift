import CoreGraphics
import Foundation

// Intercepts Ctrl + Left/Right before macOS while the app is running.
final class HotkeyListener {
    private var tap: CFMachPort?
    private var isEnabled = true
    private let onArrow: (Int) -> Void

    init(onArrow: @escaping (Int) -> Void) {
        self.onArrow = onArrow
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled

        if let tap {
            CGEvent.tapEnable(tap: tap, enable: enabled)
        }
    }

    func start() {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }

            let listener = Unmanaged<HotkeyListener>.fromOpaque(userInfo).takeUnretainedValue()

            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if listener.isEnabled, let tap = listener.tap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }

                return Unmanaged.passUnretained(event)
            }

            guard type == .keyDown else { return Unmanaged.passUnretained(event) }

            let keyCode = event.getIntegerValueField(.keyboardEventKeycode) // 123 = Left, 124 = Right
            let mods = event.flags.intersection([.maskControl, .maskCommand, .maskAlternate, .maskShift])

            if mods == .maskControl && (keyCode == 123 || keyCode == 124) {
                if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                    let step = keyCode == 124 ? 1 : -1

                    DispatchQueue.main.async {
                        listener.onArrow(step)
                    }
                }

                return nil // swallow event so macOS doesn't move only one monitor
            }

            return Unmanaged.passUnretained(event)
        }

        let candidates: [(CGEventTapLocation, String)] = [
            (.cghidEventTap, "kCGHIDEventTap"),
            (.cgSessionEventTap, "kCGSessionEventTap"),
        ]

        for (location, name) in candidates {
            let created = CGEvent.tapCreate(
                tap: location,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: callback,
                userInfo: selfPtr
            )

            guard let created else { continue }

            tap = created

            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: created, enable: true)

            print("Native shortcut active (Ctrl + Arrows) via \(name).")
            fflush(stdout)
            return
        }

        fputs("Warning: could not intercept Ctrl + Arrows; only Follow mode will run.\n", stderr)
    }
}
