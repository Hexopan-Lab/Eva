import EvaCore
import Foundation

/// Switches for testing the app from the command line. Each does nothing unless its
/// environment variable is set.
///
/// - `EVA_DEV_OPEN`: `chat` (the latest conversation), `mind`, `tasks`, `calendar`, `notes`, `models`, `computer`, `settings` or `notch` after launch.
/// - `EVA_DEV_DOWNLOAD=<model id>`: use that local model, downloading it if needed.
/// - `EVA_DEV_AUTOSEND="a||b"`: once Eva is up and the brain ready, send these messages one per answer.
@MainActor
enum DevHooks {
    private static let environment = ProcessInfo.processInfo.environment

    static func run(_ model: AppModel) {
        switch environment["EVA_DEV_OPEN"] {
        case "chat": model.route = .chat
        case "mind": model.route = .mind
        case "tasks": model.route = .tasks
        case "calendar": model.route = .calendar
        case "notes": model.route = .notes
        case "computer": model.route = .computer
        case "models": model.route = .models
        case "settings":
            // A sheet needs its window on screen first.
            Task {
                try? await Task.sleep(for: .seconds(3))
                model.showSettings = true
            }
        default: break
        }
        if let id = environment["EVA_DEV_DOWNLOAD"], let local = LocalModel.named(id) {
            model.use(local)
        }
    }

    /// Once Eva answers in her computer: `EVA_DEV_AUTOSEND`.
    static func evaReady(_ model: AppModel) {
        if environment["EVA_DEV_OPEN"] == "chat", environment["EVA_DEV_AUTOSEND"] == nil, let latest = model.conversations.first {
            model.open(latest)
        }
        if let text = environment["EVA_DEV_AUTOSEND"], !text.isEmpty {
            let messages = text.components(separatedBy: "||")
            Task {
                for message in messages {
                    while !model.brainReady || !model.agentReady || model.session.isResponding {
                        try? await Task.sleep(for: .milliseconds(500))
                    }
                    model.session.draft = message
                    model.session.send()
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }
    }
}
