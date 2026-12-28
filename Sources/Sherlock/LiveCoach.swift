import Foundation
import AppKit
import CoreAudio
import CoreGraphics

// The rules, thresholds and detections in this file adapt the logic of Call.md by VideoDB
// (github.com/video-db/call.md, MIT License, Copyright (c) 2026 Spext Labs Inc.),
// rewritten in Swift and adapted to Sherlock's modes. See THIRD_PARTY_NOTICES.md.

// MARK: - avvisi

/// Un consiglio del coach dal vivo: regole fisse sulla trascrizione, senza AI.
struct Nudge: Identifiable, Equatable {
    enum Kind: String { case unanswered, monologue, talkSoft, talkHard, questions, pace, nextSteps }
    let id = UUID()
    let kind: Kind
    let message: String
    /// per le domande rimaste senza risposta: le loro parole
    let question: String?
    let at: Date
    var resolved = false

    var icon: String {
        switch kind {
        case .unanswered: return "questionmark.bubble"
        case .monologue: return "waveform"
        case .talkSoft, .talkHard: return "person.2.wave.2"
        case .questions: return "questionmark.circle"
        case .pace: return "speedometer"
        case .nextSteps: return "flag.checkered"
        }
    }
}

/// Un avviso con pulsanti, nell'area fissa in alto.
struct LiveNotice: Identifiable, Equatable {
    enum Kind: String { case callDetected, meetingOver, consent, sharing }
    let id = UUID()
    let kind: Kind
    let icon: String
    let title: String
    let text: String
    let primary: String
    let secondary: String?
}

// MARK: - coach dal vivo

/// Consigli mentre parli: domande rimaste senza risposta, monologhi, chi tiene la parola,
/// poche domande, ritmo troppo veloce, prossimi passi. Al massimo uno ogni due minuti,
/// mai lo stesso entro dieci.
final class LiveCoach {
    struct Line {
        let me: Bool
        let text: String
        let start: TimeInterval   // secondi dall'inizio della sessione
        let end: TimeInterval
        var duration: TimeInterval { max(0, end - start) }
    }

    // soglie (Call.md)
    private let cooldown: TimeInterval = 120
    private let sameKindCooldown: TimeInterval = 600
    private let window: TimeInterval = 300
    private let minSpeech: TimeInterval = 60
    private let monologueSec: TimeInterval = 45
    private let monologueGap: TimeInterval = 3      // Call.md usa 2 s: qui i tempi sono stimati
    private let questionsAfter: TimeInterval = 180
    private let secondsPerQuestion: TimeInterval = 120
    private let questionTolerance = 0.5
    private let paceWpm = 180.0
    private let minPaceSpeech: TimeInterval = 30
    private let unansweredAfter: TimeInterval = 20
    private let backchannelChars = 12
    private let backchannelGap: TimeInterval = 3
    private let nextStepsMarks: [TimeInterval] = [1200, 1800]
    private let resolvedWithin: TimeInterval = 120

    private var lastAt = Date.distantPast
    private var kindLast: [Nudge.Kind: Date] = [:]
    private var handled = Set<Int>()
    private var marksDone = Set<Int>()

    func reset() {
        lastAt = .distantPast
        kindLast = [:]
        handled = []
        marksDone = []
    }

    // MARK: testo

    static func words(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).filter { $0.contains(where: { $0.isLetter || $0.isNumber }) }.count
    }

    static func letters(_ text: String) -> Int {
        text.filter { $0.isLetter || $0.isNumber }.count
    }

    private static let questionStarts = [
        "come ", "perché", "perche ", "cosa ", "che cosa", "quando ", "quanto", "quanti", "quante",
        "chi ", "dove ", "qual", "secondo te", "secondo lei", "secondo voi", "mi sai", "ci puoi",
        "ci può", "puoi ", "può ", "è possibile", "si può", "in che modo", "mi spieghi",
        "what ", "how ", "why ", "could you", "can you"
    ]

    /// Una domanda: un punto interrogativo che chiude una frase, oppure l'attacco tipico di una domanda.
    static func isQuestion(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let chars = Array(t)
        for (i, c) in chars.enumerated() where c == "?" || c == "¿" || c == "？" {
            // dentro un link il ? è seguito da lettere o simboli: non è una domanda
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if let n = next, n.isLetter || n.isNumber || "=&%/#_+-".contains(n) { continue }
            return true
        }
        let l = t.lowercased()
        return questionStarts.contains { l.hasPrefix($0) }
    }

    /// L'ultima frase interrogativa di una riga, accorciata.
    static func lastQuestion(_ text: String) -> String {
        let parts = text.split(omittingEmptySubsequences: true, whereSeparator: { ".!?…".contains($0) })
        var pick = text
        var cursor = text.startIndex
        for p in parts {
            if let r = text.range(of: p, range: cursor..<text.endIndex) {
                let after = r.upperBound < text.endIndex ? text[r.upperBound] : " "
                cursor = r.upperBound
                if after == "?" { pick = String(p) + "?" }
            }
        }
        return shorten(pick.trimmingCharacters(in: .whitespaces), 140)
    }

    static func shorten(_ text: String, _ max: Int) -> String {
        guard text.count > max else { return text }
        let cut = String(text.prefix(max - 1))
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > Int(Double(max) * 0.6) {
            return String(cut[..<space]) + "…"
        }
        return cut + "…"
    }

    /// Righe con inizio e fine in secondi dall'inizio. Se manca l'inizio vero lo stimo a 150 parole al minuto.
    static func lines(_ segments: [Segment], since start: Date) -> [Line] {
        segments.map { s in
            let end = s.date.timeIntervalSince(start)
            let begin: TimeInterval
            if let st = s.start {
                begin = st.timeIntervalSince(start)
            } else {
                let spoken = min(60, max(0.5, Double(words(s.text)) / 2.5))
                begin = end - spoken
            }
            return Line(me: s.speaker == .me, text: s.text, start: max(0, min(begin, end)), end: max(0, end))
        }
    }

    // MARK: metriche

    private func overlap(_ l: Line, _ from: TimeInterval, _ to: TimeInterval) -> TimeInterval {
        max(0, min(l.end, to) - max(l.start, from))
    }

    /// I tuoi "sì", "certo", "mm" mentre gli altri continuano: non sono una risposta.
    private func backchannels(_ lines: [Line]) -> Set<Int> {
        var out = Set<Int>()
        let short: (Line) -> Bool = { $0.me && Self.letters($0.text) <= self.backchannelChars }
        var k = 0
        while k < lines.count {
            guard short(lines[k]) else { k += 1; continue }
            var e = k
            while e + 1 < lines.count, short(lines[e + 1]) { e += 1 }
            if k > 0, e + 1 < lines.count {
                let prev = lines[k - 1], next = lines[e + 1]
                if !prev.me, !next.me, next.start - lines[e].end <= backchannelGap,
                   Self.letters(next.text) > backchannelChars {
                    for x in k...e { out.insert(x) }
                }
            }
            k = e + 1
        }
        return out
    }

    /// Domande degli altri a cui non hai risposto entro 20 secondi dalla fine del loro turno.
    private func unanswered(_ lines: [Line], now: TimeInterval) -> [(at: TimeInterval, text: String)] {
        let quiet = backchannels(lines)
        var out: [(at: TimeInterval, text: String)] = []
        for i in lines.indices {
            let s = lines[i]
            guard !s.me, Self.isQuestion(s.text) else { continue }
            var turnEnd = s.end
            var superseded = false
            var k = i + 1
            while k < lines.count {
                let n = lines[k]
                if quiet.contains(k) { k += 1; continue }
                if n.me || n.start - turnEnd >= unansweredAfter { break }
                turnEnd = max(turnEnd, n.end)
                if Self.isQuestion(n.text) { superseded = true; break }
                k += 1
            }
            if superseded || now - turnEnd < unansweredAfter { continue }
            let replied = lines.indices.contains { j in
                j > i && lines[j].me && !quiet.contains(j) && lines[j].start - turnEnd <= unansweredAfter
            }
            if !replied { out.append((at: s.start, text: Self.lastQuestion(s.text))) }
        }
        return out
    }

    /// Da quanti secondi parli senza che intervenga nessuno.
    private func currentMonologue(_ lines: [Line], now: TimeInterval) -> TimeInterval {
        guard let last = lines.last, last.me, now - last.end < 8 else { return 0 }
        var start = last.start
        for l in lines.dropLast().reversed() {
            if !l.me || start - l.end >= monologueGap { break }
            start = l.start
        }
        return last.end - start
    }

    private func pace(_ lines: [Line], from: TimeInterval, to: TimeInterval) -> Int {
        var w = 0.0, sec = 0.0
        for l in lines where l.me && l.duration > 0 {
            let ov = overlap(l, from, to)
            guard ov > 0 else { continue }
            w += Double(Self.words(l.text)) * ov / l.duration
            sec += ov
        }
        return sec >= minPaceSpeech ? Int((w / (sec / 60)).rounded()) : 0
    }

    // MARK: decisione

    /// Il consiglio da mostrare adesso, oppure nil. Le regole dipendono dalla modalità:
    /// in aula è normale che parli tu, quindi niente richiami su monologhi e tempo di parola.
    func evaluate(segments: [Segment], sessionStart: Date, mode: Mode, now: Date = Date()) -> Nudge? {
        guard now.timeIntervalSince(lastAt) >= cooldown else { return nil }
        let nowSec = now.timeIntervalSince(sessionStart)
        let lines = Self.lines(segments, since: sessionStart)
        guard !lines.isEmpty else { return nil }

        let conversation: Bool
        var talkSoft = 0.65, talkHard = 0.75
        switch mode {
        case .call, .meeting, .colloquio: conversation = true
        case .coaching: conversation = true; talkSoft = 0.45; talkHard = 0.60   // il coach ascolta più che parlare
        case .formazione, .workshop, .intervento, .publicSpeaking: conversation = false
        }

        var pick: (Nudge.Kind, String, String?)?

        // 1. una loro domanda rimasta senza risposta (vale anche in aula)
        if mode != .publicSpeaking,
           let q = unanswered(lines, now: nowSec).last(where: { !handled.contains(Int($0.at)) && nowSec - $0.at < 180 }) {
            handled.insert(Int(q.at))
            pick = (.unanswered, "They asked you: \"\(q.text)\" Go back to it.", q.text)
        }

        let from = max(0, nowSec - window)
        let meWin = lines.filter { $0.me }.reduce(0) { $0 + overlap($1, from, nowSec) }
        let themWin = lines.filter { !$0.me }.reduce(0) { $0 + overlap($1, from, nowSec) }
        let speech = meWin + themWin
        let share = speech > 0 ? meWin / speech : 0.5

        if pick == nil, conversation {
            let mono = currentMonologue(lines, now: nowSec)
            if mono > monologueSec {
                pick = (.monologue, "You have been talking for \(Int(mono)) seconds straight. Hand it over.", nil)
            } else if nowSec >= minSpeech, speech >= minSpeech, share > talkHard {
                pick = (.talkHard, "In the last five minutes you held about \(Int((share * 100).rounded()))% of the talk time. Pause and ask.", nil)
            } else if nowSec >= minSpeech, speech >= minSpeech, share > talkSoft {
                pick = (.talkSoft, "You did most of the talking in the last five minutes. Give the floor back with a question.", nil)
            }
        }

        if pick == nil, mode == .call || mode == .meeting {
            for mark in nextStepsMarks where nowSec >= mark && nowSec < mark + 60 && !marksDone.contains(Int(mark)) {
                marksDone.insert(Int(mark))
                pick = (.nextSteps, "You are \(Int(mark / 60)) minutes in. Agree next steps, owners and deadlines.", nil)
                break
            }
        }

        if pick == nil, conversation, nowSec >= questionsAfter {
            let expected = nowSec / secondsPerQuestion
            let mine = lines.filter { $0.me && Self.isQuestion($0.text) }.count
            if Double(mine) < expected * questionTolerance {
                pick = (.questions, "You have asked few questions so far. An open question gets the other side talking.", nil)
            }
        }

        if pick == nil, nowSec >= minSpeech {
            let wpm = pace(lines, from: from, to: nowSec)
            if Double(wpm) > paceWpm {
                pick = (.pace, "You are going fast: about \(wpm) words per minute. Slow down and leave pauses.", nil)
            }
        }

        guard let chosen = pick else { return nil }
        let (kind, message, question) = chosen
        if kind != .unanswered, let last = kindLast[kind], now.timeIntervalSince(last) < sameKindCooldown { return nil }
        lastAt = now
        kindLast[kind] = now
        return Nudge(kind: kind, message: message, question: question, at: now)
    }

    /// Il consiglio è stato seguito? Si vede dalle frasi dette dopo: per i tipi con un segno chiaro.
    func resolved(_ nudge: Nudge, segments: [Segment]) -> Bool {
        let after = segments.filter { s in
            let t = (s.start ?? s.date).timeIntervalSince(nudge.at)
            return t >= 0 && t <= resolvedWithin
        }
        let spoke: (Speaker) -> Bool = { who in
            after.contains { $0.speaker == who && Self.letters($0.text) > self.backchannelChars }
        }
        switch nudge.kind {
        case .monologue, .talkSoft, .talkHard: return spoke(.others)
        case .unanswered: return spoke(.me)
        case .questions: return after.contains { $0.speaker == .me && Self.isQuestion($0.text) }
        case .pace, .nextSteps: return false
        }
    }
}

// MARK: - guardiano della call

/// Due controlli fuori dall'ascolto: se stai condividendo lo schermo e se un'altra app usa il microfono.
enum CallGuard {
    private static let browsers: Set<String> = [
        "Google Chrome", "Google Chrome Beta", "Google Chrome Dev", "Google Chrome Canary", "Chromium",
        "Microsoft Edge", "Microsoft Edge Beta", "Microsoft Edge Dev", "Brave Browser", "Arc", "Vivaldi", "Opera"
    ]

    /// true se una app di call mostra la sua barra di condivisione, false se no,
    /// nil se non posso saperlo (manca il permesso Registrazione schermo: i titoli arrivano vuoti).
    static func isSharingScreen() -> Bool? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        var anyTitle = false
        for w in list {
            let app = w[kCGWindowOwnerName as String] as? String ?? ""
            let title = w[kCGWindowName as String] as? String ?? ""
            let layer = (w[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let bounds = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
            let width = (bounds["Width"] as? NSNumber)?.doubleValue ?? 0
            let height = (bounds["Height"] as? NSNumber)?.doubleValue ?? 0
            let t = title.lowercased()
            if !title.isEmpty { anyTitle = true }

            // Zoom: "zoom share toolbar window" e "zoom share statusbar window"
            if app.lowercased() == "zoom.us", t.hasPrefix("zoom share"), t.hasSuffix("window") { return true }
            // Meet e ogni call nel browser: la barra "… is sharing your screen." / "… sta condividendo …"
            if browsers.contains(app),
               t.contains("is sharing your screen") || t.contains("is sharing a window") || t.contains("is sharing a ")
                || t.contains("sta condividendo") || t.contains("condivide lo schermo") {
                return true
            }
            // Teams: la barra di controllo della condivisione
            if app.hasPrefix("Microsoft Teams"),
               t.contains("sharing control bar") || t.contains("sharing toolbar") || t.contains("controllo condivisione")
                || t.contains("barra di condivisione") {
                return true
            }
            // Slack: il bordo senza titolo attorno a ciò che condividi in un huddle
            if app == "Slack", title.isEmpty, layer > 0, min(width, height) >= 200 { return true }
        }
        if !list.isEmpty && !anyTitle { return nil }
        return false
    }

    /// Il microfono predefinito è in uso da qualche app (quando Sherlock non ascolta: un'altra app).
    static func micInUse() -> Bool {
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == 0,
              device != 0 else { return false }
        var running = UInt32(0)
        size = UInt32(MemoryLayout<UInt32>.size)
        address.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == 0 else { return false }
        return running != 0
    }

    private static let callApps: [String: String] = [
        "us.zoom.xos": "Zoom",
        "com.microsoft.teams2": "Teams",
        "com.microsoft.teams": "Teams",
        "com.tinyspeck.slackmacgap": "Slack",
        "com.apple.FaceTime": "FaceTime",
        "com.cisco.webexmeetingsapp": "Webex",
        "Cisco-Systems.Spark": "Webex",
        "com.hnc.Discord": "Discord",
        "net.whatsapp.WhatsApp": "WhatsApp"
    ]

    /// Il nome dell'app di call aperta, se ce n'è una nota.
    static func runningCallApp() -> String? {
        for app in NSWorkspace.shared.runningApplications {
            if let id = app.bundleIdentifier, let name = callApps[id] { return name }
        }
        return nil
    }
}
