import AppKit

/// Puts a "Claude" button in the Touch Bar's Control Strip (the system area on the right,
/// next to volume and brightness) so it's there in every app.
///
/// macOS has no public API for this. Like other Touch Bar tools (MTMR, Pock), this uses
/// private AppKit and DFRFoundation calls, looked up at runtime. If a future macOS removes
/// them, every call here fails safely and the menu bar item and keyboard shortcut still work.
@MainActor
final class SystemTouchBar: NSObject, NSTouchBarDelegate {
    static let trayIdentifier = NSTouchBarItem.Identifier("local.claudebar.controlstrip")

    private let onAction: (QuickAction) -> Void
    private var trayItem: NSCustomTouchBarItem?
    private lazy var modalBar: NSTouchBar = {
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = QuickAction.allCases.map(Self.identifier(for:))
        return bar
    }()

    private(set) var isInstalled = false

    init(onAction: @escaping (QuickAction) -> Void) {
        self.onAction = onAction
        super.init()
    }

    /// Adds the Claude button to the Control Strip. Returns false if the private API is missing.
    @discardableResult
    func install() -> Bool {
        let item = NSCustomTouchBarItem(identifier: Self.trayIdentifier)
        let button = ClosureButton(title: "Claude") { [weak self] in self?.presentActions() }
        button.image = NSImage(systemSymbolName: "sparkle", accessibilityDescription: nil)
        button.imagePosition = .imageLeading
        button.setAccessibilityLabel("Claude Bar")
        button.setAccessibilityHelp("Shows Claude actions on the Touch Bar.")
        item.view = button
        item.customizationLabel = "Claude Bar"
        trayItem = item

        guard Private.addSystemTrayItem(item) else { return false }
        Private.setShowsCloseBoxWhenFrontmost(true)
        isInstalled = Private.setControlStripPresence(Self.trayIdentifier, true)
        return isInstalled
    }

    func uninstall() {
        guard isInstalled else { return }
        Private.setControlStripPresence(Self.trayIdentifier, false)
        if let trayItem { Private.removeSystemTrayItem(trayItem) }
        isInstalled = false
    }

    /// Expands the Touch Bar to show Ask, Explain, Summarize and Improve.
    func presentActions() {
        Private.presentSystemModal(modalBar, trayIdentifier: Self.trayIdentifier)
    }

    private func dismissActions() {
        Private.minimizeSystemModal(modalBar)
    }

    // MARK: NSTouchBarDelegate

    nonisolated static func identifier(for action: QuickAction) -> NSTouchBarItem.Identifier {
        NSTouchBarItem.Identifier("local.claudebar.system.\(action.rawValue)")
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard let action = QuickAction.allCases.first(where: { Self.identifier(for: $0) == identifier }) else {
            return nil
        }
        return TouchBarButtons.item(for: action, identifier: identifier) { [weak self] in
            self?.dismissActions()
            self?.onAction(action)
        }
    }
}

/// Runtime lookups of the private Touch Bar APIs.
private enum Private {
    private static let dfrFoundation = dlopen(
        "/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY
    )

    private static func symbol(_ name: String) -> UnsafeMutableRawPointer? {
        guard let dfrFoundation else { return nil }
        return dlsym(dfrFoundation, name)
    }

    private static func callClassMethod(_ cls: AnyClass, _ selectors: [String], _ arg1: Any, _ arg2: Any? = nil) -> Bool {
        let target = cls as AnyObject
        for name in selectors {
            let selector = NSSelectorFromString(name)
            guard target.responds(to: selector) else { continue }
            if let arg2 {
                _ = target.perform(selector, with: arg1, with: arg2)
            } else {
                _ = target.perform(selector, with: arg1)
            }
            return true
        }
        return false
    }

    static func addSystemTrayItem(_ item: NSTouchBarItem) -> Bool {
        callClassMethod(NSTouchBarItem.self, ["addSystemTrayItem:"], item)
    }

    @discardableResult
    static func removeSystemTrayItem(_ item: NSTouchBarItem) -> Bool {
        callClassMethod(NSTouchBarItem.self, ["removeSystemTrayItem:"], item)
    }

    @discardableResult
    static func presentSystemModal(_ bar: NSTouchBar, trayIdentifier: NSTouchBarItem.Identifier) -> Bool {
        callClassMethod(
            NSTouchBar.self,
            ["presentSystemModalTouchBar:systemTrayItemIdentifier:",
             "presentSystemModalFunctionBar:systemTrayItemIdentifier:"],
            bar, trayIdentifier.rawValue as NSString
        )
    }

    @discardableResult
    static func minimizeSystemModal(_ bar: NSTouchBar) -> Bool {
        callClassMethod(
            NSTouchBar.self,
            ["minimizeSystemModalTouchBar:", "minimizeSystemModalFunctionBar:"],
            bar
        )
    }

    private typealias SetPresence = @convention(c) (CFString, Bool) -> Void
    private typealias SetBool = @convention(c) (Bool) -> Void

    @discardableResult
    static func setControlStripPresence(_ identifier: NSTouchBarItem.Identifier, _ present: Bool) -> Bool {
        guard let pointer = symbol("DFRElementSetControlStripPresenceForIdentifier") else { return false }
        unsafeBitCast(pointer, to: SetPresence.self)(identifier.rawValue as CFString, present)
        return true
    }

    static func setShowsCloseBoxWhenFrontmost(_ shows: Bool) {
        guard let pointer = symbol("DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        unsafeBitCast(pointer, to: SetBool.self)(shows)
    }
}
