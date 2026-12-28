import Foundation
import SwiftUI

enum Speaker: String, Hashable {
    case me = "Me"
    case others = "Others"
}

struct Segment: Identifiable {
    let id = UUID()
    let speaker: Speaker
    let text: String
    /// quando la frase si è chiusa
    let date: Date
    /// quando è cominciata (primo riconoscimento parziale), se noto
    var start: Date? = nil
}

enum Vote: Int {
    case none = 0
    case up = 1
    case down = -1
}

struct Verification {
    var status = ""
    var source = ""
    var note = ""
    var done = false
    var error: String?
}

struct Suggestion: Identifiable {
    let id = UUID()
    let trigger: String
    let date = Date()
    var answer = ""
    var answerDone = false
    var spunto = ""
    var opportunita = ""
    var provocazione = ""
    var bridgeDone = false
    var sources: [String] = []
    var verification: Verification?
    var error: String?
    var vote: Vote = .none
    /// vuoto per i suggerimenti automatici, altrimenti il tipo di richiesta (Risposta, Considerazione, Battuta, Domanda)
    var kind = ""

    var hasAnswer: Bool {
        let a = answer.lowercased()
        return !a.isEmpty && !a.lowercased().hasPrefix("no question") && !a.hasPrefix("nessuna domanda")
    }
}

/// Richieste rapide durante l'ascolto: partono subito sulla trascrizione, anche a frase non finita.
enum QuickAction: String, CaseIterable, Identifiable {
    case risposta = "Answer"
    case considerazione = "Insight"
    case battuta = "Quip"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .risposta: return "arrowshape.turn.up.left"
        case .considerazione: return "lightbulb"
        case .battuta: return "quote.bubble"
        }
    }

    var help: String {
        switch self {
        case .risposta: return "A ready answer to the last question"
        case .considerazione: return "A point of view to add right now"
        case .battuta: return "A short, witty line to say right now"
        }
    }

    /// Cosa chiedo a Claude. Se c'è una frase scelta, la richiesta si concentra su quella.
    func instruction(focus: String?) -> String {
        let target = focus.map { "this sentence: \"\($0)\"" }
        switch self {
        case .risposta:
            return "Write the answer the user can say right now " + (target.map { "a " + $0 } ?? "to the last question the others asked in the transcript, even if the sentence is unfinished") + ". Two or three sentences ready to say, in the first person. If there is no question, answer the last point the others raised."
        case .considerazione:
            return "Write an insight the user can add to the discussion right now" + (target.map { " starting from " + $0 } ?? "") + ": a useful point of view, drawing on the expertise described in the user's profile. Two or three sentences ready to say, with a concrete example."
        case .battuta:
            return "Write a quip the user can say right now" + (target.map { " in reply to " + $0 } ?? "") + ": a single short, witty sentence that fits a professional setting. No sarcasm towards the people present, no innuendo."
        }
    }
}

// MARK: scheda Formazione

/// Energia dell'aula, calcolata sul Mac negli ultimi 5 minuti.
struct Energy {
    var score = 0          // 0-100
    var label = "Detecting"
    var signals: [String] = []
    var ready = false
}

/// Cambio di passo: un'attività da proporre quando l'energia cala.
struct PaceIdea {
    var title = ""
    var why = ""
    var how = ""
    var module = ""
    var auto = false
    var date = Date()
    var error: String?
}

/// Approfondimento o collegamento: titolo breve e testo.
struct TrainingItem: Identifiable {
    let id = UUID()
    let title: String
    let body: String
}

/// Frase della sessione da trasformare in contenuto.
struct ContentIdea: Identifiable {
    let id = UUID()
    let quote: String
    let idea: String
    let channel: String
}

// MARK: scheda Registro

struct Commitment: Identifiable {
    let id = UUID()
    var who: String
    var what: String
    var when: String
    var done = false
}

/// Un dato citato durante la sessione e la sua verifica sul web.
struct NumberCheck: Identifiable {
    let id = UUID()
    let claim: String
    let speaker: Speaker
    let date = Date()
    var fact = ""
    var status = ""
    var source = ""
    var note = ""
    var done = false
    var error: String?
}

// MARK: gesti e specchio

/// I gesti che la camera riconosce sul tuo volto.
enum HandGesture: String, CaseIterable, Identifiable {
    case orecchio = "Touch my ear"
    case fronte = "Scratch my forehead"
    case bocca = "Finger or pen to my mouth"
    case pollice = "Thumbs up"

    var id: String { rawValue }
    var key: String {
        switch self {
        case .orecchio: return "orecchio"
        case .fronte: return "fronte"
        case .bocca: return "bocca"
        case .pollice: return "pollice"
        }
    }
    var icon: String {
        switch self {
        case .orecchio: return "ear"
        case .fronte: return "hand.point.up.left"
        case .bocca: return "mouth"
        case .pollice: return "hand.thumbsup"
        }
    }
    var defaultAction: GestureAction {
        switch self {
        case .orecchio: return .risposta
        case .fronte: return .considerazione
        case .bocca: return .battuta
        case .pollice: return .utile
        }
    }
    var action: GestureAction {
        GestureAction(rawValue: UserDefaults.standard.string(forKey: "gesture." + key) ?? "") ?? defaultAction
    }
}

/// Cosa fa un gesto.
enum GestureAction: String, CaseIterable, Identifiable {
    case nessuna = "Nothing"
    case risposta = "Answer"
    case considerazione = "Insight"
    case battuta = "Quip"
    case suggerisci = "Full suggestion"
    case utile = "Mark the line as useful"
    case compatto = "One line / panel"
    case ascolto = "Start or stop listening"

    var id: String { rawValue }
}

// MARK: termometro dichiarato

/// Una domanda breve da fare all'aula. Le risposte sono date volontariamente, a voce o in chat.
struct ThermoQuestion: Equatable {
    let text: String
    let scale: Bool   // true: risposta da 1 a 5, false: una parola
}

enum Thermo {
    static let questions: [ThermoQuestion] = [
        ThermoQuestion(text: "From 1 to 5, how useful is this part for you?", scale: true),
        ThermoQuestion(text: "One word for how you feel right now?", scale: false),
        ThermoQuestion(text: "From 1 to 5, how much energy do you have right now?", scale: true),
        ThermoQuestion(text: "In one word: what are you taking home so far?", scale: false),
        ThermoQuestion(text: "From 1 to 5, how clear is what we have covered?", scale: true)
    ]

    private static let numberWords = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "uno": 1, "due": 2, "tre": 3, "quattro": 4, "cinque": 5]
    private static let fillers: Set<String> = ["um", "uh", "er", "erm", "like", "basically", "actually", "literally", "so", "okay", "ok", "eh", "ehm", "allora", "boh", "mah", "beh"]

    /// Punteggi da 1 a 5 in una frase breve. "4 su 5" conta come 4.
    static func scores(in text: String) -> [Int] {
        let clean = text.lowercased().replacingOccurrences(of: #"\b(su|out of)\s+(5|cinque|five)\b"#, with: "", options: .regularExpression)
        let words = clean.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !words.isEmpty, words.count <= 8 else { return [] }
        return words.compactMap { w in
            if let n = Int(w), (1...5).contains(n) { return n }
            return numberWords[w]
        }
    }

    /// Una parola (o due) detta in risposta.
    static func word(in text: String) -> String? {
        let words = text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { !fillers.contains($0) }
        guard !words.isEmpty, words.count <= 3 else { return nil }
        return words.joined(separator: " ")
    }
}

/// Lo Specchio: misure descrittive del tuo volto. Non sono emozioni.
struct MirrorMetrics {
    var face = false
    var smile = 0.0        // 0-1, rispetto alla tua espressione neutra
    var brows = 0.0        // 0-1, sopracciglia alzate
    var gaze = 0.0         // quota dell'ultimo minuto con lo sguardo verso la camera
    var movement = 0.0     // 0-1, movimento della testa
}

/// Servizi di note collegati tramite MCP in Claude Code.
enum NoteService: String, CaseIterable, Identifiable {
    case granola = "Granola"
    case otter = "Otter"
    case readai = "Read.ai"

    var id: String { rawValue }
    /// nome del server in Claude Code: gli strumenti si chiamano mcp__<nome>__...
    var server: String {
        switch self {
        case .granola: return "granola"
        case .otter: return "otter"
        case .readai: return "readai"
        }
    }
    var url: String {
        switch self {
        case .granola: return "https://mcp.granola.ai/mcp"
        case .otter: return "https://mcp.otter.ai/mcp"
        case .readai: return "https://api.read.ai/mcp"
        }
    }
    var setupCommand: String {
        "claude mcp add --transport http --scope user \(server) \(url)"
    }
    /// Solo Granola accetta una trascrizione dall'esterno. Otter e Read.ai, via MCP, si leggono soltanto.
    var canWrite: Bool { self == .granola }
    var icon: String {
        switch self {
        case .granola: return "note.text"
        case .otter: return "waveform.badge.mic"
        case .readai: return "eyeglasses"
        }
    }
}

struct RadarMetrics {
    var othersShare = 0
    var questions = 0
    var minutesSinceOthers: Double?
    var wordsPerMinute = 0
    var recurring: [String] = []
}

struct BriefingFile: Identifiable {
    let id = UUID()
    let name: String
    let text: String
}

/// Le schede seguono il filo della sessione: prima, durante, dopo.
enum DrawerTab: String, CaseIterable, Identifiable {
    // prima
    case briefing = "Briefing"
    // durante
    case palco = "Stage"
    case ascolto = "Listening"
    case formazione = "Training"
    case coach = "Coach"
    case espressioni = "Expressions"
    // dopo
    case registro = "Log"
    case note = "Notes"

    var id: String { rawValue }

    enum Phase: String, CaseIterable { case prima = "Before", durante = "During", dopo = "After" }

    var phase: Phase {
        switch self {
        case .briefing: return .prima
        case .registro, .note: return .dopo
        default: return .durante
        }
    }

    /// Icone a contorno, una per gesto: preparare, rispondere, ascoltare, insegnare, allenare, osservare, annotare, archiviare.
    var icon: String {
        switch self {
        case .briefing: return "list.clipboard"
        case .palco: return "theatermasks"
        case .ascolto: return "ear"
        case .formazione: return "graduationcap"
        case .coach: return "figure.wave"
        case .espressioni: return "face.smiling"
        case .registro: return "checklist"
        case .note: return "tray.and.arrow.up"
        }
    }

    /// Una riga per capire a cosa serve, nei menu.
    var hint: String {
        switch self {
        case .briefing: return "Session context and materials"
        case .palco: return "Live transcript and lines"
        case .ascolto: return "Audio sources and how the room is going"
        case .formazione: return "Energy, change of pace, deep dives"
        case .coach: return "How you, or the person in front of you, speak"
        case .espressioni: return "Guide, Mirror and gestures"
        case .registro: return "Commitments, checked facts, email"
        case .note: return "Save the transcript"
        }
    }
}

enum Mode: String, CaseIterable, Identifiable {
    case formazione = "Training"
    case workshop = "Workshop"
    case call = "Sales call"
    case coaching = "Coaching"
    case meeting = "Meeting"
    case intervento = "Keynote or panel"
    case colloquio = "Interview"
    case publicSpeaking = "Public speaking coach"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .formazione: return "Classroom or webinar: answer participants and keep them engaged"
        case .workshop: return "Facilitation: questions, group dynamics, next steps"
        case .call: return "Client or partner: objections, needs, proposal"
        case .coaching: return "ICF ethics: reflections and powerful questions"
        case .meeting: return "Work meeting: decisions and connections"
        case .intervento: return "Keynote or panel: audience questions and anecdotes"
        case .colloquio: return "Job interview: credible questions and answers"
        case .publicSpeaking: return "I assess how the other person speaks: clarity, pace, impact"
        }
    }

    var promptContext: String {
        switch self {
        case .formazione:
            return "The user is running a training session. Questions come from participants. The answer must be educational, short and include a concrete example. The ideas should tie the point to the course goals and re-engage the room."
        case .workshop:
            return "The user is facilitating a workshop. The answer must help manage the group dynamic, summarise and move the work forward. The ideas suggest activities, questions for the group and ways to surface ideas."
        case .call:
            return "The user is on a call with a prospect or partner. The answer must be credible and handle any objections. The ideas should surface needs to explore, proposal opportunities and discovery questions."
        case .coaching:
            return "The user is running a coaching session under the ICF code of ethics. Do not suggest advice to give the client: the answer is at most a reflection or a powerful question. Idea is an observed pattern, Opportunity is a direction to explore, Challenge is a powerful question."
        case .meeting:
            return "The user is in a work meeting with colleagues or partners. The answer must be to the point. The ideas should lead to decisions, next steps and connections with the user's projects."
        case .intervento:
            return "The user is speaking to an audience (keynote, panel, round table). The answer must be memorable and quotable. The ideas suggest anecdotes, facts to check and questions to turn back to the audience."
        case .colloquio:
            return "The user is in a job interview or being interviewed. The answer must showcase the user's experience with concrete examples and results. The ideas suggest stories from the user's career and questions to ask the other person."
        case .publicSpeaking:
            return "The user is listening to someone speak in public or rehearse a talk, and will coach them on public speaking. The line is short, concrete spoken feedback: one strength and one thing to improve, with an example taken from what they said. Idea is an observation on style, Opportunity is an exercise to suggest, Challenge is a coaching question that helps them discover what to change on their own."
        }
    }

    var icon: String {
        switch self {
        case .formazione: return "graduationcap"
        case .workshop: return "puzzlepiece.extension"
        case .call: return "phone"
        case .coaching: return "figure.mind.and.body"
        case .meeting: return "person.3"
        case .intervento: return "megaphone"
        case .colloquio: return "person.text.rectangle"
        case .publicSpeaking: return "person.wave.2"
        }
    }

    var radarLabels: (String, String, String) {
        switch self {
        case .coaching: return ("Recurring", "Pattern", "Question")
        default: return ("Recurring", "Signal", "Move")
        }
    }
}

/// Un criterio della valutazione da coach di public speaking.
struct CoachScore: Identifiable {
    let id = UUID()
    let name: String
    let score: Int      // 1-5
    let note: String
}

/// Metriche sul tuo modo di parlare, in stile Read: calcolate in locale, senza AI.
struct CoachMetrics {
    var myShare = 0
    var wordsPerMinute = 0
    var fillers = 0
    var topFillers: [String] = []
    var myQuestions = 0
    var longestMonologue = 0   // secondi
}

final class AppState: ObservableObject {
    @Published var listening = false
    @Published var segments: [Segment] = []
    @Published var live: [Speaker: String] = [:]
    @Published var suggestions: [Suggestion] = []
    @Published var status = "Ready. Press ⌃⌥L to start listening."
    @Published var busy = false

    @Published var radar = RadarMetrics()
    @Published var radarLines: [String] = []
    @Published var radarBusy = false
    @Published var radarUpdated: Date?

    @Published var briefingFiles: [BriefingFile] = []
    @Published var briefing: String = UserDefaults.standard.string(forKey: "briefing") ?? "" {
        didSet { UserDefaults.standard.set(briefing, forKey: "briefing") }
    }
    @Published var briefingBusy = false
    @Published var dropTargeted = false

    // Interfaccia
    @Published var level: Double = 0
    @Published var levelMe: Double = 0
    @Published var levelOthers: Double = 0
    @Published var buffersMe = 0
    @Published var buffersOthers = 0
    @Published var micActive = false
    @Published var systemActive = false
    @Published var listeningSince: Date?
    @Published var tab: DrawerTab = .palco
    @Published var copiedKey: String?
    @Published var trafficHover = false
    @Published var zoomed = false
    @Published var askText = ""
    @Published var onboardingStep: Int? = UserDefaults.standard.bool(forKey: "tourDone") ? nil : 0
    @Published var coach = CoachMetrics()
    @Published var coachTarget: Speaker = Prefs.mode == .publicSpeaking ? .others : .me
    @Published var coachScores: [CoachScore] = []
    @Published var coachNotes: [String] = []
    @Published var coachBusy = false
    @Published var coachUpdated: Date?
    @Published var undetectable: Bool = UserDefaults.standard.object(forKey: "undetectable") as? Bool ?? true {
        didSet { UserDefaults.standard.set(undetectable, forKey: "undetectable") }
    }
    /// "sopra": pannello sempre in primo piano. "normale": finestra come le altre, con l'icona nel Dock.
    @Published var windowMode: String = UserDefaults.standard.string(forKey: "windowMode") ?? "sopra" {
        didSet { UserDefaults.standard.set(windowMode, forKey: "windowMode") }
    }
    @Published var appearance: String = UserDefaults.standard.string(forKey: "appearance") ?? "auto" {
        didSet { UserDefaults.standard.set(appearance, forKey: "appearance") }
    }

    @Published var archiveFiles = 0
    @Published var archiveChunks = 0

    // Formazione
    @Published var energy = Energy()
    @Published var pace: PaceIdea?
    @Published var paceBusy = false
    @Published var deepDives: [TrainingItem] = []
    @Published var links: [TrainingItem] = []
    @Published var trainingBusy = false
    @Published var trainingUpdated: Date?
    @Published var contentIdeas: [ContentIdea] = []
    @Published var contentBusy = false
    @Published var catalogInfo = ""

    // Registro
    @Published var commitments: [Commitment] = []
    @Published var commitBusy = false
    @Published var numberChecks: [NumberCheck] = []
    @Published var manualClaim = ""
    @Published var clientName: String = UserDefaults.standard.string(forKey: "clientName") ?? "" {
        didSet { UserDefaults.standard.set(clientName, forKey: "clientName") }
    }
    @Published var clientCard = ""
    @Published var clientBusy = false
    @Published var followUpTo = ""
    @Published var followUpSubject = ""
    @Published var followUp = ""
    @Published var followUpBusy = false

    // Gesti, Specchio, intuizioni
    @Published var cameraOn = false
    @Published var cameraError: String?
    @Published var mirrorOn = false
    @Published var mirror = MirrorMetrics()
    @Published var lastGesture: String?
    @Published var gestureToast: String?
    @Published var insight = ""
    @Published var insightActive = false

    // Termometro dichiarato
    @Published var thermoQuestion: ThermoQuestion?
    @Published var thermoCollecting = false
    @Published var thermoUntil: Date?
    @Published var thermoVotes: [Int] = []
    @Published var thermoWords: [String] = []
    @Published var thermoLast: Double?
    @Published var thermoPrev: Double?
    @Published var thermoCount = 0
    @Published var thermoAt: Date?

    // Note
    @Published var noteStatus: [String: String] = [:]
    @Published var noteBusy: String?

    @Published var report = ""
    @Published var reportBusy = false

    // Coach dal vivo e avvisi (idee da Call.md)
    @Published var nudge: Nudge?
    @Published var notice: LiveNotice?
    @Published var sharingScreen = false

    @Published var compact = UserDefaults.standard.bool(forKey: "compact") {
        didSet { UserDefaults.standard.set(compact, forKey: "compact") }
    }

    func modify(_ id: UUID, _ change: (inout Suggestion) -> Void) {
        guard let i = suggestions.firstIndex(where: { $0.id == id }) else { return }
        change(&suggestions[i])
    }
}

enum Prefs {
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            "fastModel": "haiku",
            "deepModel": "sonnet",
            "claudePath": "",
            "fastStart": true,
            "language": "en-US",
            "captureMic": true,
            "captureSystem": true,
            "triggerOnMic": false,
            "autoAnalyze": true,
            "minWords": 40,
            "minInterval": 20,
            "sessionNotes": "",
            "mode": Mode.formazione.rawValue,
            "opacity": 0.94,
            "radarEnabled": true,
            "radarMinutes": 4,
            "verifyEnabled": true,
            "postSession": true,
            "briefingTools": "",
            "archivePath": "",
            "liveSuggestions": true,
            "catalogSource": "",
            "autoPace": true,
            "autoTraining": true,
            "autoCommitments": true,
            "autoNumbers": true,
            "granolaAuto": false,
            "clientUseGranola": false,
            "clientUseOtter": false,
            "clientUseReadai": false,
            "mailSignature": Prefs.defaultSignature,
            "gesturesOn": false,
            "insightAlerts": true,
            "cameraTermsAccepted": false,
            "liveCoach": true,
            "shareShield": "avviso",
            "callWatch": true,
            "autoStop": true,
            "consentNotice": true
        ])
    }

    private static var d: UserDefaults { .standard }

    private static func string(_ key: String, _ fallback: String) -> String {
        let v = (d.string(forKey: key) ?? "").trimmingCharacters(in: .whitespaces)
        return v.isEmpty ? fallback : v
    }

    static var fastModel: String { string("fastModel", "haiku") }
    static var deepModel: String { string("deepModel", "sonnet") }
    static var claudePath: String { d.string(forKey: "claudePath") ?? "" }
    static var fastStart: Bool { d.bool(forKey: "fastStart") }
    static var language: String { string("language", "en-US") }
    static var captureMic: Bool { d.bool(forKey: "captureMic") }
    static var captureSystem: Bool { d.bool(forKey: "captureSystem") }
    static var triggerOnMic: Bool { d.bool(forKey: "triggerOnMic") }
    static var autoAnalyze: Bool { d.bool(forKey: "autoAnalyze") }
    static var minWords: Int { max(5, d.integer(forKey: "minWords")) }
    static var minInterval: Double { Double(max(5, d.integer(forKey: "minInterval"))) }
    static var sessionNotes: String { d.string(forKey: "sessionNotes") ?? "" }
    static var mode: Mode { Mode(rawValue: d.string(forKey: "mode") ?? "") ?? .formazione }
    static var radarEnabled: Bool { d.bool(forKey: "radarEnabled") }
    static var radarMinutes: Double { Double(max(1, d.integer(forKey: "radarMinutes"))) }
    static var verifyEnabled: Bool { d.bool(forKey: "verifyEnabled") }
    static var postSession: Bool { d.bool(forKey: "postSession") }
    static var liveSuggestions: Bool { d.bool(forKey: "liveSuggestions") }

    static let defaultSignature = ""
    /// how the app greets you and how prompts call you (Settings > General)
    static var userName: String { string("userName", "").trimmingCharacters(in: .whitespaces) }
    static var catalogSource: String { (d.string(forKey: "catalogSource") ?? "").trimmingCharacters(in: .whitespaces) }
    static var autoPace: Bool { d.bool(forKey: "autoPace") }
    static var autoTraining: Bool { d.bool(forKey: "autoTraining") }
    static var autoCommitments: Bool { d.bool(forKey: "autoCommitments") }
    static var autoNumbers: Bool { d.bool(forKey: "autoNumbers") }
    static var granolaAuto: Bool { d.bool(forKey: "granolaAuto") }
    static var gesturesOn: Bool { d.bool(forKey: "gesturesOn") }
    static var insightAlerts: Bool { d.bool(forKey: "insightAlerts") }
    static var cameraTermsAccepted: Bool { d.bool(forKey: "cameraTermsAccepted") }
    static var liveCoach: Bool { d.bool(forKey: "liveCoach") }
    /// cosa fare quando condividi lo schermo: "spento", "avviso", "riga" (una riga), "nascondi"
    static var shareShield: String { string("shareShield", "avviso") }
    static var callWatch: Bool { d.bool(forKey: "callWatch") }
    static var autoStop: Bool { d.bool(forKey: "autoStop") }
    static var consentNotice: Bool { d.bool(forKey: "consentNotice") }
    static var mailSignature: String { string("mailSignature", defaultSignature) }
    /// Servizi di note da consultare per la scheda cliente.
    static var clientTools: [String] {
        var t: [String] = []
        if d.bool(forKey: "clientUseGranola") { t.append("mcp__" + NoteService.granola.server) }
        if d.bool(forKey: "clientUseOtter") { t.append("mcp__" + NoteService.otter.server) }
        if d.bool(forKey: "clientUseReadai") { t.append("mcp__" + NoteService.readai.server) }
        return t
    }
    /// Le modalità in cui ha senso misurare l'energia dell'aula.
    static var isTrainingMode: Bool { [.formazione, .workshop, .intervento].contains(mode) }

    static func instructions(for mode: Mode) -> String {
        d.string(forKey: "instructions." + mode.rawValue) ?? ""
    }

    static func setInstructions(_ text: String, for mode: Mode) {
        d.set(text, forKey: "instructions." + mode.rawValue)
    }
    static var briefingTools: [String] {
        (d.string(forKey: "briefingTools") ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
    static var archiveFolder: URL {
        let custom = (d.string(forKey: "archivePath") ?? "").trimmingCharacters(in: .whitespaces)
        if !custom.isEmpty {
            return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath, isDirectory: true)
        }
        return SessionLog.folder.appendingPathComponent("Library", isDirectory: true)
    }
}

func onMain(_ work: @escaping () -> Void) {
    if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
}
