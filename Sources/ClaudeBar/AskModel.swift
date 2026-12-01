import AppKit
import Foundation

@MainActor
final class AskModel: ObservableObject {
    enum Status: Equatable {
        case idle
        case thinking
        case answering
        case done
        case failed(String)
    }

    @Published var prompt = ""
    @Published var response = ""
    @Published var status: Status = .idle
    @Published var lastAction: QuickAction = .ask
    @Published var showingKeySheet = false

    private var task: Task<Void, Never>?

    var isBusy: Bool { status == .thinking || status == .answering }

    /// Runs a quick action. Clipboard actions read the current clipboard text.
    func run(_ action: QuickAction) {
        lastAction = action
        if action == .ask {
            let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                fail("Type a question first, then press Ask or Command-Return.")
                return
            }
            start(prompt: action.prompt(for: trimmed))
            return
        }
        guard let clipboard = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !clipboard.isEmpty else {
            fail("The clipboard has no text. Copy some text first (Command-C), then tap \(action.title) again.")
            return
        }
        prompt = clipboard
        start(prompt: action.prompt(for: clipboard))
    }

    func stop() {
        task?.cancel()
        task = nil
        if isBusy { status = response.isEmpty ? .idle : .done }
    }

    func copyResponse() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(response, forType: .string)
        announce("Answer copied to the clipboard.")
    }

    private func start(prompt: String) {
        task?.cancel()
        guard let key = KeychainStore.resolveAPIKey() else {
            fail(ClaudeError.missingAPIKey.localizedDescription)
            showingKeySheet = true
            return
        }
        response = ""
        status = .thinking
        announce("Asking Claude.")

        let client = ClaudeClient(apiKey: key)
        task = Task { [weak self] in
            do {
                for try await chunk in client.streamReply(system: QuickAction.systemPrompt, prompt: prompt) {
                    guard let self else { return }
                    self.status = .answering
                    self.response += chunk
                }
                guard let self, !Task.isCancelled else { return }
                self.status = .done
                self.announce("Claude finished answering.")
            } catch is CancellationError {
                return
            } catch let error as URLError where error.code == .cancelled {
                return
            } catch {
                guard let self else { return }
                // A refusal means any partial text is incomplete, so drop it.
                if case ClaudeError.refused = error { self.response = "" }
                self.fail(error.localizedDescription)
            }
        }
    }

    private func fail(_ message: String) {
        status = .failed(message)
        announce(message)
    }

    /// Lets VoiceOver users hear progress without moving focus.
    private func announce(_ message: String) {
        guard let element = NSApp.keyWindow ?? NSApp.windows.first else { return }
        NSAccessibility.post(
            element: element,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ]
        )
    }
}
