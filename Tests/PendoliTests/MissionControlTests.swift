import CoreGraphics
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

@Test("parseDesktopNumber parses localized desktop labels and rejects app names")
func parseDesktopNumberParsesLocalizedAndRejectsInvalid() {
    #expect(parseDesktopNumber(from: "Desktop 1") == 1)
    #expect(parseDesktopNumber(from: "Escritorio 2") == 2)
    #expect(parseDesktopNumber(from: "Schreibtisch 3") == 3)

    #expect(parseDesktopNumber(from: "Safari") == nil)
    #expect(parseDesktopNumber(from: "") == nil)
    #expect(parseDesktopNumber(from: "   ") == nil)
}

@Test("normalizeTahoeLabelFrame adjusts y below displayMinY and keeps y at or above")
func normalizeTahoeLabelFrameAdjustsOnlyWhenBelowMinY() {
    let below = CGRect(x: 100, y: -12, width: 120, height: 24)
    let adjusted = normalizeTahoeLabelFrame(below, displayMinY: 0)

    #expect(adjusted == CGRect(x: 100, y: 37, width: 120, height: 24))

    let atMinY = CGRect(x: 100, y: 0, width: 120, height: 24)
    let aboveMinY = CGRect(x: 100, y: 45, width: 120, height: 24)

    #expect(normalizeTahoeLabelFrame(atMinY, displayMinY: 0) == atMinY)
    #expect(normalizeTahoeLabelFrame(aboveMinY, displayMinY: 0) == aboveMinY)
}

@Test("axRectToCocoa converts Quartz top-left rect to Cocoa bottom-left rect")
func axRectToCocoaConvertsCoordinates() {
    let quartz = CGRect(x: 120, y: 80, width: 200, height: 40)
    let cocoa = axRectToCocoa(quartz, primaryScreenHeight: 1080)

    #expect(cocoa == CGRect(x: 120, y: 960, width: 200, height: 40))
}

@Test("pillOverlaySize covers the native label (width + 12) and grows with fitting size")
func pillOverlaySizeCoversNativeLabel() {
    let pillFrame = CGRect(x: 0, y: 0, width: 120, height: 24)

    let covered = pillOverlaySize(fitting: CGSize(width: 60, height: 20), pillFrame: pillFrame)
    #expect(covered.width == 132)
    #expect(covered.height == 28)

    let contentWider = pillOverlaySize(fitting: CGSize(width: 300, height: 26), pillFrame: pillFrame)
    #expect(contentWider.width == 300)
    #expect(contentWider.height == 28)
}

@Test("preciseLabelFrame prefers the AXStaticText child horizontally and falls back to the button frame")
func preciseLabelFramePrefersTextChildWithFallback() {
    let buttonFrame = CGRect(x: 90, y: 100, width: 120, height: 24)
    let textFrame = CGRect(x: 96, y: 104, width: 96, height: 16)

    let merged = preciseLabelFrame(buttonFrame: buttonFrame, textFrame: textFrame)
    #expect(merged == CGRect(x: 96, y: 100, width: 96, height: 24))

    // Fallbacks: no text child, or a bogus child frame far from the button.
    #expect(preciseLabelFrame(buttonFrame: buttonFrame, textFrame: nil) == buttonFrame)
    #expect(
        preciseLabelFrame(buttonFrame: buttonFrame, textFrame: CGRect(x: 500, y: 900, width: 40, height: 10))
            == buttonFrame
    )
}

@Test("isNearScreenCorner detects points within 24pt of corners and ignores center")
func isNearScreenCornerChecksAllCorners() {
    let screens = [CGRect(x: 0, y: 0, width: 1920, height: 1080)]

    #expect(isNearScreenCorner(CGPoint(x: 10, y: 10), screens: screens))
    #expect(isNearScreenCorner(CGPoint(x: 1900, y: 20), screens: screens))
    #expect(isNearScreenCorner(CGPoint(x: 24, y: 1056), screens: screens))
    #expect(isNearScreenCorner(CGPoint(x: 1915, y: 1075), screens: screens))

    #expect(!isNearScreenCorner(CGPoint(x: 960, y: 540), screens: screens))
}

@Test("resolveDesktopIndex matches positionally across locales and falls back when counts differ")
func resolveDesktopIndexPositionalAndFallback() {
    let d1 = Space(id: 1, uuid: "D1", type: 0)
    let fullscreen = Space(id: 2, uuid: "FS1", type: 4)
    let d2 = Space(id: 3, uuid: "D2", type: 0)
    let display = makeDisplay("DISP-A", current: 1, spaces: [d1, fullscreen, d2])

    // Positional match: skips fullscreen space and ignores localized title text.
    #expect(resolveDesktopIndex(buttonIndex: 0, totalButtons: 3, title: "Bureau 1", display: display) == 0)
    #expect(resolveDesktopIndex(buttonIndex: 1, totalButtons: 3, title: "Safari", display: display) == nil)
    #expect(resolveDesktopIndex(buttonIndex: 2, totalButtons: 3, title: "Escritorio 2", display: display) == 1)

    // Fallback: button count differs from spaces count, parses localized desktop number.
    #expect(resolveDesktopIndex(buttonIndex: 0, totalButtons: 2, title: "Schreibtisch 2", display: display) == 1)
    #expect(resolveDesktopIndex(buttonIndex: 0, totalButtons: 2, title: "Safari", display: display) == nil)
}

@Test("buildMissionControlPills maps named groups to Cocoa pills and omits unnamed groups")
func buildMissionControlPillsMapsNamedAndOmitsUnnamed() {
    let url = tempConfigURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let d1 = Space(id: 1, uuid: "D1", type: 0)
    let d2 = Space(id: 2, uuid: "D2", type: 0)
    let display = makeDisplay("DISP-A", current: 1, spaces: [d1, d2])
    let displays = [display]

    let store = GroupStore(fileURL: url)
    store.setMeta(GroupMeta(name: "Trabajo", emoji: "💼"), forGroup: 0, displays: displays)

    let labels = [
        MissionControlLabel(
            displayUUID: "DISP-A",
            desktopIndex: 0,
            frame: CGRect(x: 100, y: 40, width: 140, height: 24),
            isSelected: true
        ),
        MissionControlLabel(
            displayUUID: "DISP-A",
            desktopIndex: 1,
            frame: CGRect(x: 260, y: 40, width: 140, height: 24),
            isSelected: false
        ),
    ]

    let pills = buildMissionControlPills(
        labels: labels,
        displays: displays,
        store: store,
        primaryScreenHeight: 1080
    )

    #expect(pills == [
        MissionControlPill(
            frame: CGRect(x: 100, y: 1016, width: 140, height: 24),
            emoji: "💼",
            name: "Trabajo",
            isSelected: true
        ),
    ])
}
