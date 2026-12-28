import Foundation
import AppKit
import Speech
import AVFoundation
import ServiceManagement

/// Una riga del controllo generale.
struct CheckItem: Identifiable {
    enum Level { case ok, warn, fail, running }
    let id: String
    let title: String
    var level: Level = .running
    var detail = ""
    /// pannello della privacy di macOS da aprire per risolvere (facoltativo)
    var privacyPane: String? = nil
}

/// Controllo generale: verifica sul Mac tutto quello che serve alle funzioni dell'app.
/// I controlli locali sono istantanei; Claude e la ricerca web richiedono qualche secondo.
final class SelfCheck: ObservableObject {
    static let shared = SelfCheck()

    @Published var items: [CheckItem] = []
    @Published var running = false
    @Published var lastRun: Date?

    var summary: String {
        let fails = items.filter { $0.level == .fail }.count
        let warns = items.filter { $0.level == .warn }.count
        if running { return "Checking…" }
        if items.isEmpty { return "Permissions, Claude Code, web search, Granola, font, shortcuts and folders." }
        if fails == 0 && warns == 0 { return "All good: \(items.count) checks passed." }
        return "\(fails) to fix, \(warns) to keep an eye on, \(items.count - fails - warns) fine."
    }

    private func set(_ id: String, _ title: String, _ level: CheckItem.Level, _ detail: String, pane: String? = nil) {
        let item = CheckItem(id: id, title: title, level: level, detail: detail, privacyPane: pane)
        if let i = items.firstIndex(where: { $0.id == id }) { items[i] = item } else { items.append(item) }
    }

    func run(state: AppState) {
        guard !running else { return }
        running = true
        items = []
        Log.write("health check: start")

        // 1. Claude Code
        let path = ClaudeCode.resolvePath()
        if let path {
            set("claude", "Claude Code installed", .ok, "Found at \(path)")
        } else {
            set("claude", "Claude Code installed", .fail,
                "Not found. Install it, log in with claude and /login, or set its path in Settings > Claude.")
        }

        // 2. Riconoscimento vocale
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            set("speech", "Speech Recognition permission", .ok, "Concesso.")
        case .notDetermined:
            set("speech", "Speech Recognition permission", .warn, "I will ask the first time you start listening.")
        default:
            set("speech", "Speech Recognition permission", .fail,
                "Denied: transcription cannot start without it.", pane: "Privacy_SpeechRecognition")
        }
        let lang = Prefs.language
        if let r = SFSpeechRecognizer(locale: Locale(identifier: lang)) {
            if !r.isAvailable {
                set("lang", "Transcription in \(lang)", .warn, "Recognition is not available right now. Check your connection and Dictation.")
            } else if r.supportsOnDeviceRecognition {
                set("lang", "Transcription in \(lang)", .ok, "Runs on your Mac: audio never leaves the computer.")
            } else {
                set("lang", "Transcription in \(lang)", .warn,
                    "Uses Apple's servers. To run it on your Mac: System Settings > Keyboard > Dictation, turn it on and download the language.")
            }
        } else {
            set("lang", "Transcription in \(lang)", .fail, "Language not supported by macOS speech recognition.")
        }

        // 3. Microfono
        if AVCaptureDevice.default(for: .audio) == nil {
            set("mic", "Microphone", .fail, "No microphone connected.")
        } else {
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized: set("mic", "Microphone", .ok, "Permission granted.")
            case .notDetermined: set("mic", "Microphone", .warn, "I will ask the first time you start listening.")
            default: set("mic", "Microphone", .fail, "Permission denied: your voice is not transcribed.", pane: "Privacy_Microphone")
            }
        }

        // 4. Audio delle call (ScreenCaptureKit)
        if CGPreflightScreenCaptureAccess() {
            set("screen", "Other people's audio in calls", .ok, "Screen & System Audio Recording permission granted.")
        } else {
            set("screen", "Other people's audio in calls", .fail,
                "Screen & System Audio Recording permission is missing: without it I only hear you. After granting it, restart Sherlock.",
                pane: "Privacy_ScreenCapture")
        }

        // 5. Camera (facoltativa)
        if !Prefs.cameraTermsAccepted {
            set("camera", "Camera for gestures and Mirror", .warn,
                "Off until you accept the terms in the Expressions tab. Nothing else needs it.")
        } else if AVCaptureDevice.default(for: .video) == nil {
            set("camera", "Camera for gestures and Mirror", .warn, "No camera found.")
        } else {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: set("camera", "Camera for gestures and Mirror", .ok, "Permission granted.")
            case .notDetermined: set("camera", "Camera for gestures and Mirror", .warn, "I will ask when you turn on the Mirror.")
            default: set("camera", "Camera for gestures and Mirror", .fail, "Permission denied.", pane: "Privacy_Camera")
            }
        }

        // 5b. Scudo condivisione: servono i titoli delle finestre
        if Prefs.shareShield == "spento" {
            set("shield", "Detect screen sharing", .warn, "Turned off in Settings > Listening.")
        } else if let sharing = CallGuard.isSharingScreen() {
            set("shield", "Detect screen sharing", .ok,
                sharing ? "On: you are sharing your screen right now." : "On: I can read the call apps' windows.")
        } else {
            set("shield", "Detect screen sharing", .warn,
                "I cannot read window titles: Screen & System Audio Recording permission is needed.", pane: "Privacy_ScreenCapture")
        }

        // 6. Font, icona, scorciatoie
        if NSFont(name: "NotTodayAI-Regular", size: 12) != nil {
            set("font", "Font Not Today, AI", .ok, "Caricato.")
        } else {
            set("font", "Font Not Today, AI", .fail, "Not loaded: the app is using the system font. Reinstall with build_app.sh.")
        }
        if Bundle.main.image(forResource: "MenuBarIcon") != nil {
            set("icon", "Menu bar icon", .ok, "Presente.")
        } else {
            set("icon", "Menu bar icon", .warn, "File missing: using the fallback icon.")
        }
        let failed = HotKeyCenter.shared.failed
        if failed.isEmpty {
            set("keys", "Shortcuts ⌃⌥L, ⌃⌥Space, ⌃⌥H, ⌃⌥C", .ok, "Registrate.")
        } else {
            set("keys", "Keyboard shortcuts", .warn,
                "\(failed.count) not registered: another app already uses the same combination.")
        }

        // 7. Cartelle
        let fm = FileManager.default
        let probe = SessionLog.folder.appendingPathComponent(".check")
        do {
            try fm.createDirectory(at: SessionLog.folder, withIntermediateDirectories: true)
            try "ok".write(to: probe, atomically: true, encoding: .utf8)
            try? fm.removeItem(at: probe)
            set("sessions", "Saving sessions", .ok, "Documents/Sherlock is writable.")
        } catch {
            set("sessions", "Saving sessions", .fail,
                "Cannot write to Documents/Sherlock: \(error.localizedDescription)", pane: "Privacy_FilesAndFolders")
        }
        let archive = Prefs.archiveFolder
        if !fm.fileExists(atPath: archive.path) {
            set("archive", "Your library", .warn,
                "The folder \(archive.lastPathComponent) does not exist yet: ideas will not use your materials.")
        } else if state.archiveFiles == 0 {
            set("archive", "Your library", .warn,
                "Folder empty or not read yet: add materials for personalised ideas.")
        } else {
            set("archive", "Your library", .ok, "\(state.archiveFiles) files read, \(state.archiveChunks) passages indexed.")
        }

        // 8. Note: server MCP configurati in Claude Code
        let servers = Self.mcpServers()
        for s in NoteService.allCases {
            let found = servers.contains { $0.lowercased() == s.server }
            let needed = s == .granola
            if found {
                set("mcp-\(s.server)", "\(s.rawValue) connection", .ok, "Configured in Claude Code. To really test it, use Test in the Notes tab.")
            } else {
                set("mcp-\(s.server)", "\(s.rawValue) connection", needed ? .fail : .warn,
                    "Not configured. In Terminal: \(s.setupCommand)")
            }
        }

        // 9. Apri al login (informativo)
        let login = SMAppService.mainApp.status == .enabled
        set("login", "Open at login", .ok, login ? "On." : "Off: Sherlock starts only when you open it.")

        // 10. Claude risponde e cerca sul web (in sequenza, per non consumare due richieste insieme)
        guard path != nil else { finish(); return }
        set("reply", "Claude answers with your subscription", .running, "Sending a test request…")
        set("web", "Web search (source and number checks)", .running, "Waiting…")
        Task {
            let start = Date()
            var replyLevel = CheckItem.Level.ok
            var replyDetail = ""
            do {
                let t = try await ClaudeCode.run(ClaudeRequest(model: Prefs.fastModel,
                                                               system: "Reply only with the word: connected",
                                                               prompt: "test", timeout: 60))
                replyDetail = "Answered in \(String(format: "%.1f", Date().timeIntervalSince(start))) seconds (\(Prefs.fastModel)): \(t.prefix(30))"
            } catch {
                replyLevel = .fail
                replyDetail = error.localizedDescription
            }
            let rl = replyLevel, rd = replyDetail
            DispatchQueue.main.async { self.set("reply", "Claude answers with your subscription", rl, rd) }
            guard rl == .ok else {
                DispatchQueue.main.async {
                    self.set("web", "Web search (source and number checks)", .warn, "Not tested: Claude has to answer first.")
                    self.finish()
                }
                return
            }

            let webStart = Date()
            var webLevel = CheckItem.Level.ok
            var webDetail = ""
            do {
                let t = try await ClaudeCode.run(ClaudeRequest(
                    model: Prefs.fastModel,
                    system: "Run a single web search and reply in one line: the result and the site you took it from.",
                    prompt: "What is the current population of Reykjavik according to its official statistics office?",
                    allowedTools: ["WebSearch"], maxTurns: 4, timeout: 90))
                webDetail = "Answered in \(String(format: "%.0f", Date().timeIntervalSince(webStart))) seconds: \(Prompt.clean(t).prefix(110))"
                if t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    webLevel = .warn
                    webDetail = "No result: source checking may not work."
                }
            } catch {
                webLevel = .fail
                webDetail = error.localizedDescription
            }
            let wl = webLevel, wd = webDetail
            DispatchQueue.main.async {
                self.set("web", "Web search (source and number checks)", wl, wd)
                self.finish()
            }
        }
    }

    private func finish() {
        running = false
        lastRun = Date()
        let lines = items.map { "\($0.level) · \($0.title) · \($0.detail)" }
        Log.write("health check:\n" + lines.joined(separator: "\n"))
    }

    /// Nomi dei server MCP nella configurazione di Claude Code (utente e progetti).
    static func mcpServers() -> [String] {
        let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude.json")
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        var names = Set<String>()
        if let top = obj["mcpServers"] as? [String: Any] { names.formUnion(top.keys) }
        if let projects = obj["projects"] as? [String: Any] {
            for case let p as [String: Any] in projects.values {
                if let m = p["mcpServers"] as? [String: Any] { names.formUnion(m.keys) }
            }
        }
        return Array(names)
    }
}
