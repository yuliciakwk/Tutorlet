import Foundation

enum ClaudeError: LocalizedError {
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .badResponse(let details): "Claude returned an error: \(details)"
        }
    }
}

// Measures how long something took, for the timing lines in the Xcode console.
enum Stopwatch {
    static func seconds(since start: ContinuousClock.Instant) -> String {
        let elapsed = ContinuousClock.now - start
        let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        return String(format: "%.1fs", seconds)
    }
}

enum ClaudeClient {
    // nonisolated: plain text constants, safe to read from anywhere (they're default arguments below).
    nonisolated static let mainModel = "claude-sonnet-5-5"     // writing lessons and pages
    nonisolated static let fastModel = "claude-haiku-5-5"      // small jobs, like the design brief

    // What we send to Claude
    private struct Message: Encodable {
        let role: String
        let content: String
    }

    // Marks text that's the same on every request, so Claude can reuse it for a few minutes.
    private struct CacheControl: Encodable {
        let type = "ephemeral"
    }

    // The system prompt is sent as a block so it can carry the cache marker.
    private struct SystemBlock: Encodable {
        let type = "text"
        let text: String
        let cache_control: CacheControl?
    }

    // How hard Claude thinks before writing: "low", "medium" or "high". nil = the model's
    // default (high). Thinking is billed as written tokens, so small jobs use less.
    private struct OutputConfig: Encodable {
        let effort: String
    }

    private struct Body: Encodable {
        let model: String
        let max_tokens: Int
        let system: [SystemBlock]
        let messages: [Message]
        let output_config: OutputConfig?
    }

    // What Claude sends back
    private struct Reply: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }
        // How much text was new, read from the cache, or written: useful for checking caching works.
        struct Usage: Decodable {
            let input_tokens: Int?
            let cache_creation_input_tokens: Int?
            let cache_read_input_tokens: Int?
            let output_tokens: Int?
        }
        let content: [Block]
        let usage: Usage?
        let stop_reason: String?
    }

    // Sends the instructions once with a tiny reply, so requests sent together right after can
    // read them from the cache. Never throws: a failed warm-up only means no saving.
    static func warm(system: String, model: String = ClaudeClient.mainModel, needed: Bool = true) async {
        guard needed else { return }
        _ = try? await ask(system: system, prompt: "Reply with OK.", maxTokens: 5, timeout: 30,
                           model: model, effort: "low", label: "cache warm-up")
    }

    static func ask(system: String, prompt: String, maxTokens: Int = 1500, timeout: TimeInterval = 60,
                    model: String = ClaudeClient.mainModel, effort: String? = nil,
                    label: String = "request") async throws -> String {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("Bearer \(Secrets.anthropicKey)", forHTTPHeaderField: "Authorization")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        // The system prompt is identical for every step of a pack, so it's the part worth caching.
        let body = Body(model: model,
                        max_tokens: maxTokens,
                        system: [SystemBlock(text: system, cache_control: CacheControl())],
                        messages: [Message(role: "user", content: prompt)],
                        output_config: effort.map { OutputConfig(effort: $0) })
        request.httpBody = try JSONEncoder().encode(body)

        let started = ContinuousClock.now
        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            #if DEBUG
            print("⏱ \(label): failed after \(Stopwatch.seconds(since: started))")
            #endif
            throw ClaudeError.badResponse(String(data: data, encoding: .utf8) ?? "Unknown error")
        }

        let reply = try JSONDecoder().decode(Reply.self, from: data)

        #if DEBUG
        let usage = reply.usage
        print("⏱ \(label): \(Stopwatch.seconds(since: started)) · \(usage?.output_tokens ?? 0) written · \(usage?.cache_read_input_tokens ?? 0) from cache · \(usage?.input_tokens ?? 0) new")
        #endif

        #if DEBUG
        if reply.stop_reason == "max_tokens" {
            print("⚠️ \(label): the reply was cut off at \(maxTokens) tokens")
        }
        #endif
        let text = reply.content.compactMap { $0.text }.joined()
        guard !text.isEmpty else { throw ClaudeError.badResponse("Empty reply") }
        return text
    }
}
