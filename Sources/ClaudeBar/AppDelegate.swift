import AppKit
import Carbon
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = AskModel()
    private lazy var panel = AskPanel(model: model)
    private lazy var systemTouchBar = SystemTouchBar { [weak self] action in self?.perform(action) }
    private var statusItem: NSStatusItem?
    private var hotKey: HotKey?
    private var launchAtLoginItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.makeMainMenu()
        setUpStatusItem()

        // Control-Option-Space opens the panel from any app.
        hotKey = HotKey(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey)) { [weak self] in
            self?.showPanel()
        }

        if !systemTouchBar.install() {
            NSLog("Claude Bar: the Touch Bar Control Strip API isn't available; use the menu bar or Control-Option-Space.")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        systemTouchBar.uninstall()
    }

    // MARK: Actions

    private func perform(_ action: QuickAction) {
        showPanel()
        if action != .ask { model.run(action) }
    }

    @objc private func showPanel() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func menuAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let action = QuickAction(rawValue: raw) else { return }
        perform(action)
    }

    @objc private func setAPIKey() {
        showPanel()
        model.showingKeySheet = true
    }

    @objc private func showTouchBarActions() {
        systemTouchBar.presentActions()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change Open at Login"
            alert.informativeText = "\(error.localizedDescription)\n\nMove Claude Bar.app to your Applications folder and try again."
            alert.runModal()
        }
    }

    // MARK: Menus

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Claude Bar")
        item.button?.setAccessibilityLabel("Claude Bar")

        let menu = NSMenu()
        menu.delegate = self
        let ask = NSMenuItem(title: "Ask Claude…", action: #selector(showPanel), keyEquivalent: " ")
        ask.keyEquivalentModifierMask = [.control, .option]
        ask.target = self
        menu.addItem(ask)

        for action in QuickAction.allCases where action.usesClipboard {
            let menuItem = NSMenuItem(title: action.longTitle.prefix(1).uppercased() + action.longTitle.dropFirst(),
                                      action: #selector(menuAction(_:)), keyEquivalent: "")
            menuItem.representedObject = action.rawValue
            menuItem.target = self
            menuItem.image = NSImage(systemSymbolName: action.symbolName, accessibilityDescription: nil)
            menu.addItem(menuItem)
        }

        menu.addItem(.separator())
        let touchBar = NSMenuItem(title: "Show Actions on Touch Bar", action: #selector(showTouchBarActions), keyEquivalent: "")
        touchBar.target = self
        touchBar.tag = 1
        menu.addItem(touchBar)
        let key = NSMenuItem(title: "Set API Key…", action: #selector(setAPIKey), keyEquivalent: "")
        key.target = self
        menu.addItem(key)
        let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        menu.addItem(login)
        launchAtLoginItem = login

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Claude Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        launchAtLoginItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.item(withTag: 1)?.isHidden = !systemTouchBar.isInstalled
    }

    /// An app without a Dock icon still needs an Edit menu, or Cut, Copy, Paste and
    /// Select All shortcuts won't work in the panel's text fields.
    private static func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "Quit Claude Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        window.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowItem.submenu = window
        main.addItem(windowItem)

        return main
    }
}
