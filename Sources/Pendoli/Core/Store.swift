import Combine
import Foundation

struct GroupMeta: Codable, Equatable {
    var name: String
    var emoji: String

    var isEmpty: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && emoji.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func displayLabel(fallbackIndex: Int) -> String {
        let trimmedEmoji = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmedName.isEmpty ? "Desktop \(fallbackIndex + 1)" : trimmedName

        return trimmedEmoji.isEmpty ? resolvedName : "\(trimmedEmoji) \(resolvedName)"
    }
}

struct AppConfig: Codable, Equatable {
    var syncFullscreen = true
    var showNamesInMissionControl = true
    var showMenuBarIcon = true
    var spaceGroups: [String: GroupMeta] = [:]

    init(
        syncFullscreen: Bool = true,
        showNamesInMissionControl: Bool = true,
        showMenuBarIcon: Bool = true,
        spaceGroups: [String: GroupMeta] = [:]
    ) {
        self.syncFullscreen = syncFullscreen
        self.showNamesInMissionControl = showNamesInMissionControl
        self.showMenuBarIcon = showMenuBarIcon
        self.spaceGroups = spaceGroups
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.syncFullscreen = try container.decodeIfPresent(Bool.self, forKey: .syncFullscreen) ?? true
        self.showNamesInMissionControl = try container.decodeIfPresent(Bool.self, forKey: .showNamesInMissionControl) ?? true
        self.showMenuBarIcon = try container.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
        self.spaceGroups = try container.decodeIfPresent([String: GroupMeta].self, forKey: .spaceGroups) ?? [:]
    }
}

func stableSpaceKey(display: Display, space: Space) -> String {
    space.uuid.isEmpty ? "\(display.uuid):primary" : space.uuid
}

func groupSpaceKeys(group: Int, displays: [Display]) -> [String] {
    displays.compactMap { display in
        let desktops = display.desktops
        guard group >= 0, group < desktops.count else { return nil }

        return stableSpaceKey(display: display, space: desktops[group])
    }
}

final class GroupStore: ObservableObject {
    @Published private(set) var config: AppConfig

    var onChange: (() -> Void)?

    private let fileURL: URL

    static var defaultFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")

        return appSupport
            .appendingPathComponent("pendoli", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    init(fileURL: URL = GroupStore.defaultFileURL) {
        self.fileURL = fileURL
        self.config = GroupStore.load(from: fileURL)
    }

    var syncFullscreen: Bool {
        get { config.syncFullscreen }
        set {
            guard config.syncFullscreen != newValue else { return }

            config.syncFullscreen = newValue
            save()
            onChange?()
        }
    }

    var showNamesInMissionControl: Bool {
        get { config.showNamesInMissionControl }
        set {
            guard config.showNamesInMissionControl != newValue else { return }

            config.showNamesInMissionControl = newValue
            save()
            onChange?()
        }
    }

    var showMenuBarIcon: Bool {
        get { config.showMenuBarIcon }
        set {
            guard config.showMenuBarIcon != newValue else { return }

            config.showMenuBarIcon = newValue
            save()
            onChange?()
        }
    }

    func meta(forGroup group: Int, displays: [Display]) -> GroupMeta {
        for key in groupSpaceKeys(group: group, displays: displays) {
            if let existing = config.spaceGroups[key] {
                return existing
            }
        }

        return GroupMeta(name: "", emoji: "")
    }

    func label(forGroup group: Int, displays: [Display]) -> String {
        meta(forGroup: group, displays: displays).displayLabel(fallbackIndex: group)
    }

    func setMeta(_ meta: GroupMeta, forGroup group: Int, displays: [Display]) {
        let keys = groupSpaceKeys(group: group, displays: displays)
        guard !keys.isEmpty else { return }

        if meta.isEmpty {
            for key in keys {
                config.spaceGroups.removeValue(forKey: key)
            }
        } else {
            for key in keys {
                config.spaceGroups[key] = meta
            }
        }

        save()
        onChange?()
    }

    private func save() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        guard let data = try? encoder.encode(config) else { return }

        try? data.write(to: fileURL, options: .atomic)
    }

    private static func load(from url: URL) -> AppConfig {
        guard
            let data = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode(AppConfig.self, from: data)
        else {
            return AppConfig()
        }

        return decoded
    }
}
