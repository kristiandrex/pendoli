import Foundation
import Testing
@testable import Pendoli

private func makeDisplay(_ uuid: String, current: UInt64, spaces: [Space]) -> Display {
    Display(uuid: uuid, name: uuid, bounds: nil, currentSpaceId: current, spaces: spaces)
}

private func tempConfigURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("pendoli-test-\(UUID().uuidString)", isDirectory: true)
        .appendingPathComponent("config.json")
}

@Test("Primary desktop uses displayUUID:primary as stable key")
func stableKeyHandlesPrimaryDesktop() {
    let primary = Space(id: 1, uuid: "", type: 0)
    let secondary = Space(id: 2, uuid: "SPACE-UUID", type: 0)
    let display = makeDisplay("DISP-A", current: 1, spaces: [primary, secondary])

    #expect(stableSpaceKey(display: display, space: primary) == "DISP-A:primary")
    #expect(stableSpaceKey(display: display, space: secondary) == "SPACE-UUID")
}

@Test("Group name persists to JSON and survives disconnecting external monitor")
func groupMetaPersistsAcrossReloadAndDisconnect() {
    let url = tempConfigURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let a1 = Space(id: 1, uuid: "", type: 0)
    let a2 = Space(id: 2, uuid: "A2", type: 0)
    let b1 = Space(id: 10, uuid: "B1", type: 0)
    let b2 = Space(id: 20, uuid: "B2", type: 0)

    let dual = [
        makeDisplay("DISP-A", current: 1, spaces: [a1, a2]),
        makeDisplay("DISP-B", current: 10, spaces: [b1, b2]),
    ]

    let store = GroupStore(fileURL: url)
    store.setMeta(GroupMeta(name: "Trabajo", emoji: "💼"), forGroup: 0, displays: dual)
    store.syncFullscreen = false

    let reloaded = GroupStore(fileURL: url)
    let singleMonitor = [makeDisplay("DISP-A", current: 1, spaces: [a1, a2])]

    #expect(reloaded.syncFullscreen == false)
    #expect(reloaded.label(forGroup: 0, displays: singleMonitor) == "💼 Trabajo")
    #expect(reloaded.label(forGroup: 1, displays: singleMonitor) == "Desktop 2")
}

@Test("Group name survives reordering desktops in Mission Control")
func groupMetaSurvivesReordering() {
    let url = tempConfigURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let a1 = Space(id: 1, uuid: "A1", type: 0)
    let a2 = Space(id: 2, uuid: "A2", type: 0)
    let initial = [makeDisplay("DISP-A", current: 1, spaces: [a1, a2])]

    let store = GroupStore(fileURL: url)
    store.setMeta(GroupMeta(name: "Gaming", emoji: "🎮"), forGroup: 1, displays: initial)

    let reordered = [makeDisplay("DISP-A", current: 2, spaces: [a2, a1])]

    #expect(store.label(forGroup: 0, displays: reordered) == "🎮 Gaming")
    #expect(store.label(forGroup: 1, displays: reordered) == "Desktop 2")
}

@Test("Group name follows the space uuid when macOS recreates the space with a new id")
func groupMetaFollowsUuidAfterRecreation() {
    let url = tempConfigURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let store = GroupStore(fileURL: url)
    let initial = [makeDisplay("DISP-A", current: 2, spaces: [Space(id: 2, uuid: "A2", type: 0)])]
    store.setMeta(GroupMeta(name: "Focus", emoji: "🎯"), forGroup: 0, displays: initial)

    // macOS recreates the space: new id64, same uuid.
    let recreated = [makeDisplay("DISP-A", current: 99, spaces: [Space(id: 99, uuid: "A2", type: 0)])]

    #expect(store.label(forGroup: 0, displays: recreated) == "🎯 Focus")
    #expect(GroupStore(fileURL: url).label(forGroup: 0, displays: recreated) == "🎯 Focus")
}

@Test("showMenuBarIcon defaults to true and persists across reload")
func showMenuBarIconPersists() {
    let url = tempConfigURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let store = GroupStore(fileURL: url)
    #expect(store.showMenuBarIcon == true)

    store.showMenuBarIcon = false

    let reloaded = GroupStore(fileURL: url)
    #expect(reloaded.showMenuBarIcon == false)
}
