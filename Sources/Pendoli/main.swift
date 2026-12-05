import AppKit
import ApplicationServices
import Foundation

private func checkAccessibility() -> Bool {
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary

    if AXIsProcessTrustedWithOptions(options) {
        return true
    }

    fputs("Accessibility permission required: enable your terminal in System Settings > Privacy & Security > Accessibility.\n", stderr)

    return false
}

private func setupMainMenu() {
    let mainMenu = NSMenu()

    let appMenuItem = NSMenuItem()
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    appMenu.addItem(.separator())
    appMenu.addItem(withTitle: "Quit pendoli", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appMenuItem.submenu = appMenu
    mainMenu.addItem(appMenuItem)

    let editMenuItem = NSMenuItem()
    let editMenu = NSMenu(title: "Edit")
    editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")

    let redoItem = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
    redoItem.keyEquivalentModifierMask = [.command, .shift]
    editMenu.addItem(redoItem)

    editMenu.addItem(.separator())
    editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editMenu.addItem(.separator())

    let emojiItem = NSMenuItem(
        title: "Emoji & Symbols",
        action: #selector(NSApplication.orderFrontCharacterPalette(_:)),
        keyEquivalent: " "
    )
    emojiItem.keyEquivalentModifierMask = [.command, .control]
    editMenu.addItem(emojiItem)

    editMenuItem.submenu = editMenu
    mainMenu.addItem(editMenuItem)

    NSApp.mainMenu = mainMenu
}

// Connects the optional macOS UI layer (Menu Bar, Settings, HUD, Mission Control)
// to the UI-free SyncEngine.
private final class AppUI {
    private let engine: SyncEngine
    private let uiState: AppUIState
    private let settingsWindow: SettingsWindowController
    private let hud = HUDController()
    private let missionControl: MissionControlMonitor
    private var menuBar: MenuBarController?

    init(engine: SyncEngine) {
        self.engine = engine
        self.uiState = AppUIState(displays: engine.displays, activeGroup: engine.activeGroup)
        self.settingsWindow = SettingsWindowController(store: engine.store, uiState: uiState)
        self.missionControl = MissionControlMonitor(
            store: engine.store,
            enabled: engine.store.showNamesInMissionControl
        )
    }

    func attach() {
        engine.store.onChange = { [weak self] in
            guard let self else { return }

            self.engine.setSyncFullscreen(self.engine.store.syncFullscreen)
            self.missionControl.setEnabled(self.engine.store.showNamesInMissionControl)
            self.menuBar?.setVisible(self.engine.store.showMenuBarIcon)
            self.menuBar?.refreshTitle()
        }

        engine.onStateChanged = { [weak self] displays, activeGroup in
            guard let self else { return }

            self.uiState.displays = displays
            self.uiState.activeGroup = activeGroup
            self.menuBar?.refreshTitle()
        }

        engine.onGroupChanged = { [weak self] group, displays in
            guard let self else { return }

            let meta = self.engine.store.meta(forGroup: group, displays: displays)
            self.hud.show(meta: meta, fallbackIndex: group)
        }

        engine.onPauseChanged = { [weak self] isPaused in
            self?.missionControl.setPaused(isPaused)
        }

        menuBar = MenuBarController(
            store: engine.store,
            uiState: uiState,
            onSelectGroup: { [weak self] group in
                self?.engine.selectGroup(group)
            },
            onOpenSettings: { [weak self] in
                self?.settingsWindow.show()
            }
        )

        missionControl.start()
    }

    func showSettings() {
        settingsWindow.show()
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private let onReopen: () -> Void

    init(onReopen: @escaping () -> Void) {
        self.onReopen = onReopen
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        onReopen()
        return true
    }
}

let args = Array(CommandLine.arguments.dropFirst())
let cmd = args.first ?? "run"

switch cmd {
case "run":
    guard checkAccessibility(), let displays = getDisplays() else { exit(1) }

    let headless = args.contains("--headless")
    let engine = SyncEngine(displays: displays)
    let app = NSApplication.shared

    if headless {
        app.setActivationPolicy(.prohibited)
        engine.start()

        withExtendedLifetime(engine) {
            app.run()
        }
    } else {
        app.setActivationPolicy(.accessory)
        setupMainMenu()

        let ui = AppUI(engine: engine)
        let delegate = AppDelegate(onReopen: { ui.showSettings() })
        app.delegate = delegate

        ui.attach()
        engine.start()

        withExtendedLifetime((engine, ui, delegate)) {
            app.run()
        }
    }

case "snapshot":
    guard let displays = getDisplays() else { exit(1) }

    printDisplays(displays, title: "Current state")

default:
    print("Usage: pendoli [run [--headless] | snapshot]")
    exit(1)
}
