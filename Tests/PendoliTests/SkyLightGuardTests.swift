import Foundation
import Testing

// Guards the SkyLight rules as part of `swift test`:
// - Private APIs are read-only; never rename Spaces or touch the Dock's connection.
// - All SkyLight access lives in Core/Spaces.swift (single dlopen/dlsym registry).

private let sourcesDirectory = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("Sources")

private func swiftSources() throws -> [URL] {
    guard let enumerator = FileManager.default.enumerator(at: sourcesDirectory, includingPropertiesForKeys: nil) else {
        return []
    }

    return enumerator.compactMap { element in
        let url = element as? URL

        return url?.pathExtension == "swift" ? url : nil
    }
}

private func contents(of file: URL) throws -> String {
    try String(contentsOf: file, encoding: .utf8)
}

private let forbiddenWriteSymbols = [
    "SLSSpaceSetName",
    "CGSSpaceSetName",
    "SLSSetSpaceName",
    "CGSSetSpaceName",
    "CGSNewConnection",
    "CGSConnectionByID",
]

@Test("No source references SkyLight write symbols")
func noSkyLightWriteSymbols() throws {
    var violations: [String] = []

    for file in try swiftSources() {
        let content = try contents(of: file)

        for symbol in forbiddenWriteSymbols where content.contains(symbol) {
            violations.append("\(file.lastPathComponent) references \(symbol)")
        }
    }

    #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")
}

@Test("SkyLight access stays confined to Core/Spaces.swift")
func skyLightConfinedToRegistry() throws {
    var violations: [String] = []

    for file in try swiftSources() {
        guard file.lastPathComponent != "Spaces.swift" else { continue }

        let content = try contents(of: file)

        for marker in ["dlopen(", "dlsym(", "\"SLS", "\"CGS"] where content.contains(marker) {
            violations.append("\(file.lastPathComponent) contains \(marker)")
        }
    }

    #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")
}
