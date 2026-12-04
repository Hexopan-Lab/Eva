import Foundation

/// Cloud model providers Eva can call with the user's own key. Every one but Anthropic speaks
/// OpenAI's chat-completions dialect. Ollama and Other run wherever the user points them,
/// usually on this Mac.
public enum ProviderKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case anthropic
    case openai
    case gemini
    case openrouter
    case groq
    case xai
    case deepseek
    case mistral
    /// Ollama on this Mac.
    case ollama
    /// Any OpenAI-compatible server: LM Studio, vLLM, Together, a company gateway…
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .anthropic: "Claude"
        case .openai: "ChatGPT models"
        case .openrouter: "OpenRouter"
        case .groq: "Groq"
        case .xai: "Grok"
        case .gemini: "Gemini"
        case .deepseek: "DeepSeek"
        case .mistral: "Mistral"
        case .ollama: "Ollama"
        case .custom: "Other server"
        }
    }

    public var vendorName: String {
        switch self {
        case .anthropic: "Anthropic"
        case .openai: "OpenAI"
        case .xai: "xAI"
        case .gemini: "Google"
        case .ollama: "Ollama on this Mac"
        case .custom: "your model server"
        default: displayName
        }
    }

    /// One line for the provider card.
    public var blurb: String {
        switch self {
        case .anthropic: "Thoughtful writing and analysis."
        case .openai: "OpenAI's GPT models."
        case .gemini: "Google's models, with a free tier."
        case .openrouter: "One key for hundreds of models."
        case .groq: "Very fast open models."
        case .xai: "xAI's Grok models."
        case .deepseek: "Low-cost reasoning models."
        case .mistral: "European models from Mistral AI."
        case .ollama: "Models you already run with Ollama."
        case .custom: "LM Studio, vLLM or a company gateway."
        }
    }

    /// The base address the API paths are appended to. Ollama and Other are set in Settings.
    public var upstream: URL? {
        switch self {
        case .anthropic: URL(string: "https://api.anthropic.com")
        case .openai: URL(string: "https://api.openai.com/v1")
        case .openrouter: URL(string: "https://openrouter.ai/api/v1")
        case .groq: URL(string: "https://api.groq.com/openai/v1")
        case .xai: URL(string: "https://api.x.ai/v1")
        case .gemini: URL(string: "https://generativelanguage.googleapis.com/v1beta/openai")
        case .deepseek: URL(string: "https://api.deepseek.com/v1")
        case .mistral: URL(string: "https://api.mistral.ai/v1")
        case .ollama: URL(string: "http://127.0.0.1:11434")
        case .custom: nil
        }
    }

    /// Where the OpenAI-compatible API sits under `upstream`: Ollama's is at `/v1`, beside its own API.
    public var apiPath: String { self == .ollama ? "/v1" : "" }

    /// True when the user sets the address in Settings.
    public var hasEditableEndpoint: Bool { self == .ollama || self == .custom }

    public var endpointPlaceholder: String {
        switch self {
        case .ollama: "http://127.0.0.1:11434"
        default: "http://127.0.0.1:1234/v1"
        }
    }

    /// Ollama needs no key; Other may or may not.
    public var needsKey: Bool { self != .ollama && self != .custom }

    /// Runs on the user's own machine (unless they point it elsewhere), so nothing leaves the Mac.
    public var isOnDevice: Bool { self == .ollama }

    public var keyPlaceholder: String {
        switch self {
        case .anthropic: "sk-ant-…"
        case .openai: "sk-…"
        case .openrouter: "sk-or-…"
        case .groq: "gsk_…"
        case .xai: "xai-…"
        case .gemini: "AIza…"
        case .deepseek, .mistral: "API key"
        case .ollama: ""
        case .custom: "API key (optional)"
        }
    }

    /// Where the user creates a key (or, for Ollama, downloads it).
    public var consoleURL: URL? {
        switch self {
        case .anthropic: URL(string: "https://console.anthropic.com/settings/keys")
        case .openai: URL(string: "https://platform.openai.com/api-keys")
        case .openrouter: URL(string: "https://openrouter.ai/settings/keys")
        case .groq: URL(string: "https://console.groq.com/keys")
        case .xai: URL(string: "https://console.x.ai")
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .deepseek: URL(string: "https://platform.deepseek.com/api_keys")
        case .mistral: URL(string: "https://console.mistral.ai/api-keys")
        case .ollama: URL(string: "https://ollama.com/download")
        case .custom: nil
        }
    }

    /// The model picked when the provider is first connected; the live list replaces the suggestions.
    public var defaultModel: String { suggestedModels.first ?? "" }

    public var suggestedModels: [String] {
        switch self {
        case .anthropic: ["claude-sonnet-5-5", "claude-opus-5-5", "claude-haiku-5-5"]
        case .openai: ["gpt-5", "gpt-5-mini"]
        case .openrouter: ["openrouter/auto"]
        case .groq: ["openai/gpt-oss-120b", "llama-3.3-70b-versatile"]
        case .xai: ["grok-4", "grok-4-fast-reasoning"]
        case .gemini: ["gemini-2.5-flash", "gemini-2.5-pro"]
        case .deepseek: ["deepseek-chat", "deepseek-reasoner"]
        case .mistral: ["mistral-medium-latest", "mistral-large-latest"]
        case .ollama: ["gpt-oss:20b"]
        case .custom: []
        }
    }
}
