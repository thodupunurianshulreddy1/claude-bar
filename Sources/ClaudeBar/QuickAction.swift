import Foundation

/// The actions offered on the Touch Bar, in the menu bar menu and in the panel.
enum QuickAction: String, CaseIterable, Identifiable {
    case ask, explain, summarize, improve

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ask: return "Ask"
        case .explain: return "Explain"
        case .summarize: return "Summarize"
        case .improve: return "Improve"
        }
    }

    var symbolName: String {
        switch self {
        case .ask: return "text.bubble"
        case .explain: return "lightbulb"
        case .summarize: return "list.bullet"
        case .improve: return "pencil.line"
        }
    }

    /// Spoken by VoiceOver and shown as the menu item title.
    var longTitle: String {
        switch self {
        case .ask: return "Ask Claude"
        case .explain: return "Explain copied text"
        case .summarize: return "Summarize copied text"
        case .improve: return "Improve writing of copied text"
        }
    }

    /// Every action except Ask works on the text currently on the clipboard.
    var usesClipboard: Bool { self != .ask }

    func prompt(for text: String) -> String {
        switch self {
        case .ask:
            return text
        case .explain:
            return "Explain the following text clearly and briefly.\n\n<text>\n\(text)\n</text>"
        case .summarize:
            return "Summarize the following text in a few short bullet points.\n\n<text>\n\(text)\n</text>"
        case .improve:
            return """
            Improve the writing of the following text: fix grammar, spelling and clarity, \
            keep the meaning and tone, and reply with only the revised text.

            <text>
            \(text)
            </text>
            """
        }
    }

    static let systemPrompt = """
    You are Claude, opened from the Touch Bar or menu bar of the user's Mac through the \
    Claude Bar app. Replies appear in a small floating panel, so keep them concise. \
    Use plain text; light Markdown such as **bold**, *italics* and `code` is fine, \
    but avoid headings and tables.
    """
}
