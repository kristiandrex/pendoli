import Testing
@testable import Pendoli

@Test("Sleep then lock then wake stays paused until unlock")
func sleepAndLockRequireBothWakeAndUnlock() {
    var session = SessionState()

    #expect(session.isPaused == false)
    #expect(session.sleep() == .paused)
    #expect(session.isPaused == true)

    #expect(session.lock() == .unchanged)
    #expect(session.isPaused == true)

    // macOS fires didWakeNotification before screenIsUnlocked.
    #expect(session.wake() == .unchanged)
    #expect(session.isPaused == true)

    #expect(session.unlock() == .resumed)
    #expect(session.isPaused == false)
}

@Test("Lock and unlock without sleep pauses and resumes")
func lockAndUnlockAlone() {
    var session = SessionState()

    #expect(session.lock() == .paused)
    #expect(session.isPaused == true)

    #expect(session.lock() == .unchanged)
    #expect(session.unlock() == .resumed)
    #expect(session.isPaused == false)
    #expect(session.unlock() == .unchanged)
}

@Test("Sleep and wake without lock pauses and resumes")
func sleepAndWakeAlone() {
    var session = SessionState()

    #expect(session.sleep() == .paused)
    #expect(session.isPaused == true)

    #expect(session.wake() == .resumed)
    #expect(session.isPaused == false)
}
