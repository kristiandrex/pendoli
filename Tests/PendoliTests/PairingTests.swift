import Testing
@testable import Pendoli

private func makeDisplay(_ uuid: String, current: UInt64, spaces: [Space]) -> Display {
    Display(uuid: uuid, name: uuid, bounds: nil, currentSpaceId: current, spaces: spaces)
}

private let a1 = Space(id: 4, uuid: "A1", type: 0)
private let a2 = Space(id: 1, uuid: "", type: 0)
private let aFS = Space(id: 75, uuid: "FS75", type: 4)
private let b1 = Space(id: 36, uuid: "B1", type: 0)
private let b2 = Space(id: 72, uuid: "B2", type: 0)

@Test("Entering fullscreen on A keeps B unchanged")
func enteringFullscreenKeepsOtherDisplayStill() {
    let s0 = [makeDisplay("A", current: 4, spaces: [a1, a2]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    let s1 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    var pairing = SpacePairing(displays: s0)

    let change = pairing.onDisplayChange(previous: s0, current: s1)

    #expect(change?.moves.isEmpty == true)
    #expect(pairing.activeGroup == 0)
}

@Test("Ctrl + Right moves both displays to Group 2")
func hotkeyRightMovesBothDisplays() {
    let s0 = [makeDisplay("A", current: 4, spaces: [a1, a2]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    let s1 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    var pairing = SpacePairing(displays: s0)

    _ = pairing.onDisplayChange(previous: s0, current: s1)

    let right = pairing.onHotkey(step: 1, displays: s1)

    #expect(right?.group == 1)
    #expect(right?.moves == [
        DisplayMove(displayUUID: "A", displayName: "A", targetSpaceId: 1, delta: -1),
        DisplayMove(displayUUID: "B", displayName: "B", targetSpaceId: 72, delta: 1),
    ])
}

@Test("Ctrl + Left returns A to fullscreen and B to desktop 1")
func hotkeyLeftReturnsToFullscreen() {
    let s1 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    let s2 = [makeDisplay("A", current: 1, spaces: [a1, a2, aFS]), makeDisplay("B", current: 72, spaces: [b1, b2])]
    var pairing = SpacePairing(displays: s1)

    _ = pairing.onHotkey(step: 1, displays: s1)

    let left = pairing.onHotkey(step: -1, displays: s2)

    #expect(left?.group == 0)
    #expect(left?.moves == [
        DisplayMove(displayUUID: "A", displayName: "A", targetSpaceId: 75, delta: 1),
        DisplayMove(displayUUID: "B", displayName: "B", targetSpaceId: 36, delta: -1),
    ])
}

@Test("Follow mode: moving B manually moves only A")
func followMovesOnlyOtherDisplay() {
    let s1 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    let s3 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 72, spaces: [b1, b2])]
    var pairing = SpacePairing(displays: s1)

    let follow = pairing.onDisplayChange(previous: s1, current: s3)

    #expect(follow?.moves == [
        DisplayMove(displayUUID: "A", displayName: "A", targetSpaceId: 1, delta: -1),
    ])
}

@Test("Exiting fullscreen clears binding without moving B")
func exitingFullscreenCleansUpBinding() {
    let s0 = [makeDisplay("A", current: 4, spaces: [a1, a2]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    let s1 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    var pairing = SpacePairing(displays: s1)

    #expect(pairing.activeGroup == 0)

    let exitChange = pairing.onDisplayChange(previous: s1, current: s0)

    #expect(exitChange?.moves.isEmpty == true)
    #expect(pairing.fullscreenGroup.isEmpty)
}

@Test("Sync fullscreen OFF: hotkey excludes fullscreen display and moves desktop display")
func syncFullscreenOffExcludesOnlyFullscreenDisplay() {
    let s1 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    var pairing = SpacePairing(displays: s1, syncFullscreen: false)

    let right = pairing.onHotkey(step: 1, displays: s1)

    #expect(right?.group == 1)
    #expect(right?.moves == [
        DisplayMove(displayUUID: "B", displayName: "B", targetSpaceId: 72, delta: 1),
    ])
}

@Test("Sync fullscreen OFF: returning to group from normal desktop ignores previous fullscreen")
func syncFullscreenOffIgnoresStoredFullscreenForDesktopDisplay() {
    let s1 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    let s2 = [makeDisplay("A", current: 1, spaces: [a1, a2, aFS]), makeDisplay("B", current: 72, spaces: [b1, b2])]
    var pairing = SpacePairing(displays: s1, syncFullscreen: true)

    _ = pairing.onHotkey(step: 1, displays: s1)
    pairing.syncFullscreen = false

    let left = pairing.onHotkey(step: -1, displays: s2)

    #expect(left?.group == 0)
    #expect(left?.moves == [
        DisplayMove(displayUUID: "A", displayName: "A", targetSpaceId: 4, delta: -1),
        DisplayMove(displayUUID: "B", displayName: "B", targetSpaceId: 36, delta: -1),
    ])
}

@Test("Sync fullscreen OFF: switching to fullscreen in Follow mode does not move other displays")
func syncFullscreenOffFollowDoesNotMoveOthers() {
    let bFS = Space(id: 99, uuid: "FS99", type: 4)
    let before = [makeDisplay("A", current: 4, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2, bFS])]
    let after = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2, bFS])]
    var pairing = SpacePairing(displays: before, syncFullscreen: false)

    let change = pairing.onDisplayChange(previous: before, current: after)

    #expect(change?.moves.isEmpty == true)
    #expect(pairing.activeGroup == 0)
}

@Test("Sync fullscreen OFF: hotkey does not mutate activeGroup when all displays are fullscreen")
func syncFullscreenOffDoesNotMutateActiveGroupWhenAllExcluded() {
    let bFS = Space(id: 99, uuid: "FS99", type: 4)
    let allFS = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 99, spaces: [b1, b2, bFS])]
    var pairing = SpacePairing(displays: allFS, syncFullscreen: false)

    let right = pairing.onHotkey(step: 1, displays: allFS)

    #expect(right == nil)
    #expect(pairing.activeGroup == 0)
}

@Test("switchTo jumps directly to target group")
func switchToJumpsDirectly() {
    let a3 = Space(id: 9, uuid: "A3", type: 0)
    let b3 = Space(id: 88, uuid: "B3", type: 0)
    let displays = [makeDisplay("A", current: 4, spaces: [a1, a2, a3]), makeDisplay("B", current: 36, spaces: [b1, b2, b3])]
    var pairing = SpacePairing(displays: displays)

    let jump = pairing.switchTo(group: 2, displays: displays)

    #expect(jump?.group == 2)
    #expect(pairing.activeGroup == 2)
    #expect(jump?.moves == [
        DisplayMove(displayUUID: "A", displayName: "A", targetSpaceId: 9, delta: 2),
        DisplayMove(displayUUID: "B", displayName: "B", targetSpaceId: 88, delta: 2),
    ])
}

@Test("resync recalculates activeGroup and cleans stale fullscreens")
func resyncRecalculatesGroup() {
    let s1 = [makeDisplay("A", current: 75, spaces: [a1, a2, aFS]), makeDisplay("B", current: 36, spaces: [b1, b2])]
    let afterWake = [makeDisplay("A", current: 1, spaces: [a1, a2]), makeDisplay("B", current: 72, spaces: [b1, b2])]
    var pairing = SpacePairing(displays: s1)

    pairing.resync(displays: afterWake)

    #expect(pairing.activeGroup == 1)
    #expect(pairing.fullscreenGroup.isEmpty)
}
