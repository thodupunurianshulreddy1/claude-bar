import SwiftUI

struct AskView: View {
    @ObservedObject var model: AskModel
    @FocusState private var promptFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            promptEditor
            actionRow
            Divider()
            statusLine
            responseArea
        }
        .padding(16)
        .frame(minWidth: 420, idealWidth: 520, minHeight: 360, idealHeight: 480)
        .onAppear { promptFocused = true }
        .sheet(isPresented: $model.showingKeySheet) {
            APIKeySheet(isPresented: $model.showingKeySheet)
        }
    }

    private var promptEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Your question")
                .font(.headline)
                .accessibilityHidden(true)
            TextEditor(text: $model.prompt)
                .font(.body)
                .frame(minHeight: 70, maxHeight: 120)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
                .focused($promptFocused)
                .accessibilityLabel("Question for Claude")
                .accessibilityHint("Type a question, then press Command-Return to ask.")
        }
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            ForEach(QuickAction.allCases) { action in
                Button {
                    model.run(action)
                } label: {
                    Label(action.title, systemImage: action.symbolName)
                }
                .keyboardShortcut(action == .ask ? KeyboardShortcut(.return, modifiers: .command) : nil)
                .disabled(model.isBusy)
                .accessibilityLabel(action.longTitle)
                .help(action.longTitle)
            }
            Spacer()
            if model.isBusy {
                Button("Stop", role: .cancel) { model.stop() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .accessibilityLabel("Stop Claude's answer")
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        HStack(spacing: 6) {
            switch model.status {
            case .idle:
                Text("Ask a question, or copy text and choose Explain, Summarize or Improve.")
                    .foregroundStyle(.secondary)
            case .thinking:
                ProgressView().controlSize(.small)
                Text("Claude is thinking…").foregroundStyle(.secondary)
            case .answering:
                ProgressView().controlSize(.small)
                Text("Claude is answering…").foregroundStyle(.secondary)
            case .done:
                Image(systemName: "checkmark.circle").foregroundStyle(.green).accessibilityHidden(true)
                Text("Done").foregroundStyle(.secondary)
                Spacer()
                Button {
                    model.copyResponse()
                } label: {
                    Label("Copy Answer", systemImage: "doc.on.doc")
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            case let .failed(message):
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).accessibilityHidden(true)
                Text(message).foregroundStyle(.primary).textSelection(.enabled)
                if case .failed = model.status, KeychainStore.resolveAPIKey() == nil {
                    Spacer()
                    Button("Set API Key…") { model.showingKeySheet = true }
                }
            }
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }

    private var responseArea: some View {
        ScrollView {
            Text(Self.render(model.response))
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(.vertical, 4)
        }
        .accessibilityLabel("Claude's answer")
    }

    /// Renders inline Markdown (bold, italics, code, links) while keeping line breaks.
    private static func render(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

/// Form state for the API key sheet. (An object rather than `@State`, which needs a
/// compiler plugin that only ships with full Xcode, not the Command Line Tools.)
final class APIKeyForm: ObservableObject {
    @Published var key = ""
    @Published var error: String?
}

struct APIKeySheet: View {
    @Binding var isPresented: Bool
    @StateObject private var form = APIKeyForm()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Anthropic API Key").font(.title3.bold())
            Text("Claude Bar stores the key in your login Keychain. Create one at console.anthropic.com.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            SecureField("sk-ant-…", text: $form.key)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("API key")
                .onSubmit(save)
            if let error = form.error {
                Text(error).foregroundStyle(.red)
            }
            HStack {
                if KeychainStore.readAPIKey() != nil {
                    Button("Remove Saved Key", role: .destructive) {
                        KeychainStore.deleteAPIKey()
                        isPresented = false
                    }
                }
                Spacer()
                Button("Cancel", role: .cancel) { isPresented = false }
                    .keyboardShortcut(.escape, modifiers: [])
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(form.key.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func save() {
        let trimmed = form.key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if KeychainStore.saveAPIKey(trimmed) {
            isPresented = false
        } else {
            form.error = "Couldn't save the key to the Keychain."
        }
    }
}
