import Foundation

/// How Eva talks.
public enum Tone: String, CaseIterable, Sendable, Identifiable {
    case friendly, concise, professional

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .friendly: "Friendly"
        case .concise: "Brief"
        case .professional: "Professional"
        }
    }

    public var explanation: String {
        switch self {
        case .friendly: "Warm and conversational."
        case .concise: "Short answers, straight to the point."
        case .professional: "Polished, ready to send to a client."
        }
    }

    var instruction: String {
        switch self {
        case .friendly: "Be warm, natural and encouraging, like a capable colleague who is happy to help."
        case .concise: "Be brief. Lead with the answer; add detail only when asked."
        case .professional: "Write in a clear, polished, professional register suitable for business."
        }
    }
}
