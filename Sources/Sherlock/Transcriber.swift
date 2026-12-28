import Foundation
import Speech
import AVFoundation

/// Trascrive in tempo reale un flusso audio (microfono oppure audio di sistema).
/// Ogni pausa di circa 1,4 secondi chiude una frase e ne apre una nuova:
/// così si aggira anche il limite di durata di un singolo riconoscimento.
final class StreamTranscriber {
    let speaker: Speaker
    private let recognizer: SFSpeechRecognizer
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let lock = NSLock()
    private var generation = 0
    private var currentText = ""
    private var silenceTimer: Timer?
    private var maxTimer: Timer?
    private var running = false
    private let silenceInterval: TimeInterval = 1.0
    private let maxUtterance: TimeInterval = 50

    var onPartial: ((Speaker, String) -> Void)?
    var onFinal: ((Speaker, String) -> Void)?
    var onIssue: ((Speaker, String) -> Void)?

    private var useServer = false
    private var consecutiveErrors = 0

    init?(speaker: Speaker, locale: Locale) {
        guard let r = SFSpeechRecognizer(locale: locale) else { return nil }
        self.speaker = speaker
        self.recognizer = r
    }

    var isOnDevice: Bool { recognizer.supportsOnDeviceRecognition && !useServer }

    // Da chiamare sul main thread.
    func start() {
        running = true
        startTask()
    }

    func stop() {
        running = false
        commit(restart: false)
    }

    // Chiamato dai thread audio.
    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        let r = request
        lock.unlock()
        r?.append(buffer)
    }

    private func startTask() {
        guard running else { return }
        generation += 1
        let gen = generation
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        if recognizer.supportsOnDeviceRecognition && !useServer {
            req.requiresOnDeviceRecognition = true // l'audio non esce dal Mac
        }
        lock.lock()
        request = req
        lock.unlock()
        currentText = ""

        maxTimer?.invalidate()
        maxTimer = Timer.scheduledTimer(withTimeInterval: maxUtterance, repeats: false) { [weak self] _ in
            self?.commit(restart: true)
        }

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = (error != nil && result == nil)
            let nsError = error.map { $0 as NSError }
            let errorText = nsError.map { "\($0.domain) \($0.code): \($0.localizedDescription)" }
            let noSpeech = nsError?.code == 1110
            DispatchQueue.main.async {
                guard let self, gen == self.generation else { return }
                if let text, text != self.currentText {
                    self.currentText = text
                    self.consecutiveErrors = 0
                    self.onPartial?(self.speaker, text)
                    self.armSilenceTimer()
                }
                if isFinal {
                    self.commit(restart: true)
                } else if failed {
                    self.handleError(errorText ?? "unknown error", noSpeech: noSpeech)
                }
            }
        }
    }

    private func handleError(_ message: String, noSpeech: Bool) {
        Log.write("recognition \(speaker.rawValue): \(message)")
        if noSpeech || !currentText.isEmpty {
            // "nessun parlato rilevato": normale nei silenzi
            commit(restart: true, delay: 0.3)
            return
        }
        consecutiveErrors += 1
        if consecutiveErrors >= 2 && !useServer && recognizer.supportsOnDeviceRecognition {
            useServer = true
            Log.write("recognition \(speaker.rawValue): switching to Apple servers")
            onIssue?(speaker, "On-device recognition is not responding: switching to Apple's servers.")
        } else if consecutiveErrors >= 3 {
            onIssue?(speaker, Self.friendly(message))
        }
        commit(restart: true, delay: min(5, 0.5 * Double(consecutiveErrors)))
    }

    static func friendly(_ message: String) -> String {
        let l = message.lowercased()
        if l.contains("siri") || l.contains("dictation") || l.contains("dettatura") {
            return "Speech recognition is blocked: turn on Dictation in System Settings > Keyboard > Dictation, then restart listening."
        }
        if l.contains("not authorized") || l.contains("denied") {
            return "Speech Recognition permission is missing: System Settings > Privacy & Security > Speech Recognition."
        }
        return "Speech recognition error: \(message.prefix(140))"
    }

    private func armSilenceTimer() {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: silenceInterval, repeats: false) { [weak self] _ in
            self?.commit(restart: true)
        }
    }

    private func commit(restart: Bool, delay: TimeInterval = 0) {
        silenceTimer?.invalidate(); silenceTimer = nil
        maxTimer?.invalidate(); maxTimer = nil
        generation += 1 // ignora le risposte tardive del riconoscimento chiuso

        lock.lock()
        let req = request
        request = nil
        lock.unlock()
        req?.endAudio()
        task?.cancel()
        task = nil

        let text = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        currentText = ""
        if !text.isEmpty { onFinal?(speaker, text) }

        guard restart, running else { return }
        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.startTask() }
        } else {
            startTask()
        }
    }
}

enum Permissions {
    static func speech() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }

    static func microphone() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    static func screenCapture() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        return CGRequestScreenCaptureAccess()
    }
}

enum Heuristics {
    private static let cues = [
        "come ", "perché", "perche", "cosa ", "che cosa", "quanto", "quanti", "quale", "quali",
        "quando", "dove ", "chi ", "secondo te", "secondo lei", "secondo voi", "mi chiedevo",
        "volevo chiederti", "volevo chiedere", "una domanda", "puoi ", "può ", "potresti",
        "potrebbe", "si può", "è possibile", "ma quindi", "in che modo", "mi spieghi",
        "what ", "how ", "why ", "could you", "can you"
    ]

    static func looksLikeQuestion(_ text: String) -> Bool {
        let l = text.lowercased()
        if l.contains("?") { return true }
        return cues.contains { l.contains($0) }
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }
}
