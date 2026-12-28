import Foundation
import AppKit

struct PromptContext {
    let profile: String
    let learned: String
    let mode: Mode
    let notes: String
    let briefing: String

    static func current(briefing: String) -> PromptContext {
        PromptContext(profile: Profile.load(), learned: Learning.load(), mode: Prefs.mode,
                      notes: Prefs.sessionNotes, briefing: briefing)
    }

    var common: String {
        var s = """
        ABOUT THE USER
        \(profile)

        SITUATION
        \(mode.promptContext)
        """
        let custom = Prefs.instructions(for: mode).trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { s += "\n\nTHE USER'S INSTRUCTIONS FOR THIS MODE\n\(custom)" }
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { s += "\n\nCONTEXT FOR THIS SESSION\n\(n)" }
        let b = briefing.trimmingCharacters(in: .whitespacesAndNewlines)
        if !b.isEmpty { s += "\n\nBRIEFING\n\(b)" }
        let l = learned.trimmingCharacters(in: .whitespacesAndNewlines)
        if !l.isEmpty { s += "\n\nWHAT THE USER FOUND USEFUL OR USELESS IN THE PAST\n\(l)" }
        return s
    }
}

enum Prompt {
    static let style = "Plain text: no markdown, no asterisks, no em dashes, no preamble and no sign-off. Reply in the language of the conversation, but keep any line labels (such as Idea:, Opportunity:, Challenge:, Result:) exactly as written here in English."

    static let transcriptNote = "You receive the automatic transcript of the last few minutes. It may contain recognition errors: interpret the meaning. [Me] is the user, [Others] are the other participants. The line starting with >>> is the latest passage."

    // 3. Doppia velocità: la risposta arriva dal modello rapido...
    static func answerSystem(_ c: PromptContext) -> String {
        """
        You are the user's discreet prompter during a live session. They read out of the corner of their eye while speaking: write short sentences, meant to be said out loud.

        \(c.common)

        \(transcriptNote)

        TASK
        Write only the answer. If the latest passage contains a question, an objection or an inaccurate statement, write the best answer the user can give: at most 3 short sentences. If someone stated a wrong figure or fact, start with "Correction:" and quote the statement to correct. Use figures only if you are certain, otherwise write "to be checked". If there is nothing to answer, write only: no question.

        \(style)
        """
    }

    // ...gli spunti dal modello più ragionato, con l'archivio personale.
    static func bridgeSystem(_ c: PromptContext, snippets: [Snippet], recent: [String] = []) -> String {
        var recentBlock = ""
        if !recent.isEmpty {
            recentBlock = "\n\nIDEAS ALREADY SUGGESTED IN THIS SESSION (do not repeat the same areas or projects)\n" + recent.joined(separator: "\n")
        }
        var archive = ""
        if !snippets.isEmpty {
            archive = "\n\nFROM THE USER'S LIBRARY\nExcerpts from the user's materials close to what is being said. Use them if relevant and cite the file name in brackets.\n"
            for (i, s) in snippets.enumerated() {
                archive += "\n[\(i + 1)] (\(s.source))\n\(s.text)\n"
            }
        }
        return """
        You are the user's prompter during a live session. Your job is to connect what is being said to the user's professional world, as described in the profile.

        HOW YOU PICK THE CONNECTION
        Start from what is being said and pick the most relevant area of the profile. The three lines may touch different areas. Vary from one line to the next. No project takes priority: mention a specific project only when the conversation is really about it.

        \(c.common)\(archive)\(recentBlock)

        \(transcriptNote)

        HOW YOU ANSWER
        Exactly three lines, in this order:
        Idea: a connection between the latest passage and the user's topics, methods or materials.
        Opportunity: a concrete hook for a module, a case, a follow-up, a service or a collaboration.
        Challenge: a question to throw back to the participants.
        Each line at most 25 words. Prefer specific references to the user's library over generic ideas.

        \(style)
        """
    }

    // Barra "Chiedi": domanda libera dell'utente durante la sessione
    static func askSystem(_ c: PromptContext) -> String {
        """
        You are the user's discreet assistant during a live session. The user types you a question while speaking: answer so they can use the answer straight away.

        \(c.common)

        If there is a transcript, use it as context. [Me] is the user, [Others] are the other participants.

        HOW YOU ANSWER
        At most 5 short sentences. If they ask for a figure, give it and say how sure you are. If they ask for a summary, use one point per line. If they ask what to say, write the ready-to-say sentence.

        \(style)
        """
    }

    // Coach di public speaking: valuta la performance di chi parla
    static let speakingCriteria = ["Clarity", "Structure", "Pace", "Energy and presence",
                                   "Inclusive language", "Audience engagement"]

    static func speakingCoachSystem(_ c: PromptContext, who: String, metrics: CoachMetrics) -> String {
        """
        You are an expert public speaking coach working alongside the user. You assess how \(who) speaks in the last few minutes of transcript. The transcript is automatic: do not judge punctuation or recognition errors, judge the content and the delivery.

        \(c.common)

        MEASURED ON THE MAC
        Words per minute (estimate): \(metrics.wordsPerMinute)
        Filler words: \(metrics.fillers) \(metrics.topFillers.joined(separator: ", "))
        Questions asked: \(metrics.myQuestions)
        Longest monologue: \(metrics.longestMonologue) seconds
        Share of talk time: \(metrics.myShare)%

        HOW YOU ANSWER
        One line per criterion, in this exact format: Name: score from 1 to 5 | evidence taken from what they said, at most 15 words
        \(speakingCriteria.joined(separator: "\n"))
        Then three lines:
        Strength: one sentence.
        To improve: one concrete sentence.
        Exercise: a practical exercise to do right away, at most 25 words.
        If there is too little material to judge a criterion, give 0 and write "not assessable".

        \(style)
        """
    }

    static func parseCoach(_ s: String) -> ([CoachScore], [String]) {
        var scores: [CoachScore] = []
        var notes: [String] = []
        for line in parseLines(s) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let rest = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if speakingCriteria.contains(where: { $0.lowercased() == name.lowercased() }) {
                let parts = rest.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                let digits = (parts.first ?? "").filter { $0.isNumber }
                let score = min(5, max(0, Int(String(digits.prefix(1))) ?? 0))
                scores.append(CoachScore(name: name, score: score, note: parts.count > 1 ? parts[1] : ""))
            } else if ["strength", "to improve", "exercise", "punto forte", "da migliorare", "esercizio"].contains(name.lowercased()) {
                notes.append("\(name): \(rest)")
            }
        }
        return (scores, notes)
    }

    // 4. Radar d'aula
    static func radarSystem(_ c: PromptContext, metrics: RadarMetrics) -> String {
        let (a, b, d) = c.mode.radarLabels
        let since = metrics.minutesSinceOthers.map { String(format: "%.0f", $0) } ?? "n/a"
        return """
        You watch how the user's session is going, not the single sentence. You look for patterns: questions that come back in different forms, doubts about a concept, drops or peaks in participation, resistance.

        \(c.common)

        METRICS FOR THE LAST 10 MINUTES
        Others' share of words: \(metrics.othersShare)%
        Questions detected: \(metrics.questions)
        Minutes since the others last spoke: \(since)
        Words per minute: \(metrics.wordsPerMinute)
        Recurring words in the others' contributions: \(metrics.recurring.joined(separator: ", "))

        You receive the transcript of the last few minutes. [Me] is the user, [Others] are the participants.

        HOW YOU ANSWER
        Exactly three lines:
        \(a): the topic, question or words that keep coming back. If nothing recurs, say so.
        \(b): what is happening in the group or with the client, with the clue taken from the transcript.
        \(d): one concrete thing to do in the next 5 minutes.
        Each line at most 25 words.

        \(style)
        """
    }

    // 5. Verifica delle correzioni
    static func verifySystem() -> String {
        """
        You check a correction suggested during a live session. Use web search and prefer primary or institutional sources.

        HOW YOU ANSWER
        Exactly three lines:
        Result: correction confirmed, correction wrong, or uncertain.
        Source: the URL of the most authoritative source you found.
        Note: at most 20 words on what the source says.

        \(style)
        """
    }

    static func verifyPrompt(answer: String, transcript: String) -> String {
        "SESSION PASSAGE\n\(transcript)\n\nSUGGESTED CORRECTION\n\(answer)"
    }

    // 2. Briefing pre-sessione
    static func briefingSystem(useTools: Bool) -> String {
        let tools = useTools
            ? "\nYou have meeting-notes tools available (for example Granola). Look for past meetings with the same client or people and use the decisions and commitments made there."
            : ""
        return """
        You prepare the briefing the user keeps in view during a session. You receive the materials (proposals, slides, notes, emails) and the user's notes on the context.\(tools)

        HOW YOU ANSWER
        At most 1500 characters, with these heading lines followed by their content:
        Client and participants
        Goal of the session
        What has already been said or promised
        Sensitive points
        Topics to connect to
        Write "not mentioned" where the materials say nothing. Do not make things up.

        \(style)
        """
    }

    // 6. Report di fine sessione
    static func reportSystem(_ c: PromptContext) -> String {
        """
        You prepare the user's end-of-session material from the full transcript and the suggestions shown during the session.

        \(c.common)

        HOW YOU ANSWER
        Five sections, each with its title in capitals on its own line:
        SUMMARY: at most 5 lines on what happened and what was decided.
        FOLLOW-UP EMAIL: an email ready to send to the participants or the client, signed by the user. Match the formality of the conversation.
        OPPORTUNITIES: needs that came up, possible proposals, people to contact again. One per line.
        AUDIENCE QUESTIONS AND NEW MODULES: the questions received and the training modules that could come out of them. One per line.
        NEWSLETTER IDEAS: 2 or 3 ideas for an issue, each with its opening hook.
        Short, varied sentences. Do not invent facts that are not in the transcript.

        \(style)
        """
    }

    // 7. Apprendimento dai voti
    static func learnSystem() -> String {
        """
        You update the rules that guide the user's personal prompter. You receive the current rules and the suggestions the user rated (+1 useful, -1 useless).

        HOW YOU ANSWER
        Rewrite the complete list of rules: at most 12 lines, one rule per line, each a concrete instruction on what to do more or less of. Keep the rules that still hold. Only the lines.

        \(style)
        """
    }

    // MARK: parsing

    static func cleanAnswer(_ s: String) -> String {
        clean(s.replacingOccurrences(of: "ANSWER:", with: "").replacingOccurrences(of: "RISPOSTA:", with: ""))
    }

    static func parseBridge(_ s: String) -> (String, String, String) {
        var parts = ["", "", ""]
        var current = -1
        let keys: [(String, Int)] = [("idea:", 0), ("opportunity:", 1), ("challenge:", 2),
                                     ("spunto:", 0), ("opportunità:", 1), ("opportunita:", 1), ("provocazione:", 2)]
        for raw in s.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()
            if let k = keys.first(where: { lower.hasPrefix($0.0) }) {
                current = k.1
                parts[current] = String(line.dropFirst(k.0.count))
            } else if !line.isEmpty, current >= 0 {
                parts[current] += " " + line
            }
        }
        return (clean(parts[0]), clean(parts[1]), clean(parts[2]))
    }

    static func parseLines(_ s: String) -> [String] {
        s.components(separatedBy: .newlines)
            .map { clean($0) }
            .filter { !$0.isEmpty }
    }

    static func parseVerification(_ s: String) -> Verification {
        var v = Verification()
        for line in parseLines(s) {
            let l = line.lowercased()
            if l.hasPrefix("result:") { v.status = clean(String(line.dropFirst(7))) }
            else if l.hasPrefix("source:") { v.source = clean(String(line.dropFirst(7))) }
            else if l.hasPrefix("note:") { v.note = clean(String(line.dropFirst(5))) }
            else if l.hasPrefix("esito:") { v.status = clean(String(line.dropFirst(6))) }
            else if l.hasPrefix("fonte:") { v.source = clean(String(line.dropFirst(6))) }
            else if l.hasPrefix("nota:") { v.note = clean(String(line.dropFirst(5))) }
        }
        return v
    }

    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "**", with: "")
         .replacingOccurrences(of: " — ", with: ": ")
         .replacingOccurrences(of: "—", with: ", ")
         .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum Profile {
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sherlock", isDirectory: true)
    }
    static var file: URL { folder.appendingPathComponent("profile.txt") }

    static func ensure() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) {
            try? defaultText.write(to: file, atomically: true, encoding: .utf8)
            return
        }
        // Se il profilo è ancora quello della prima versione, mai modificato, lo aggiorno.
        if let current = try? String(contentsOf: file, encoding: .utf8),
           current.trimmingCharacters(in: .whitespacesAndNewlines)
            == legacyDefaultV1.trimmingCharacters(in: .whitespacesAndNewlines) {
            try? defaultText.write(to: file, atomically: true, encoding: .utf8)
        }
    }

    static func load() -> String {
        ensure()
        return (try? String(contentsOf: file, encoding: .utf8)) ?? defaultText
    }

    static func openInTextEdit(_ url: URL) {
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([url], withApplicationAt: textEdit,
                                configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    static func open() {
        ensure()
        openInTextEdit(file)
    }

    static let defaultText = """
    Write here who you are. Sherlock reads this in every prompt: the more concrete, the better the suggestions.

    Name and role: (for example: Alex Rivera, sales trainer and coach)
    What you do: (services, methods, the problems you solve)
    Areas you can draw on: (one per line, e.g. training, coaching, sales, product, writing)
    Projects or offers you can mention when relevant:
    Clients or sectors you can cite:
    What you want to bring out in conversations: (e.g. concrete examples, questions that move the group forward)
    """

    static let legacyDefaultV1 = "__none__"
}

/// 7. Voti ai suggerimenti e regole apprese.
enum Learning {
    static var rulesFile: URL { Profile.folder.appendingPathComponent("learned.txt") }
    static var votesFile: URL { Profile.folder.appendingPathComponent("votes.jsonl") }

    static func load() -> String {
        (try? String(contentsOf: rulesFile, encoding: .utf8)) ?? ""
    }

    static func save(_ rules: String) {
        Profile.ensure()
        try? rules.write(to: rulesFile, atomically: true, encoding: .utf8)
    }

    static func record(_ s: Suggestion, mode: Mode) {
        Profile.ensure()
        let entry: [String: Any] = [
            "date": ISO8601DateFormatter().string(from: s.date),
            "mode": mode.rawValue,
            "vote": s.vote.rawValue,
            "on": s.trigger,
            "answer": s.answer,
            "idea": s.spunto,
            "opportunity": s.opportunita,
            "challenge": s.provocazione
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: entry),
              var line = String(data: data, encoding: .utf8) else { return }
        line += "\n"
        if let h = try? FileHandle(forWritingTo: votesFile) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        } else {
            try? line.write(to: votesFile, atomically: true, encoding: .utf8)
        }
    }

    static func openRules() {
        Profile.ensure()
        if !FileManager.default.fileExists(atPath: rulesFile.path) { save("") }
        Profile.openInTextEdit(rulesFile)
    }
}

enum SessionLog {
    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sherlock", isDirectory: true)
    }

    static func stamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HHmm"
        return f.string(from: date)
    }

    static func transcriptText(_ segments: [Segment]) -> String {
        let time = DateFormatter()
        time.dateFormat = "HH:mm:ss"
        return segments.map { "[\(time.string(from: $0.date))] \($0.speaker.rawValue): \($0.text)" }
            .joined(separator: "\n")
    }

    static func suggestionsText(_ suggestions: [Suggestion]) -> String {
        let time = DateFormatter()
        time.dateFormat = "HH:mm:ss"
        var out = ""
        for s in suggestions.reversed() {
            out += "[\(time.string(from: s.date))] On: \(s.trigger)\n"
            out += "Answer: \(s.answer)\n"
            out += "Idea: \(s.spunto)\nOpportunity: \(s.opportunita)\nChallenge: \(s.provocazione)\n"
            if s.vote != .none { out += "Rating: \(s.vote == .up ? "useful" : "useless")\n" }
            out += "\n"
        }
        return out
    }

    @discardableResult
    static func save(start: Date, segments: [Segment], suggestions: [Suggestion],
                     mode: Mode, notes: String, client: String = "", commitments: [Commitment] = []) -> URL? {
        guard !segments.isEmpty else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var out = "Session \(stamp(start))\nMode: \(mode.rawValue)\n"
        let c = client.trimmingCharacters(in: .whitespacesAndNewlines)
        if !c.isEmpty { out += "Client: \(c)\n" }
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { out += "Context: \(n)\n" }
        if !commitments.isEmpty {
            out += "\nCOMMITMENTS\n" + commitments.map {
                "- [\($0.done ? "done" : "open")] \($0.who): \($0.what)" + ($0.when.isEmpty ? "" : " (\($0.when))")
            }.joined(separator: "\n") + "\n"
        }
        out += "\nTRANSCRIPT\n\n" + transcriptText(segments) + "\n\nSUGGESTIONS\n\n" + suggestionsText(suggestions)
        let url = folder.appendingPathComponent("session_\(stamp(start)).txt")
        try? out.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func saveReport(_ text: String, start: Date) -> URL? {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("report_\(stamp(start)).txt")
        try? text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func openFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }
}
