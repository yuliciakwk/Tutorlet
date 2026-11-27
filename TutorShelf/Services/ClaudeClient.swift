import Foundation

enum ClaudeError: LocalizedError {
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .badResponse(let details): "Claude returned an error: \(details)"
        }
    }
}

enum ClaudeClient {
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

    private struct Body: Encodable {
        let model: String
        let max_tokens: Int
        let system: [SystemBlock]
        let messages: [Message]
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
    }

    static func ask(system: String, prompt: String, maxTokens: Int = 1500, timeout: TimeInterval = 60) async throws -> String {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("Bearer \(Secrets.anthropicKey)", forHTTPHeaderField: "Authorization")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        // The system prompt is identical for every step of a pack, so it's the part worth caching.
        let body = Body(model: "claude-sonnet-5-5",
                        max_tokens: maxTokens,
                        system: [SystemBlock(text: system, cache_control: CacheControl())],
                        messages: [Message(role: "user", content: prompt)])
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ClaudeError.badResponse(String(data: data, encoding: .utf8) ?? "Unknown error")
        }

        let reply = try JSONDecoder().decode(Reply.self, from: data)

        #if DEBUG
        if let usage = reply.usage {
            print("Claude: \(usage.input_tokens ?? 0) new, \(usage.cache_read_input_tokens ?? 0) from cache, \(usage.cache_creation_input_tokens ?? 0) cached now, \(usage.output_tokens ?? 0) written")
        }
        #endif

        let text = reply.content.compactMap { $0.text }.joined()
        guard !text.isEmpty else { throw ClaudeError.badResponse("Empty reply") }
        return text
    }
}
