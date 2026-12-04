import CryptoKit
import EvaCore
import Foundation
import Observation

/// Downloads models for the brain on this Mac, straight from Hugging Face.
///
/// Each file is written to `<name>.part` as it arrives, so a download that stops (Eva quit, the
/// Wi-Fi dropped) picks up where it left off. A finished file is checked against its published
/// SHA-256 before it is used.
@MainActor
@Observable
final class ModelDownloads {
    struct Progress: Equatable {
        enum Phase: Equatable {
            case downloading
            case verifying
            case failed(String)
        }

        var phase: Phase = .downloading
        var received: Int64
        var total: Int64
        var bytesPerSecond: Double = 0

        var fraction: Double { total > 0 ? min(1, Double(received) / Double(total)) : 0 }

        /// "2.1 of 4.6 GB · 3 min left".
        var detail: String {
            switch phase {
            case .verifying: return "Checking the download…"
            case .failed(let message): return message
            case .downloading:
                let done = ByteCountFormatter.string(fromByteCount: received, countStyle: .file)
                let all = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
                guard bytesPerSecond > 0 else { return "\(done) of \(all)" }
                let seconds = Double(total - received) / bytesPerSecond
                return "\(done) of \(all) · \(Self.remaining(seconds))"
            }
        }

        private static func remaining(_ seconds: Double) -> String {
            switch seconds {
            case ..<60: "less than a minute left"
            case ..<3600: "\(Int(seconds / 60) + 1) min left"
            default: String(format: "%.1f h left", seconds / 3600)
            }
        }
    }

    private(set) var progress: [String: Progress] = [:]
    /// Bumped when a model is installed or deleted, for views that list installed models.
    private(set) var revision = 0
    /// Called on the main actor when a model has finished downloading and checks out.
    @ObservationIgnored var onInstalled: ((LocalModel) -> Void)?

    @ObservationIgnored private var jobs: [String: DownloadJob] = [:]

    func isInstalled(_ model: LocalModel) -> Bool {
        _ = revision
        let path = EvaPaths.model(model.file).path
        guard let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int64 else { return false }
        return size == model.bytes
    }

    var installed: [LocalModel] { LocalModel.catalog.filter(isInstalled) }

    func isDownloading(_ model: LocalModel) -> Bool {
        guard let state = progress[model.id] else { return false }
        if case .failed = state.phase { return false }
        return true
    }

    func start(_ model: LocalModel) {
        guard jobs[model.id] == nil, !isInstalled(model) else { return }
        try? EvaPaths.ensureDirectory(EvaPaths.models)
        let partial = EvaPaths.partialModel(model.file)
        let already = ((try? FileManager.default.attributesOfItem(atPath: partial.path))?[.size] as? Int64) ?? 0
        progress[model.id] = Progress(received: already, total: model.bytes)
        let job = DownloadJob(url: model.downloadURL, destination: partial, offset: already) { [weak self] received, speed in
            Task { @MainActor in
                guard let self, var state = self.progress[model.id], state.phase == .downloading else { return }
                state.received = received
                state.bytesPerSecond = speed
                self.progress[model.id] = state
            }
        } completion: { [weak self] error in
            Task { @MainActor in self?.finish(model, error: error) }
        }
        jobs[model.id] = job
        job.resume()
    }

    func cancel(_ model: LocalModel) {
        jobs.removeValue(forKey: model.id)?.cancel()
        progress[model.id] = nil
        try? FileManager.default.removeItem(at: EvaPaths.partialModel(model.file))
    }

    func delete(_ model: LocalModel) {
        cancel(model)
        try? FileManager.default.removeItem(at: EvaPaths.model(model.file))
        revision += 1
    }

    /// Space used by downloaded models, for Settings.
    var bytesOnDisk: Int64 {
        _ = revision
        return installed.reduce(0) { $0 + $1.bytes }
    }

    private func finish(_ model: LocalModel, error: Error?) {
        guard jobs.removeValue(forKey: model.id) != nil else { return }
        if let error {
            let message = (error as? URLError)?.code == .notConnectedToInternet
                ? "No internet connection. Try again when you're online."
                : "The download stopped: \(error.localizedDescription)"
            progress[model.id]?.phase = .failed(message)
            return
        }
        progress[model.id]?.phase = .verifying
        let partial = EvaPaths.partialModel(model.file)
        Task {
            let matches = await Task.detached(priority: .utility) { Self.sha256(of: partial) == model.sha256 }.value
            guard matches else {
                try? FileManager.default.removeItem(at: partial)
                progress[model.id]?.phase = .failed("The download was damaged. Please try again.")
                return
            }
            do {
                let final = EvaPaths.model(model.file)
                try? FileManager.default.removeItem(at: final)
                try FileManager.default.moveItem(at: partial, to: final)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                var url = final
                try? url.setResourceValues(values)
                progress[model.id] = nil
                revision += 1
                onInstalled?(model)
            } catch {
                progress[model.id]?.phase = .failed(error.localizedDescription)
            }
        }
    }

    nonisolated static func sha256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 8 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// One file streamed to disk, resumable with an HTTP range request.
private final class DownloadJob: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let url: URL
    private let destination: URL
    private var received: Int64
    private let onProgress: @Sendable (Int64, Double) -> Void
    private let completion: @Sendable (Error?) -> Void
    private var handle: FileHandle?
    private var session: URLSession?
    private var lastReport = Date.distantPast
    private var window: (date: Date, bytes: Int64) = (Date(), 0)
    private var speed: Double = 0

    init(url: URL, destination: URL, offset: Int64, progress: @escaping @Sendable (Int64, Double) -> Void, completion: @escaping @Sendable (Error?) -> Void) {
        self.url = url
        self.destination = destination
        self.received = offset
        self.onProgress = progress
        self.completion = completion
    }

    func resume() {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: queue)
        self.session = session
        var request = URLRequest(url: url)
        if received > 0 { request.setValue("bytes=\(received)-", forHTTPHeaderField: "Range") }
        request.timeoutInterval = 60
        session.dataTask(with: request).resume()
        window = (Date(), received)
    }

    func cancel() {
        session?.invalidateAndCancel()
        try? handle?.close()
        handle = nil
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200, received > 0 {
            // The server ignored the range: start over.
            received = 0
            try? FileManager.default.removeItem(at: destination)
        }
        guard status == 200 || status == 206 else { return .cancel }
        if !FileManager.default.fileExists(atPath: destination.path) {
            FileManager.default.createFile(atPath: destination.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: destination)
        _ = try? handle?.seekToEnd()
        return handle == nil ? .cancel : .allow
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        do {
            try handle?.write(contentsOf: data)
        } catch {
            dataTask.cancel()
            return
        }
        received += Int64(data.count)
        let now = Date()
        let elapsed = now.timeIntervalSince(window.date)
        if elapsed >= 2 {
            let current = Double(received - window.bytes) / elapsed
            speed = speed == 0 ? current : speed * 0.6 + current * 0.4
            window = (now, received)
        }
        if now.timeIntervalSince(lastReport) > 0.25 {
            lastReport = now
            onProgress(received, speed)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? handle?.close()
        handle = nil
        session.finishTasksAndInvalidate()
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        if task.response != nil, status != 200, status != 206 {
            completion(URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "the server answered HTTP \(status)"]))
        } else {
            onProgress(received, speed)
            completion(error)
        }
    }
}
