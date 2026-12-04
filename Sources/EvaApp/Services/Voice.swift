@preconcurrency import AVFoundation
import Foundation
import Observation
@preconcurrency import Speech

/// Eva's ears and voice. She hears through the Mac's own on-device speech recognition and
/// speaks with a system voice: no sound and no words leave the Mac. Where the Mac can't
/// recognize speech on the device, she doesn't listen at all rather than send audio out.
///
/// Sound and recognition callbacks arrive on their own threads. Everything that receives them
/// is made in a `nonisolated` function, so no closure there belongs to the main actor (one that
/// did would stop the app the moment the audio thread ran it).
@MainActor
@Observable
final class Voice {
    enum State: Equatable {
        case off
        case listening
        case speaking
    }

    private(set) var state: State = .off
    /// What she has heard so far in this turn.
    private(set) var heard = ""
    /// How loud the microphone is, 0…1, for the listening animation.
    private(set) var level: Double = 0
    /// Why she can't listen, in plain words.
    var problem: String?
    /// Talking back and forth: when she finishes speaking she listens again.
    private(set) var conversing = false
    /// Reads every answer aloud, also when the question was typed.
    var speaksAnswers: Bool {
        didSet { UserDefaults.standard.set(speaksAnswers, forKey: "speaksAnswers") }
    }

    /// Called with what the user said once they stop speaking.
    @ObservationIgnored var onHeard: ((String) -> Void)?
    /// Called as the words come in, for the message field.
    @ObservationIgnored var onPartial: ((String) -> Void)?

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var silence: Task<Void, Never>?
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var speechEnd: SpeechEnd?

    init() {
        speaksAnswers = UserDefaults.standard.bool(forKey: "speaksAnswers")
    }

    var isListening: Bool { state == .listening }
    var isSpeaking: Bool { state == .speaking }

    /// The app can ask for the microphone only from inside its bundle, where the reasons are written.
    static var isAvailable: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil
    }

    // MARK: Listening

    /// Starts hearing the user. With `conversation`, Eva answers aloud and listens again after.
    func listen(conversation: Bool = false) {
        guard state != .listening else { return }
        stopSpeaking()
        conversing = conversation
        problem = nil
        heard = ""
        turn += 1
        let current = turn
        Task {
            guard Self.isAvailable else {
                fail("Listening works in the Eva app itself (build it with scripts/build-app.sh).")
                return
            }
            guard await Self.authorize() else {
                fail("Allow Microphone and Speech Recognition for Eva in System Settings → Privacy & Security.")
                return
            }
            guard current == turn else { return }
            guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
                fail("Speech recognition isn't available on this Mac right now.")
                return
            }
            guard recognizer.supportsOnDeviceRecognition else {
                fail("This Mac can't recognize your language on the device yet, and I won't send your voice anywhere. Turn on Dictation for it in System Settings → Keyboard.")
                return
            }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = true
            request.addsPunctuation = true
            let engine = AVAudioEngine()
            guard Self.tap(engine.inputNode, into: request, level: { [weak self] level in
                Task { @MainActor in self?.level = min(1, Double(level) * 9) }
            }) else {
                fail("I can't find a microphone.")
                return
            }
            do {
                engine.prepare()
                try engine.start()
            } catch {
                engine.inputNode.removeTap(onBus: 0)
                fail("I couldn't use the microphone: \(error.localizedDescription)")
                return
            }
            self.engine = engine
            self.request = request
            state = .listening
            task = Self.recognize(recognizer, request) { [weak self] transcript, ended in
                Task { @MainActor in self?.recognized(transcript, ended: ended, turn: current) }
            }
            // Nothing said at all: stop listening after a while.
            quiet(after: 10, turn: current)
        }
    }

    /// Stops hearing. With `send`, what was heard so far goes to Eva.
    func stopListening(send: Bool = false) {
        guard engine != nil || state == .listening else { return }
        silence?.cancel()
        silence = nil
        turn += 1
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        request?.endAudio()
        task?.cancel()
        engine = nil
        request = nil
        task = nil
        level = 0
        if state == .listening { state = .off }
        let said = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        heard = ""
        if send, !said.isEmpty {
            onHeard?(said)
        } else {
            conversing = false
        }
    }

    /// Ends a spoken conversation: no more listening, no more speaking.
    func hush() {
        conversing = false
        stopListening()
        stopSpeaking()
    }

    private func recognized(_ transcript: String?, ended: Bool, turn current: Int) {
        guard current == turn, state == .listening else { return }
        if let transcript, transcript != heard {
            heard = transcript
            onPartial?(transcript)
            // A pause after speaking means the user is done.
            quiet(after: 1.6, turn: current)
        }
        if ended { stopListening(send: true) }
    }

    private func quiet(after seconds: Double, turn current: Int) {
        silence?.cancel()
        silence = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, current == self.turn else { return }
            self.stopListening(send: true)
        }
    }

    private func fail(_ message: String) {
        problem = message
        conversing = false
        state = .off
    }

    // MARK: Speaking

    /// Says an answer aloud. In a spoken conversation, listens again when done.
    func speak(_ text: String) {
        let plain = Self.speakable(text)
        guard !plain.isEmpty else {
            if conversing { listen(conversation: true) }
            return
        }
        stopSpeaking()
        let utterance = AVSpeechUtterance(string: plain)
        utterance.voice = Self.bestVoice()
        let end = SpeechEnd { [weak self] in
            Task { @MainActor in self?.finishedSpeaking() }
        }
        speechEnd = end
        synthesizer.delegate = end
        state = .speaking
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        guard state == .speaking else { return }
        synthesizer.delegate = nil
        speechEnd = nil
        synthesizer.stopSpeaking(at: .immediate)
        state = .off
    }

    private func finishedSpeaking() {
        guard state == .speaking else { return }
        state = .off
        speechEnd = nil
        if conversing { listen(conversation: true) }
    }

    /// The answer as it should sound: no Markdown marks, code or addresses.
    static func speakable(_ text: String) -> String {
        var plain = text
        for (pattern, replacement) in [
            ("```[\\s\\S]*?```", " "),
            ("\\[([^\\]]+)\\]\\([^)]*\\)", "$1"),
            ("https?://\\S+", " "),
            ("(?m)^\\s{0,3}(#{1,6}|[-*•]|>)\\s+", ""),
            ("[*_`~|]", ""),
        ] {
            plain = plain.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return String(plain.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1800))
    }

    /// The most natural voice installed for the Mac's language.
    private static func bestVoice() -> AVSpeechSynthesisVoice? {
        let language = AVSpeechSynthesisVoice.currentLanguageCode()
        let prefix = String(language.prefix(2))
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(prefix) }
        let best = voices.max { first, second in
            if first.quality.rawValue != second.quality.rawValue { return first.quality.rawValue < second.quality.rawValue }
            return (first.language == language ? 1 : 0) < (second.language == language ? 1 : 0)
        }
        return best ?? AVSpeechSynthesisVoice(language: language)
    }

    // MARK: Off the main actor

    private nonisolated static func authorize() async -> Bool {
        let speech = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
        guard speech else { return false }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    /// Feeds the microphone to the recognizer. False when there is no usable microphone.
    private nonisolated static func tap(_ input: AVAudioInputNode, into request: SFSpeechAudioBufferRecognitionRequest, level: @escaping @Sendable (Float) -> Void) -> Bool {
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }
        let counter = Counter()
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
            // The loudness a few times a second is plenty for the animation.
            guard counter.next() % 4 == 0, let samples = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            guard count > 0 else { return }
            var sum: Float = 0
            for index in 0..<count { sum += samples[index] * samples[index] }
            level((sum / Float(count)).squareRoot())
        }
        return true
    }

    private nonisolated static func recognize(_ recognizer: SFSpeechRecognizer, _ request: SFSpeechAudioBufferRecognitionRequest, update: @escaping @Sendable (String?, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            update(result?.bestTranscription.formattedString, error != nil || (result?.isFinal ?? false))
        }
    }
}

/// Counts audio buffers on the audio thread.
private final class Counter: @unchecked Sendable {
    private var value = 0
    func next() -> Int {
        value &+= 1
        return value
    }
}

/// Tells when the synthesizer has said everything.
private final class SpeechEnd: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let done: @Sendable () -> Void

    init(_ done: @escaping @Sendable () -> Void) {
        self.done = done
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        done()
    }
}
