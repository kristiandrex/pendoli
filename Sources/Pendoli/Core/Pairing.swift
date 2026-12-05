import Foundation

struct DisplayMove: Equatable {
    let displayUUID: String
    let displayName: String
    let targetSpaceId: UInt64
    let delta: Int // > 0 = right, < 0 = left
}

struct SpacePairing {
    var syncFullscreen: Bool
    private(set) var activeGroup = 0
    private(set) var fullscreenGroup: [String: Int] = [:]            // space.key -> group index
    private(set) var activeFullscreen: [Int: [String: String]] = [:] // group -> [displayUUID: space.key]

    init(displays: [Display], syncFullscreen: Bool = true) {
        self.syncFullscreen = syncFullscreen

        // Infer initial logical group from any monitor currently on a regular desktop.
        for display in displays {
            if let current = display.currentSpace,
               current.isDesktop,
               let index = display.desktops.firstIndex(where: { s in s.id == current.id }) {
                activeGroup = index
                break
            }
        }

        // Attach any already-active fullscreen space to that initial group.
        for display in displays {
            if let current = display.currentSpace, current.isFullscreen {
                fullscreenGroup[current.key] = activeGroup
                activeFullscreen[activeGroup, default: [:]][display.uuid] = current.key
            }
        }
    }

    mutating func cleanupFullscreens(displays: [Display]) {
        let liveKeys = Set(displays.flatMap { d in
            d.spaces.filter { s in s.isFullscreen }.map { s in s.key }
        })

        fullscreenGroup = fullscreenGroup.filter { key, _ in liveKeys.contains(key) }

        for (group, byDisplay) in activeFullscreen {
            let kept = byDisplay.filter { _, key in liveKeys.contains(key) }
            activeFullscreen[group] = kept.isEmpty ? nil : kept
        }
    }

    mutating func resync(displays: [Display]) {
        cleanupFullscreens(displays: displays)

        for display in displays {
            if let current = display.currentSpace,
               current.isDesktop,
               let index = display.desktops.firstIndex(where: { s in s.id == current.id }) {
                activeGroup = index
                return
            }
        }

        for display in displays {
            if let current = display.currentSpace,
               current.isFullscreen,
               let group = fullscreenGroup[current.key] {
                activeGroup = group
                return
            }
        }
    }

    mutating func onHotkey(step: Int, displays: [Display]) -> (group: Int, moves: [DisplayMove])? {
        cleanupFullscreens(displays: displays)

        let totalGroups = displays.map { d in d.desktops.count }.max() ?? 0
        guard totalGroups > 1 else { return nil }

        let targetGroup = min(max(activeGroup + step, 0), totalGroups - 1)
        guard targetGroup != activeGroup else { return nil }

        return switchTo(group: targetGroup, displays: displays)
    }

    mutating func switchTo(group targetGroup: Int, displays: [Display]) -> (group: Int, moves: [DisplayMove])? {
        cleanupFullscreens(displays: displays)

        let totalGroups = displays.map { d in d.desktops.count }.max() ?? 0
        guard totalGroups > 0 else { return nil }

        let clamped = min(max(targetGroup, 0), totalGroups - 1)
        let moves = planMoves(to: clamped, displays: displays)
        guard !moves.isEmpty else { return nil }

        activeGroup = clamped

        return (group: clamped, moves: moves)
    }

    mutating func onDisplayChange(previous: [Display], current: [Display]) -> (reason: String, moves: [DisplayMove])? {
        let prevByUUID = Dictionary(uniqueKeysWithValues: previous.map { d in (d.uuid, d) })
        var changed: [Display] = []
        var fullscreenEventOnly = false

        for cur in current {
            guard let prev = prevByUUID[cur.uuid] else { continue }

            let prevFS = Set(prev.spaces.filter { s in s.isFullscreen }.map { s in s.key })
            let curFS = Set(cur.spaces.filter { s in s.isFullscreen }.map { s in s.key })

            // Entering fullscreen: attach new fullscreen Space to current group without moving other displays.
            if let space = cur.currentSpace, curFS.subtracting(prevFS).contains(space.key) {
                let group = prev.currentSpace.flatMap { s in groupOf(space: s, on: prev) } ?? activeGroup
                fullscreenGroup[space.key] = group
                activeFullscreen[group, default: [:]][cur.uuid] = space.key
                activeGroup = group
                fullscreenEventOnly = true
                continue
            }

            // Exiting fullscreen: keep other displays untouched.
            if let space = prev.currentSpace, prevFS.subtracting(curFS).contains(space.key) {
                fullscreenEventOnly = true
                continue
            }

            if prev.currentSpaceId != cur.currentSpaceId {
                changed.append(cur)
            }
        }

        cleanupFullscreens(displays: current)

        guard let leader = changed.first, let leaderSpace = leader.currentSpace else {
            return fullscreenEventOnly ? ("Fullscreen entered/exited (other displays unchanged)", []) : nil
        }

        let targetGroup: Int

        if leaderSpace.isFullscreen {
            guard syncFullscreen else {
                return ("Fullscreen focused (sync fullscreen off)", [])
            }

            let group = fullscreenGroup[leaderSpace.key] ?? activeGroup
            fullscreenGroup[leaderSpace.key] = group
            activeFullscreen[group, default: [:]][leader.uuid] = leaderSpace.key
            targetGroup = group
        } else if let desktopIndex = leader.desktops.firstIndex(where: { s in s.id == leaderSpace.id }) {
            activeFullscreen[desktopIndex]?[leader.uuid] = nil
            targetGroup = desktopIndex
        } else {
            return nil
        }

        activeGroup = targetGroup

        let changedUUIDs = Set(changed.map { d in d.uuid })
        let moves = planMoves(to: targetGroup, displays: current, excluding: changedUUIDs)

        return ("Follow from \(leader.name) -> Group \(targetGroup + 1)", moves)
    }

    private func groupOf(space: Space, on display: Display) -> Int? {
        if space.isDesktop {
            return display.desktops.firstIndex { s in s.id == space.id }
        }

        return space.isFullscreen ? fullscreenGroup[space.key] : nil
    }

    private func targetSpace(forGroup group: Int, on display: Display) -> Space? {
        if syncFullscreen,
           let fsKey = activeFullscreen[group]?[display.uuid],
           let fsSpace = display.spaces.first(where: { s in s.key == fsKey }) {
            return fsSpace
        }

        let desktops = display.desktops
        guard !desktops.isEmpty else { return nil }

        return desktops[min(max(group, 0), desktops.count - 1)]
    }

    private func planMoves(to group: Int, displays: [Display], excluding: Set<String> = []) -> [DisplayMove] {
        displays.compactMap { display in
            if !syncFullscreen && display.currentSpace?.isFullscreen == true {
                return nil
            }

            guard
                !excluding.contains(display.uuid),
                let currentIndex = display.currentIndex,
                let target = targetSpace(forGroup: group, on: display),
                let targetIndex = display.spaces.firstIndex(where: { s in s.id == target.id }),
                targetIndex != currentIndex
            else {
                return nil
            }

            return DisplayMove(
                displayUUID: display.uuid,
                displayName: display.name,
                targetSpaceId: target.id,
                delta: targetIndex - currentIndex
            )
        }
    }
}
