import Foundation

/// A model Eva can download and run on this Mac with its built-in model server.
/// Every file is a GGUF published by ggml-org (the llama.cpp team) on Hugging Face; the size
/// and SHA-256 are checked after each download.
public struct LocalModel: Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let maker: String
    /// One short line for a business reader: what it's good at.
    public let summary: String
    public let repo: String
    /// The repository commit the file is downloaded from, so a later re-upload can't change it.
    public let revision: String
    public let file: String
    public let bytes: Int64
    public let sha256: String
    public let license: String
    /// Higher is more capable. Picks the recommended model among those that run well.
    public let rank: Int
    /// Mixture-of-experts models think with a small part of their weights: fast for their size.
    public let fast: Bool
    /// Calls tools reliably (tasks, calendar, notes, its computer). Tiny models don't.
    public let usesTools: Bool
    /// The most a reasoning model may think before it answers, in tokens; 0 turns thinking off.
    /// Tiny models can think in circles, and a personal assistant should answer promptly.
    public let thinkingBudget: Int

    public var downloadURL: URL {
        URL(string: "https://huggingface.co/\(repo)/resolve/\(revision)/\(file)")!
    }

    /// Memory the model needs while it runs: its weights plus the conversation it keeps in mind.
    public var workingSetBytes: Int64 { bytes + bytes / 10 + 1_500_000_000 }
}

extension LocalModel {
    public static let catalog: [LocalModel] = [
        LocalModel(
            id: "qwen3.5-0.8b", name: "Qwen 3.5 Mini", maker: "Alibaba",
            summary: "Tiny and instant. Good for quick rewrites and short answers.",
            repo: "ggml-org/Qwen3.5-0.8B-GGUF", revision: "004fd086eccea9f7cf867aa07ba328773beef81d",
            file: "Qwen3.5-0.8B-Q8_0.gguf", bytes: 833_592_096,
            sha256: "37ae482d336108d23516fa35e8e0c4126688d81018b87178a18d752a1357814f",
            license: "Apache 2.0", rank: 1, fast: true, usesTools: false, thinkingBudget: 0
        ),
        LocalModel(
            id: "gemma-4-e2b", name: "Gemma 4 E2B", maker: "Google",
            summary: "Light and quick. Emails, summaries and everyday questions.",
            repo: "ggml-org/gemma-4-E2B-it-GGUF", revision: "2a8538c2e2d4687953a86c422c7c623cfd022880",
            file: "gemma-4-E2B-it-Q4_0.gguf", bytes: 2_841_481_184,
            sha256: "8e30dff3ac4c8434c49a7036fa15564bdbb6044e42bf04550bf1a096ad7e6a52",
            license: "Gemma Terms of Use", rank: 2, fast: true, usesTools: true, thinkingBudget: 512
        ),
        LocalModel(
            id: "gemma-4-e4b", name: "Gemma 4 E4B", maker: "Google",
            summary: "A capable everyday assistant that stays fast on most Macs.",
            repo: "ggml-org/gemma-4-E4B-it-GGUF", revision: "8903cb408c7df39cde2ed15fac397e6d7be92951",
            file: "gemma-4-E4B-it-Q4_0.gguf", bytes: 4_590_807_392,
            sha256: "a555b900214b477d8880e7832e0b8925e139b0159640036b09fe472b6f2097f2",
            license: "Gemma Terms of Use", rank: 3, fast: true, usesTools: true, thinkingBudget: 1536
        ),
        LocalModel(
            id: "gemma-4-12b", name: "Gemma 4 12B", maker: "Google",
            summary: "Clearer writing and better reasoning. Handles longer documents.",
            repo: "ggml-org/gemma-4-12B-it-GGUF", revision: "501d13dba70e3c02b1b12c78fd9e6b08ad413960",
            file: "gemma-4-12B-it-Q4_0.gguf", bytes: 7_219_673_216,
            sha256: "3712b9bd32cae83a22f67ee7a4466d8d7a4f21646ac8a07d19bf9418e8767a70",
            license: "Gemma Terms of Use", rank: 4, fast: false, usesTools: true, thinkingBudget: 1536
        ),
        LocalModel(
            id: "gpt-oss-20b", name: "gpt-oss 20B", maker: "OpenAI",
            summary: "OpenAI's open model. Thinks step by step before it answers.",
            repo: "ggml-org/gpt-oss-20b-GGUF", revision: "41e8a94d15d62070b36cf4553a0250717ecf46b8",
            file: "gpt-oss-20b-MXFP4.gguf", bytes: 12_109_566_624,
            sha256: "27cd6c432c7672cb812a92f611cf3ba7bbc35928262bb1e1253ff4ee6ae35901",
            license: "Apache 2.0", rank: 5, fast: true, usesTools: true, thinkingBudget: 1536
        ),
        LocalModel(
            id: "gemma-4-26b-a4b", name: "Gemma 4 26B", maker: "Google",
            summary: "Big-model quality at small-model speed. A great all-rounder.",
            repo: "ggml-org/gemma-4-26B-A4B-it-GGUF", revision: "1ca99aae748b4b01f609fa51eb23682ee5f00b85",
            file: "gemma-4-26B-A4B-it-Q4_0.gguf", bytes: 14_618_145_824,
            sha256: "d208665ab1cd3a69f7a9a4bc59430e8448c8093d9b06334f566ac59d6d504a03",
            license: "Gemma Terms of Use", rank: 6, fast: true, usesTools: true, thinkingBudget: 1536
        ),
        LocalModel(
            id: "qwen3.8-27b", name: "Qwen 3.8 27B", maker: "Alibaba",
            summary: "Very smart and thorough, but slower to answer.",
            repo: "ggml-org/Qwen3.8-27B-GGUF", revision: "c1869413dece09109e55b7dcc2c77ef382b0d0bd",
            file: "Qwen3.8-27B-Q4_K_M.gguf", bytes: 19_403_684_480,
            sha256: "d15d4b6de55f662ac40e867702d31afe738d032fa06b829b2b1a21a49d4a48ee",
            license: "Apache 2.0", rank: 7, fast: false, usesTools: true, thinkingBudget: 1536
        ),
        LocalModel(
            id: "qwen3.6-35b-a3b", name: "Qwen 3.6 35B", maker: "Alibaba",
            summary: "Strong reasoning, many languages, and quick for its size.",
            repo: "ggml-org/Qwen3.6-35B-A3B-GGUF", revision: "52f9f9b8052fb9c8b69bba4a95eda0f319ac3d2a",
            file: "Qwen3.6-35B-A3B-Q4_K_M.gguf", bytes: 20_542_732_576,
            sha256: "f4ffe03c9139e6a905a5d346f77d9fabdd179367c3280dfd005d1e75ca5ed8c8",
            license: "Apache 2.0", rank: 8, fast: true, usesTools: true, thinkingBudget: 1536
        ),
        LocalModel(
            id: "gpt-oss-120b", name: "gpt-oss 120B", maker: "OpenAI",
            summary: "Close to the best cloud models, for Macs with lots of memory.",
            repo: "ggml-org/gpt-oss-120b-GGUF", revision: "f59990363fbbb67f01bce03e5e7bf0929e3e320b",
            file: "gpt-oss-120b-MXFP4.gguf", bytes: 63_387_346_208,
            sha256: "582bd40f6886200101f4c4ed9f25f3fe80cc14c86e9e2b37746cd8904a0c622d",
            license: "Apache 2.0", rank: 9, fast: true, usesTools: true, thinkingBudget: 1536
        ),
    ]

    /// The single built-in model bundled with Eva.
    public static let builtIn: LocalModel = named("gemma-4-e2b")!

    public static func named(_ id: String) -> LocalModel? {
        catalog.first { $0.id == id }
    }
}

/// How well a model suits a Mac.
public enum ModelFit: Int, Sendable, Comparable {
    /// Needs more memory than this Mac has.
    case tooBig
    /// Runs, but leaves little room for other apps.
    case tight
    case great

    public static func < (lhs: ModelFit, rhs: ModelFit) -> Bool { lhs.rawValue < rhs.rawValue }

    public var title: String {
        switch self {
        case .great: "Runs great"
        case .tight: "Runs, but tight"
        case .tooBig: "Too big for this Mac"
        }
    }
}

/// The Mac Eva runs on, as far as choosing a model goes.
public struct MacProfile: Sendable, Equatable {
    public var chip: String
    public var memoryBytes: Int64
    public var freeDiskBytes: Int64
    public var appleSilicon: Bool

    public init(chip: String, memoryBytes: Int64, freeDiskBytes: Int64, appleSilicon: Bool = true) {
        self.chip = chip
        self.memoryBytes = memoryBytes
        self.freeDiskBytes = freeDiskBytes
        self.appleSilicon = appleSilicon
    }

    public var memoryGB: Int { Int((Double(memoryBytes) / 1_073_741_824).rounded()) }

    /// Apple silicon shares memory between the processor and the graphics cores; macOS lets
    /// the graphics side use roughly two thirds to three quarters of it.
    public func fit(_ model: LocalModel) -> ModelFit {
        let need = Double(model.workingSetBytes)
        let memory = Double(memoryBytes)
        let comfortable = appleSilicon ? 0.68 : 0.5
        if need <= memory * comfortable { return .great }
        if need <= memory * (appleSilicon ? 0.8 : 0.65) { return .tight }
        return .tooBig
    }

    public func hasRoom(for model: LocalModel) -> Bool {
        freeDiskBytes > model.bytes + 2_000_000_000
    }

    /// The most capable model that runs great, or the smallest one when none does.
    public var recommended: LocalModel {
        LocalModel.catalog.filter { fit($0) == .great }.max { $0.rank < $1.rank }
            ?? LocalModel.catalog.min { $0.bytes < $1.bytes }!
    }

    /// Three choices for this Mac, so nobody has to read a model list: the smartest that runs
    /// smoothly, a quick all-rounder, and the lightest that still uses tools. Fewer on small Macs.
    public var picks: [ModelPick] {
        let great = LocalModel.catalog.filter { fit($0) == .great }
        let smartest = recommended
        let lightest = great.filter(\.usesTools).min { $0.bytes < $1.bytes }
            ?? LocalModel.catalog.min { $0.bytes < $1.bytes }!
        let balanced = great
            .filter { $0.fast && $0.id != smartest.id && $0.id != lightest.id && Double($0.bytes) <= Double(memoryBytes) / 3 }
            .max { $0.rank < $1.rank }
        var picks = [ModelPick(kind: .smartest, model: smartest)]
        if let balanced { picks.append(ModelPick(kind: .balanced, model: balanced)) }
        if lightest.id != smartest.id { picks.append(ModelPick(kind: .fastest, model: lightest)) }
        return picks
    }

    /// How much conversation the model keeps in mind, in tokens. More memory, longer memory.
    public var contextTokens: Int {
        switch memoryGB {
        case ..<12: 8192
        case ..<32: 16384
        default: 32768
        }
    }

    /// One line for the user: "Apple M3 Max · 36 GB memory".
    public var summary: String { "\(chip) · \(memoryGB) GB memory" }
}

extension MacProfile {
    /// This Mac: its chip's name, its memory and the free space on the disk that holds Eva's data.
    public static func current() -> MacProfile {
        let chip = sysctlString("machdep.cpu.brand_string") ?? "Mac"
        var free: Int64 = 0
        let folder = EvaPaths.root.deletingLastPathComponent()
        if let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
            let capacity = values.volumeAvailableCapacityForImportantUsage
        {
            free = capacity
        }
        var arm: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let isArm = sysctlbyname("hw.optional.arm64", &arm, &size, nil, 0) == 0 && arm == 1
        return MacProfile(chip: chip, memoryBytes: Int64(ProcessInfo.processInfo.physicalMemory), freeDiskBytes: free, appleSilicon: isArm)
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self).trimmingCharacters(in: .whitespaces)
    }
}

/// One of the three models offered for a Mac.
public struct ModelPick: Sendable, Identifiable, Hashable {
    public enum Kind: Sendable, Hashable {
        case smartest, balanced, fastest

        public var title: String {
            switch self {
            case .smartest: "Smartest"
            case .balanced: "Balanced"
            case .fastest: "Fastest & lightest"
            }
        }

        public var explanation: String {
            switch self {
            case .smartest: "The best answers this Mac can run smoothly."
            case .balanced: "Quick answers, good quality, a smaller download."
            case .fastest: "Instant replies and the smallest download."
            }
        }
    }

    public let kind: Kind
    public let model: LocalModel
    public var id: String { model.id }
}
