import AppKit
import CoreGraphics
import Darwin
import Foundation

// Private read-only SkyLight functions (work with SIP enabled).
private enum SkyLight {
    private static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    private static func load<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let ptr = dlsym(handle, name) else { return nil }

        return unsafeBitCast(ptr, to: type)
    }

    static let mainConnectionId = load("SLSMainConnectionID", as: (@convention(c) () -> Int32).self)
    static let copyDisplaySpaces = load("SLSCopyManagedDisplaySpaces", as: (@convention(c) (Int32) -> Unmanaged<CFArray>?).self)
    static let getCurrentSpace = load("SLSManagedDisplayGetCurrentSpace", as: (@convention(c) (Int32, CFString) -> UInt64).self)
    static let getSpaceType = load("SLSSpaceGetType", as: (@convention(c) (Int32, UInt64) -> Int32).self)
}

struct Space: Equatable {
    let id: UInt64
    let uuid: String
    let type: Int32 // 0 = Desktop, 2 = System, 4 = Fullscreen

    var key: String { uuid.isEmpty ? "primary-\(id)" : uuid }
    var isDesktop: Bool { type == 0 }
    var isFullscreen: Bool { type == 4 }

    var label: String {
        switch type {
        case 0: return "Desktop"
        case 2: return "System"
        case 4: return "Fullscreen"
        default: return "Type(\(type))"
        }
    }
}

struct Display: Equatable {
    let uuid: String
    let name: String
    let bounds: CGRect?
    let currentSpaceId: UInt64
    let spaces: [Space]

    var desktops: [Space] { spaces.filter { space in space.isDesktop } }
    var currentSpace: Space? { spaces.first { space in space.id == currentSpaceId } }
    var currentIndex: Int? { spaces.firstIndex { space in space.id == currentSpaceId } }
}

func getCurrentSpaceId(displayUUID: String) -> UInt64? {
    guard let mainId = SkyLight.mainConnectionId, let getCurrent = SkyLight.getCurrentSpace else {
        return nil
    }

    let id = getCurrent(mainId(), displayUUID as CFString)

    return id != 0 ? id : nil
}

func getDisplays() -> [Display]? {
    guard
        let mainId = SkyLight.mainConnectionId,
        let copySpaces = SkyLight.copyDisplaySpaces,
        let getCurrent = SkyLight.getCurrentSpace,
        let getType = SkyLight.getSpaceType
    else {
        fputs("Error: could not load SkyLight symbols.\n", stderr)
        return nil
    }

    let cid = mainId()

    guard let rawDisplays = copySpaces(cid)?.takeRetainedValue() as? [[String: Any]] else {
        fputs("Error: SLSCopyManagedDisplaySpaces returned nil.\n", stderr)
        return nil
    }

    let screens = getScreenInfoByUUID()

    return rawDisplays.compactMap { dict in
        guard let uuid = dict["Display Identifier"] as? String else { return nil }

        let rawSpaces = dict["Spaces"] as? [[String: Any]] ?? []
        let apiCurrent = getCurrent(cid, uuid as CFString)
        let dictCurrent = ((dict["Current Space"] as? [String: Any])?["id64"] as? NSNumber)?.uint64Value ?? 0

        let spaces = rawSpaces.map { item -> Space in
            let id = (item["id64"] as? NSNumber)?.uint64Value
                ?? (item["ManagedSpaceID"] as? NSNumber)?.uint64Value
                ?? 0
            let spaceUUID = (item["uuid"] as? String) ?? ""
            let type = id != 0 ? getType(cid, id) : Int32((item["type"] as? Int) ?? -1)

            return Space(id: id, uuid: spaceUUID, type: type)
        }

        let info = screens[uuid]

        return Display(
            uuid: uuid,
            name: info?.name ?? uuid,
            bounds: info?.bounds,
            currentSpaceId: apiCurrent != 0 ? apiCurrent : dictCurrent,
            spaces: spaces
        )
    }
}

func printDisplays(_ displays: [Display], title: String) {
    print("\n=== \(title) ===")

    for (displayIndex, display) in displays.enumerated() {
        print("[\(displayIndex + 1)] \(display.name) (\(display.uuid))")

        for (spaceIndex, space) in display.spaces.enumerated() {
            let active = space.id == display.currentSpaceId ? "*" : " "
            let shortUUID = space.uuid.isEmpty ? "(primary)" : String(space.uuid.prefix(8))
            let paddedLabel = space.label.padding(toLength: 10, withPad: " ", startingAt: 0)

            print("    \(active) [\(spaceIndex + 1)] \(paddedLabel) id=\(space.id) uuid=\(shortUUID)")
        }
    }

    fflush(stdout)
}

private func getScreenInfoByUUID() -> [String: (name: String, bounds: CGRect)] {
    var map: [String: (name: String, bounds: CGRect)] = [:]

    for screen in NSScreen.screens {
        guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            continue
        }

        let displayId = CGDirectDisplayID(num.uint32Value)

        guard let cfUUID = CGDisplayCreateUUIDFromDisplayID(displayId)?.takeRetainedValue() else {
            continue
        }

        let uuid = CFUUIDCreateString(nil, cfUUID) as String
        map[uuid] = (name: screen.localizedName, bounds: CGDisplayBounds(displayId))
    }

    return map
}
