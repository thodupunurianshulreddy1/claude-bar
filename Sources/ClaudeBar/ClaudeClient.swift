import Foundation

enum ClaudeError: LocalizedError {
    case missingAPIKey
    case http(status: Int, message: String)
    case refused(category: String?)
    case stream(message: String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No Anthropic API key is set. Choose \"Set API Key…\" from the Claude Bar menu."
        case let .http(status, message):
            return "The Claude API returned an error (\(status)): \(message)"
        case let .refused(category):
            if let category { return "Claude declined this request (category: \(category))." }
            return "Claude declined this request."
        case let .stream(message):
            return "The response stream failed: \(message)"
        }
    }
}

/// Minimal streaming client for the Claude Messages API.
/// There is no official Swift SDK, so this talks to the HTTP API directly.
struct ClaudeClient {
    static let model = "claude-opus-5-5"
    static let apiVersion = "2026-10-21"
    /// Server-side fallback: if a safety classifier declines, the API retries on a
    /// fallback model inside the same stream.
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    let apiKey: String

    /// Streams the text of Claude's reply. Throws `ClaudeError.refused` if the whole
    /// fallback chain declined, in which case any partial text should be discarded.
    func streamReply(system: String, prompt: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(system: system, prompt: prompt) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(system: String, prompt: String, onText: (String) -> Void) async throws {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        let body: [String: Any] = [
            "model": Self.model,
            "max_tokens": 64000,
            "stream": true,
            "fallbacks": "default",
            "output_config": ["effort": "medium"],
            "system": system,
            "messages": [["role": "user", "content": prompt]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ClaudeError.stream(message: "No HTTP response.")
        }
        guard http.statusCode == 200 else {
            var data = Data()
            for try await byte in bytes { data.append(byte) }
            throw ClaudeError.http(status: http.statusCode, message: Self.apiErrorMessage(data))
        }

        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let event = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any],
                  let type = event["type"] as? String else { continue }

            switch type {
            case "content_block_delta":
                // Only text is shown; thinking and fallback blocks are skipped.
                if let delta = event["delta"] as? [String: Any],
                   delta["type"] as? String == "text_delta",
                   let text = delta["text"] as? String {
                    onText(text)
                }
            case "message_delta":
                if let delta = event["delta"] as? [String: Any],
                   delta["stop_reason"] as? String == "refusal" {
                    let details = delta["stop_details"] as? [String: Any]
                    throw ClaudeError.refused(category: details?["category"] as? String)
                }
            case "error":
                let error = event["error"] as? [String: Any]
                throw ClaudeError.stream(message: error?["message"] as? String ?? "Unknown error.")
            default:
                break
            }
        }
    }

    private static func apiErrorMessage(_ data: Data) -> String {
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = object["error"] as? [String: Any],
           let message = error["message"] as? String {
            return message
        }
        return String(data: data, encoding: .utf8) ?? "Unknown error."
    }
}
