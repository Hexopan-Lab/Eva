import EvaCore
import Foundation

/// Lists the models the user's own key (or Ollama on this Mac) offers, straight from the provider.
enum ModelCatalog {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// The models this provider offers with the key and address saved in Settings.
    static func fetch(_ provider: ProviderKind) async throws -> [String] {
        let store = SecretStore.shared
        guard let base = store.endpoint(for: provider) else {
            throw Failure(message: "Set the address for \(provider.displayName) in Models first.")
        }
        let key = store.apiKey(for: provider)
        if provider.needsKey, key == nil {
            throw Failure(message: "Add your \(provider.vendorName) API key in Models first.")
        }
        return try await fetch(provider, base: base, key: key)
    }

    static func fetch(_ provider: ProviderKind, base: URL, key: String?) async throws -> [String] {
        var request: URLRequest
        switch provider {
        case .anthropic:
            request = URLRequest(url: base.appendingPathComponent("v1/models").appending(queryItems: [URLQueryItem(name: "limit", value: "1000")]))
            if let key, key.hasPrefix("sk-ant-oat") {
                request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
            } else if let key {
                request.setValue(key, forHTTPHeaderField: "x-api-key")
            }
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        default:
            request = URLRequest(url: base.appendingPathComponent(provider.apiPath + "/models"))
            if let key { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        }
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard status == 200 else {
            let message = ((json?["error"] as? [String: Any])?["message"] as? String) ?? "HTTP \(status)"
            throw Failure(message: status == 401 ? "This key was rejected (\(message))." : message)
        }
        let ids = ((json?["data"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }
        switch provider {
        case .openai:
            let excluded = ["embedding", "whisper", "tts", "dall-e", "moderation", "audio", "realtime", "transcribe", "image", "search", "davinci", "babbage", "instruct"]
            return ids
                .filter { id in
                    let lower = id.lowercased()
                    let chat = lower.hasPrefix("gpt-") || lower.hasPrefix("o1") || lower.hasPrefix("o3") || lower.hasPrefix("o4") || lower.hasPrefix("chatgpt")
                    return chat && !excluded.contains(where: lower.contains)
                }
                .sorted(by: >)
        case .gemini:
            // Google lists `models/gemini-…`; its OpenAI-compatible API takes the bare name.
            return ids.map { $0.hasPrefix("models/") ? String($0.dropFirst(7)) : $0 }
                .filter { $0.hasPrefix("gemini") && !$0.contains("embedding") }
                .sorted(by: >)
        case .anthropic:
            return ids
        default:
            return ids.sorted()
        }
    }
}
