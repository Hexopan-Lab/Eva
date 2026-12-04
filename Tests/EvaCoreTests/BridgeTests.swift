import Foundation
import Testing

@testable import EvaBridge
@testable import EvaCore

@Suite("Model bridge")
struct ModelBridgeTests {
    @Test func routes() {
        #expect(ModelBroker.route("/anthropic/v1/messages")! == ("anthropic", "/v1/messages"))
        #expect(ModelBroker.route("/local/gemma-4-e2b/v1/chat/completions")! == ("local", "/gemma-4-e2b/v1/chat/completions"))
        #expect(ModelBroker.route("/ollama/api/pull") == nil)
        #expect(ModelBroker.route("/ollama/../api/pull") == nil)
        #expect(ModelBroker.route("/nowhere/v1/models") == nil)
        #expect(ModelBroker.route("/openai/%2e%2e/secrets") == nil)
    }
}

@Suite("Talking to Eva")
struct AgentClientTests {
    @Test func dates() {
        let date = AgentClient.parse("2026-11-13T15:08:33.091Z")
        #expect(date != nil)
        #expect(AgentClient.format(date!) == "2026-11-13T15:08:33.091Z")
        #expect(AgentClient.parse("2026-11-13T15:08:33Z") != nil)
    }

    @Test func events() throws {
        guard case .text(let text) = AgentClient.event(#"data: {"type": "text", "value": "Hi"}"#) else { Issue.record("not text"); return }
        #expect(text == "Hi")
        guard case .using(let tool, let label) = AgentClient.event(#"data: {"type": "using", "value": {"tool": "add_task", "label": "Updating your to-dos…", "arguments": "{}"}}"#) else { Issue.record("not using"); return }
        #expect(tool == "add_task" && label == "Updating your to-dos…")
        let message = #"{"id": "A", "conversationId": "c", "role": "assistant", "text": "Done", "reasoning": "", "attachments": [], "activity": [{"tool": "add_task", "summary": "Added", "detail": "x", "failed": false}], "model": "Gemma", "createdAt": "2026-11-13T15:08:33.091Z", "inputTokens": 3, "outputTokens": 4, "durationMs": 50}"#
        guard case .done(let reply?) = AgentClient.event(#"data: {"type": "done", "value": \#(message)}"#) else { Issue.record("not done"); return }
        #expect(reply.activity.first?.summary == "Added")
        guard case .done(nil) = AgentClient.event(#"data: {"type": "done", "value": null}"#) else { Issue.record("not empty done"); return }
        guard case .usage(3, 4) = AgentClient.event(#"data: {"type": "usage", "value": [3, 4]}"#) else { Issue.record("not usage"); return }
    }
}
