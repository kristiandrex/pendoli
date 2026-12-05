import AppKit
import Combine
import ServiceManagement
import SwiftUI

private enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            fputs("Login item update failed: \(error.localizedDescription)\n", stderr)
        }
    }
}

final class AppUIState: ObservableObject {
    @Published var displays: [Display]
    @Published var activeGroup: Int

    init(displays: [Display], activeGroup: Int) {
        self.displays = displays
        self.activeGroup = activeGroup
    }

    var groupCount: Int {
        max(1, displays.map { d in d.desktops.count }.max() ?? 1)
    }
}

struct SettingsView: View {
    @ObservedObject var store: GroupStore
    @ObservedObject var uiState: AppUIState

    @State private var launchAtLogin: Bool = LoginItem.isEnabled

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: launchAtLoginBinding)
                Toggle("Show menu bar icon", isOn: showMenuBarIconBinding)
            } header: {
                Text("General")
            } footer: {
                if !store.showMenuBarIcon {
                    Text("Reopen pendoli from Applications or Spotlight to access Settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Behavior") {
                Toggle("Sync fullscreen apps", isOn: syncFullscreenBinding)
                Toggle("Show names in Mission Control", isOn: showNamesInMissionControlBinding)
            }

            Section("Desktop Groups") {
                ForEach(0..<uiState.groupCount, id: \.self) { index in
                    DesktopGroupRow(index: index, store: store, displays: uiState.displays)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 400, height: 430)
        .onAppear {
            launchAtLogin = LoginItem.isEnabled
        }
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin },
            set: { value in
                LoginItem.setEnabled(value)
                launchAtLogin = LoginItem.isEnabled
            }
        )
    }

    private var showMenuBarIconBinding: Binding<Bool> {
        Binding(
            get: { store.showMenuBarIcon },
            set: { value in store.showMenuBarIcon = value }
        )
    }

    private var syncFullscreenBinding: Binding<Bool> {
        Binding(
            get: { store.syncFullscreen },
            set: { value in store.syncFullscreen = value }
        )
    }

    private var showNamesInMissionControlBinding: Binding<Bool> {
        Binding(
            get: { store.showNamesInMissionControl },
            set: { value in store.showNamesInMissionControl = value }
        )
    }
}

private struct DesktopGroupRow: View {
    let index: Int
    @ObservedObject var store: GroupStore
    let displays: [Display]

    @State private var name: String = ""

    private var storedMeta: GroupMeta {
        store.meta(forGroup: index, displays: displays)
    }

    var body: some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 20, alignment: .trailing)

            EmojiPickerButton(emoji: storedMeta.emoji) { newEmoji in
                var meta = storedMeta
                meta.emoji = newEmoji
                store.setMeta(meta, forGroup: index, displays: displays)
            }
            .frame(width: 40, height: 24)

            TextField("", text: $name, prompt: Text("Desktop \(index + 1)"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
        }
        .onAppear {
            name = storedMeta.name
        }
        .onChange(of: storedMeta.name) { _, updated in
            if updated != name {
                name = updated
            }
        }
        .onChange(of: name) { _, updated in
            guard updated != storedMeta.name else { return }

            var meta = storedMeta
            meta.name = updated
            store.setMeta(meta, forGroup: index, displays: displays)
        }
    }
}

private struct EmojiPickerButton: NSViewRepresentable {
    let emoji: String
    let onChange: (String) -> Void

    func makeNSView(context: Context) -> EmojiPickerNSView {
        let view = EmojiPickerNSView()
        view.onChange = onChange
        view.emoji = emoji

        return view
    }

    func updateNSView(_ nsView: EmojiPickerNSView, context: Context) {
        nsView.onChange = onChange
        nsView.emoji = emoji
    }
}

private final class EmojiPickerNSView: NSView, NSTextInputClient {
    var onChange: ((String) -> Void)?

    var emoji: String = "" {
        didSet {
            guard oldValue != emoji else { return }
            updateButtonAppearance()
        }
    }

    private let button = NSButton()

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureButton()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureButton()
    }

    private func configureButton() {
        button.bezelStyle = .rounded
        button.isBordered = true
        button.setButtonType(.momentaryPushIn)
        button.refusesFirstResponder = true
        button.target = self
        button.action = #selector(openEmojiPicker)
        button.toolTip = "Choose emoji (right-click to clear)"
        button.translatesAutoresizingMaskIntoConstraints = false

        addSubview(button)

        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.topAnchor.constraint(equalTo: topAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        updateButtonAppearance()
    }

    private func updateButtonAppearance() {
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty {
            button.title = ""
            button.image = NSImage(systemSymbolName: "face.smiling", accessibilityDescription: "Choose emoji")
            button.contentTintColor = .secondaryLabelColor
            button.menu = nil
        } else {
            button.title = trimmed
            button.image = nil
            button.contentTintColor = nil

            let contextMenu = NSMenu()
            let clearItem = NSMenuItem(title: "Clear Emoji", action: #selector(clearEmoji), keyEquivalent: "")
            clearItem.target = self
            contextMenu.addItem(clearItem)
            button.menu = contextMenu
        }
    }

    @objc private func openEmojiPicker() {
        window?.makeFirstResponder(self)

        DispatchQueue.main.async {
            NSApp.orderFrontCharacterPalette(nil)
        }
    }

    @objc private func clearEmoji() {
        emoji = ""
        onChange?("")
    }

    override func keyDown(with event: NSEvent) {
        interpretKeyEvents([event])
    }

    override func deleteBackward(_ sender: Any?) {
        clearEmoji()
    }

    // MARK: - NSTextInputClient

    func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? String) ?? (string as? NSAttributedString)?.string ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return }

        let selected = String(first)
        emoji = selected
        onChange?(selected)
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {}

    func unmarkText() {}

    func selectedRange() -> NSRange {
        NSRange(location: 0, length: 0)
    }

    func markedRange() -> NSRange {
        NSRange(location: NSNotFound, length: 0)
    }

    func hasMarkedText() -> Bool {
        false
    }

    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        nil
    }

    func validAttributesForMarkedText() -> [NSAttributedString.Key] {
        []
    }

    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let window else { return .zero }

        let rectInWindow = convert(bounds, to: nil)
        return window.convertToScreen(rectInWindow)
    }

    func characterIndex(for point: NSPoint) -> Int {
        0
    }
}

final class SettingsWindowController {
    private let store: GroupStore
    private let uiState: AppUIState
    private var window: NSWindow?

    init(store: GroupStore, uiState: AppUIState) {
        self.store = store
        self.uiState = uiState
    }

    func show() {
        if window == nil {
            let rootView = SettingsView(store: store, uiState: uiState)
            let hosting = NSHostingController(rootView: rootView)
            let created = NSWindow(contentViewController: hosting)

            created.title = "pendoli Settings"
            created.styleMask = [.titled, .closable]
            created.isReleasedWhenClosed = false
            created.center()

            window = created
        }

        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
