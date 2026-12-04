import Foundation
import Testing

@testable import EvaCore

@Suite("Choosing a local model")
struct ModelFitTests {
    func mac(_ gigabytes: Int64, disk: Int64 = 500) -> MacProfile {
        MacProfile(chip: "Apple M3", memoryBytes: gigabytes * 1_073_741_824, freeDiskBytes: disk * 1_000_000_000)
    }

    @Test func eightGigabyteMacGetsASmallModel() {
        let profile = mac(8)
        #expect(profile.recommended.id == "gemma-4-e2b")
        #expect(profile.fit(LocalModel.named("gpt-oss-20b")!) == .tooBig)
    }

    @Test func sixteenGigabyteMac() {
        let profile = mac(16)
        #expect(profile.recommended.id == "gemma-4-12b")
        #expect(profile.fit(LocalModel.named("gemma-4-e4b")!) == .great)
    }

    @Test func bigMacsGetBigModels() {
        #expect(mac(36).recommended.id == "qwen3.6-35b-a3b")
        #expect(mac(128).recommended.id == "gpt-oss-120b")
    }

    @Test func threePicks() {
        #expect(mac(36).picks.map(\.model.id) == ["qwen3.6-35b-a3b", "gpt-oss-20b", "gemma-4-e2b"])
        #expect(mac(16).picks.map(\.model.id) == ["gemma-4-12b", "gemma-4-e4b", "gemma-4-e2b"])
        #expect(mac(128).picks.map(\.model.id) == ["gpt-oss-120b", "qwen3.6-35b-a3b", "gemma-4-e2b"])
        #expect(mac(8).picks.map(\.model.id) == ["gemma-4-e2b", "qwen3.5-0.8b"])
        for gigabytes in [4, 8, 16, 24, 36, 64, 128] as [Int64] {
            let ids = mac(gigabytes).picks.map(\.model.id)
            #expect(Set(ids).count == ids.count)
        }
    }

    @Test func recommendationAlwaysExists() {
        #expect(mac(4).recommended.id == "qwen3.5-0.8b")
    }

    @Test func diskSpaceIsChecked() {
        let model = LocalModel.named("gemma-4-12b")!
        #expect(!mac(32, disk: 8).hasRoom(for: model))
        #expect(mac(32, disk: 100).hasRoom(for: model))
    }

    @Test func catalogIsWellFormed() {
        #expect(Set(LocalModel.catalog.map(\.id)).count == LocalModel.catalog.count)
        for model in LocalModel.catalog {
            #expect(model.sha256.count == 64)
            #expect(model.file.hasSuffix(".gguf"))
            #expect(model.revision.count == 40)
            #expect(model.downloadURL.absoluteString == "https://huggingface.co/\(model.repo)/resolve/\(model.revision)/\(model.file)")
        }
    }
}

@Suite("Brains")
struct BrainTests {
    @Test func roundTrips() {
        for brain in [Brain.local("gemma-4-e4b"), .cloud(.anthropic, "claude-sonnet-5-5"), .cloud(.ollama, "gpt-oss:20b")] {
            #expect(Brain(storageValue: brain.storageValue) == brain)
        }
        #expect(Brain(storageValue: "cloud:nope:x") == nil)
    }

    @Test func privacy() {
        #expect(Brain.local("gemma-4-e4b").isPrivate)
        #expect(Brain.cloud(.ollama, "gpt-oss:20b").isPrivate)
        #expect(!Brain.cloud(.openai, "gpt-5").isPrivate)
    }
}

@Suite("Titles")
struct TitleTests {
    @Test func titles() {
        #expect(Conversation.title(from: "Plan my week\nwith details") == "Plan my week")
        #expect(Conversation.title(from: String(repeating: "word ", count: 30)).hasSuffix("…"))
    }
}

@Suite("Conversations database")
struct DatabaseTests {
    @Test func savesAndSearches() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("eva-test-\(UUID().uuidString).sqlite")
        let database = try AssistantDatabase(url: url)
        let conversation = Conversation(title: "Budget")
        try database.save(conversation)
        try database.save(Message(conversationId: conversation.id, role: .user, text: "Quarterly numbers", attachments: [Attachment(name: "q3.csv", text: "1,2")]))
        let messages = try database.messages(conversationId: conversation.id)
        #expect(messages.first?.attachments.first?.name == "q3.csv")
        #expect(try database.search("quarterly") == [conversation.id])
        try database.deleteConversation(id: conversation.id)
        #expect(try database.messages(conversationId: conversation.id).isEmpty)
    }
}
