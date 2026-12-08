import AVFoundation
import Observation
import Speech

/// Speech to text (Arabic) for «البحث بالصوت» and «التحدث مع الرفيق», through Apple's recogniser.
@MainActor
@Observable
final class MawjSpeech {
    static let shared = MawjSpeech()
    private(set) var listening = false
    private(set) var text = ""
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var onDone: ((String) -> Void)?

    /// Starts listening; `done` gets the final text when speech stops (or `stop()` is called).
    func start(done: @escaping (String) -> Void) async -> String? {
        let auth = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard auth == .authorized else { return "يلزم السماح بالتعرّف على الكلام من إعدادات الجهاز." }
        let mic = await AVAudioApplication.requestRecordPermission()
        guard mic else { return "يلزم السماح بالميكروفون من إعدادات الجهاز." }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ar-SA")), recognizer.isAvailable else { return "التعرّف على الكلام غير متاح الآن." }
        stop()
        onDone = done
        text = ""
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try? session.setActive(true, options: .notifyOthersOnDeactivation)
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        request = req
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in req.append(buffer) }
        engine.prepare()
        do { try engine.start() } catch { return "تعذّر تشغيل الميكروفون." }
        listening = true
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let t = result?.bestTranscription.formattedString
            let final = result?.isFinal ?? false
            Task { @MainActor in
                guard let self else { return }
                if let t { self.text = t }
                if final || error != nil { self.finish() }
            }
        }
        return nil
    }

    func stop() {
        guard listening else { return }
        request?.endAudio()
        finish()
    }

    private func finish() {
        guard listening else { return }
        listening = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        task?.cancel()
        task = nil
        request = nil
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        let t = text
        onDone?(t)
        onDone = nil
    }
}

/// Reads an answer aloud in Arabic («تُقرأ الإجابة بصوت مسموع»).
@MainActor
enum MawjVoice {
    private static let synth = AVSpeechSynthesizer()
    static var speaking: Bool { synth.isSpeaking }

    static func speak(_ text: String) {
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate); return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        let clean = text.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "#", with: "")
        let u = AVSpeechUtterance(string: clean)
        u.voice = AVSpeechSynthesisVoice(language: "ar-SA")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        synth.speak(u)
    }

    static func stop() { synth.stopSpeaking(at: .immediate) }
}
