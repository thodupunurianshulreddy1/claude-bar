import AppKit
import SwiftUI

/// A floating panel that stays above other windows and follows the user across Spaces.
/// When it's in front, its own Touch Bar shows the quick actions.
@MainActor
final class AskPanel: NSPanel, NSTouchBarDelegate {
    let model: AskModel

    init(model: AskModel) {
        self.model = model
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 480),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        title = "Claude Bar"
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        contentView = NSHostingView(rootView: AskView(model: model))
        setAccessibilityLabel("Claude Bar")
        center()
        setFrameAutosaveName("ClaudeBarPanel")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    // MARK: Touch Bar shown while the panel is in front

    override func makeTouchBar() -> NSTouchBar? {
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = QuickAction.allCases.map(Self.identifier(for:))
        return bar
    }

    nonisolated static func identifier(for action: QuickAction) -> NSTouchBarItem.Identifier {
        NSTouchBarItem.Identifier("local.claudebar.panel.\(action.rawValue)")
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard let action = QuickAction.allCases.first(where: { Self.identifier(for: $0) == identifier }) else {
            return nil
        }
        return TouchBarButtons.item(for: action, identifier: identifier) { [weak self] in
            self?.model.run(action)
        }
    }
}

/// Builds Touch Bar buttons with an icon, a visible title and a VoiceOver label.
@MainActor
enum TouchBarButtons {
    static func item(
        for action: QuickAction,
        identifier: NSTouchBarItem.Identifier,
        handler: @escaping () -> Void
    ) -> NSTouchBarItem {
        let button = ClosureButton(title: action.title, handler: handler)
        button.image = NSImage(systemSymbolName: action.symbolName, accessibilityDescription: nil)
        button.imagePosition = .imageLeading
        button.setAccessibilityLabel(action.longTitle)
        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = button
        item.customizationLabel = action.longTitle
        return item
    }
}

/// An NSButton that runs a closure, so Touch Bar items don't need selector plumbing.
final class ClosureButton: NSButton {
    private var handler: () -> Void = {}

    convenience init(title: String, handler: @escaping () -> Void) {
        self.init(frame: .zero)
        self.title = title
        self.bezelStyle = .rounded
        self.handler = handler
        self.target = self
        self.action = #selector(fire)
    }

    @objc private func fire() { handler() }
}
