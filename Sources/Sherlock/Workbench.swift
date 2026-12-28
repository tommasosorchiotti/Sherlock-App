import AppKit
import Foundation
import UniformTypeIdentifiers

/// Le funzioni delle schede Formazione, Registro e Note.
/// Lavora sulla stessa trascrizione del Palco e chiama Claude Code come il resto dell'app.
final class Workbench {
    private let state: AppState
    private let knowledge: KnowledgeBase

    // contatori per gli automatismi
    private var lastPace = Date.distantPast
    private var lastTraining = Date.distantPast
    private var wordsSinceTraining = 0
    private var lastCommit = Date.distantPast
    private var wordsSinceCommit = 0
    private var commitCursor = 0
    private var numberQueue: [UUID] = []
    private var numberBusy = false
    private var seenClaims = Set<String>()
    private var catalogCache = ""
    private var wordsSinceInsight = 0
    private var lastInsightCheck = Date.distantPast
    private var lastInsight = Date.distantPast
    private var insightBusy = false
    private var lastThermoSuggest = Date.distantPast
    private var thermoIndex = 0
    private var catalogLoadedFrom = ""

    init(state: AppState, knowledge: KnowledgeBase) {
        self.state = state
        self.knowledge = knowledge
    }

    // MARK: ciclo di vita

    func sessionStarted() {
        lastThermoSuggest = Date()  // la prima domanda all'aula dopo qualche minuto
        lastPace = Date()           // niente cambio di passo nei primi minuti
        lastTraining = Date()
        lastCommit = Date()
        wordsSinceTraining = 0
        wordsSinceCommit = 0
        commitCursor = state.segments.count
        loadCatalog { _ in }
    }

    /// Chiamata a ogni frase conclusa.
    func onFinal(_ seg: Segment) {
        let w = Heuristics.wordCount(seg.text)
        wordsSinceTraining += w
        wordsSinceCommit += w
        wordsSinceInsight += w
        if state.thermoCollecting, seg.speaker == .others, let q = state.thermoQuestion {
            if q.scale {
                state.thermoVotes.append(contentsOf: Thermo.scores(in: seg.text))
            } else if let w = Thermo.word(in: seg.text) {
                state.thermoWords.append(w)
            }
        }
        if Prefs.autoNumbers, NumberSpotter.looksLikeStatistic(seg.text) {
            enqueueCheck(seg.text, speaker: seg.speaker)
        }
    }

    /// Chiamata ogni 10 secondi durante l'ascolto.
    func tick(listeningSince: Date?) {
        let minutes = listeningSince.map { Date().timeIntervalSince($0) / 60 } ?? 0
        state.energy = computeEnergy(minutes: minutes)

        if state.thermoCollecting, let until = state.thermoUntil, Date() >= until {
            closeThermo()
        }
        if Prefs.isTrainingMode, state.energy.ready, state.thermoQuestion == nil, !state.thermoCollecting {
            let gap: TimeInterval = state.energy.score < 50 ? 8 * 60 : 15 * 60
            if Date().timeIntervalSince(lastThermoSuggest) >= gap { suggestThermo() }
        }

        if Prefs.isTrainingMode, Prefs.autoPace, state.energy.ready, state.energy.score < 40,
           !state.paceBusy, Date().timeIntervalSince(lastPace) >= 8 * 60 {
            suggestPace(auto: true)
        }
        if Prefs.isTrainingMode, Prefs.autoTraining, !state.trainingBusy, wordsSinceTraining >= 150,
           Date().timeIntervalSince(lastTraining) >= 6 * 60 {
            refreshTraining()
        }
        if Prefs.insightAlerts, !insightBusy, wordsSinceInsight >= 40,
           Date().timeIntervalSince(lastInsightCheck) >= 45,
           Date().timeIntervalSince(lastInsight) >= 180 {
            checkInsight()
        }
        if Prefs.autoCommitments, !state.commitBusy, wordsSinceCommit >= 50,
           Date().timeIntervalSince(lastCommit) >= 60 {
            extractCommitments()
        }
    }

    /// Alla fine dell'ascolto: ultimo giro sugli impegni, spunti per i contenuti, salvataggio in Granola.
    func sessionEnded(mode: Mode) {
        if wordsSinceCommit > 0 { extractCommitments() }
        if state.segments.count >= 20, state.contentIdeas.isEmpty { extractContent() }
        if Prefs.granolaAuto, state.segments.count >= 4 { saveToGranola() }
    }

    func reset() {
        state.energy = Energy()
        state.pace = nil
        state.deepDives = []
        state.links = []
        state.contentIdeas = []
        state.commitments = []
        state.numberChecks = []
        state.followUp = ""
        state.followUpSubject = ""
        state.insight = ""
        state.thermoQuestion = nil
        state.thermoCollecting = false
        state.thermoVotes = []
        state.thermoWords = []
        state.thermoLast = nil
        state.thermoPrev = nil
        state.thermoCount = 0
        state.thermoAt = nil
        commitCursor = 0
        wordsSinceCommit = 0
        wordsSinceTraining = 0
        seenClaims = []
        numberQueue = []
    }

    // MARK: trascrizione

    private func transcript(minutes: Double, maxChars: Int) -> String {
        let cutoff = Date().addingTimeInterval(-minutes * 60)
        var segs = state.segments.filter { $0.date >= cutoff }
        if segs.count < 6 { segs = Array(state.segments.suffix(12)) }
        var lines = segs.map { "[\($0.speaker.rawValue)] \($0.text)" }
        for sp in [Speaker.me, Speaker.others] {
            if let p = state.live[sp], !p.isEmpty { lines.append("[\(sp.rawValue)] \(p)") }
        }
        let text = lines.joined(separator: "\n")
        return text.count > maxChars ? String(text.suffix(maxChars)) : text
    }

    private func call(_ req: ClaudeRequest) async -> (String, String?) {
        guard ClaudeCode.resolvePath() != nil else { return ("", ClaudeCodeError.notFound.localizedDescription) }
        do { return (try await ClaudeCode.run(req), nil) } catch { return ("", error.localizedDescription) }
    }

    // MARK: energia dell'aula (calcolo locale)

    private func computeEnergy(minutes: Double) -> Energy {
        let now = Date()
        let window = state.segments.filter { now.timeIntervalSince($0.date) <= 300 }
        let others = window.filter { $0.speaker == .others }
        let wordsOthers = others.reduce(0) { $0 + Heuristics.wordCount($1.text) }
        let wordsAll = window.reduce(0) { $0 + Heuristics.wordCount($1.text) }
        let questions = others.filter { Heuristics.looksLikeQuestion($0.text) }.count
        let avg = others.isEmpty ? 0 : Double(wordsOthers) / Double(others.count)
        let share = wordsAll > 0 ? Double(wordsOthers) / Double(wordsAll) : 0
        let lastOthers = state.segments.last(where: { $0.speaker == .others })?.date
        let silence = lastOthers.map { now.timeIntervalSince($0) } ?? minutes * 60

        var e = Energy()
        e.ready = minutes >= 4
        var score = 50.0
        var signals: [String] = []
        if questions > 0 {
            score += min(25, Double(questions) * 8)
            signals.append(questions == 1 ? "1 question from the room" : "\(questions) questions from the room")
        } else {
            score -= 10
            signals.append("no questions from the room")
        }
        if !others.isEmpty {
            if avg < 5 { score -= 15; signals.append("short answers (\(Int(avg.rounded())) words on average)") }
            else if avg > 12 { score += 10; signals.append("detailed contributions") }
        }
        if silence > 180 { score -= 25; signals.append("the room has been silent for \(Int(silence / 60)) minutes") }
        else if silence > 90 { score -= 10; signals.append("last contribution \(Int(silence)) seconds ago") }
        if wordsAll > 0 {
            if share < 0.1 { score -= 15; signals.append("you are doing almost all the talking (\(100 - Int(share * 100))%)") }
            else if share > 0.3 { score += 10; signals.append("the room has \(Int(share * 100))% of the talk time") }
        }
        // le risposte date dall'aula pesano più dei segnali indiretti
        if let t = state.thermoLast, let at = state.thermoAt, now.timeIntervalSince(at) < 15 * 60 {
            score = score * 0.6 + (t - 1) / 4 * 100 * 0.4
            signals.insert("thermometer \(String(format: "%.1f", t).replacingOccurrences(of: ".", with: ",")) out of 5", at: 0)
        }
        e.score = Int(max(0, min(100, score)))
        e.signals = signals
        if !e.ready { e.label = "Detecting" }
        else if e.score >= 65 { e.label = "High" }
        else if e.score >= 40 { e.label = "Medium" }
        else { e.label = "Low" }
        return e
    }

    // MARK: catalogo moduli

    /// Legge il catalogo da un file (csv, txt, md, pdf, docx, rtf) o da un link.
    /// Un link di Google Fogli condiviso viene convertito in esportazione CSV.
    func loadCatalog(force: Bool = false, completion: @escaping (String) -> Void) {
        let source = Prefs.catalogSource
        guard !source.isEmpty else {
            catalogCache = ""
            state.catalogInfo = "No catalogue linked"
            completion("")
            return
        }
        if !force, source == catalogLoadedFrom, !catalogCache.isEmpty {
            completion(catalogCache)
            return
        }
        let st = state
        if source.lowercased().hasPrefix("http"), let url = URL(string: Self.csvURL(source)) {
            st.catalogInfo = "Downloading the catalogue…"
            URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
                var text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                if text.lowercased().contains("<html") { text = "" }   // pagina di accesso, non il foglio
                DispatchQueue.main.async {
                    self?.catalogCache = String(text.prefix(20000))
                    self?.catalogLoadedFrom = source
                    st.catalogInfo = text.isEmpty
                        ? "Catalogue not readable: \(error?.localizedDescription ?? "the sheet must be shared with anyone who has the link")"
                        : "Catalogue: \(text.split(separator: "\n").count) lines from the link"
                    completion(self?.catalogCache ?? "")
                }
            }.resume()
        } else {
            let url = URL(fileURLWithPath: (source as NSString).expandingTildeInPath)
            let text = TextExtractor.text(from: url) ?? ""
            catalogCache = String(text.prefix(20000))
            catalogLoadedFrom = source
            st.catalogInfo = text.isEmpty
                ? "Catalogue not readable: use csv, txt, md, pdf, docx or rtf"
                : "Catalogue: \(text.split(separator: "\n").count) lines from \(url.lastPathComponent)"
            completion(catalogCache)
        }
    }

    static func csvURL(_ link: String) -> String {
        // https://docs.google.com/spreadsheets/d/<id>/edit#gid=0 -> .../export?format=csv&gid=0
        guard link.contains("docs.google.com/spreadsheets/d/"),
              let r = link.range(of: "/d/") else { return link }
        let rest = link[r.upperBound...]
        let id = rest.split(separator: "/").first.map(String.init) ?? ""
        var gid = ""
        if let g = link.range(of: "gid=") {
            gid = String(link[g.upperBound...].prefix(while: { $0.isNumber }))
        }
        return "https://docs.google.com/spreadsheets/d/\(id)/export?format=csv" + (gid.isEmpty ? "" : "&gid=\(gid)")
    }

    func pickCatalog() {
        let panel = NSOpenPanel()
        panel.title = "Choose the module catalogue"
        panel.allowedContentTypes = ["csv", "txt", "md", "pdf", "docx", "rtf"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        UserDefaults.standard.set(url.path, forKey: "catalogSource")
        loadCatalog(force: true) { _ in }
    }

    /// Indice delle sessioni passate: data, modalità, cliente, contesto, parole ricorrenti.
    private func pastSessionsIndex(limit: Int = 15) -> String {
        let files = (try? FileManager.default.contentsOfDirectory(at: SessionLog.folder, includingPropertiesForKeys: nil)) ?? []
        let sessions = files.filter { $0.lastPathComponent.hasPrefix("session_") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .prefix(limit)
        var out: [String] = []
        for f in sessions {
            guard let text = try? String(contentsOf: f, encoding: .utf8) else { continue }
            let head = text.components(separatedBy: "\nTRANSCRIPT").first ?? ""
            let headLines = head.split(separator: "\n").prefix(4).joined(separator: " · ")
            let body = text.components(separatedBy: "TRANSCRIPT").dropFirst().joined()
            let terms = Terms.top([String(body.prefix(30000))], k: 8, minCount: 3)
            out.append("\(headLines) · topics: \(terms.joined(separator: ", "))")
        }
        return out.joined(separator: "\n")
    }

    // MARK: cambio di passo

    func suggestPace(auto: Bool = false) {
        guard !state.paceBusy else { return }
        state.paceBusy = true
        lastPace = Date()
        let energy = state.energy
        let tr = transcript(minutes: 10, maxChars: 6000)
        let ctx = PromptContext.current(briefing: state.briefing)
        let st = state
        loadCatalog { [weak self] catalog in
            guard let self else { return }
            let prompt = """
            ROOM ENERGY (measured on the Mac)
            \(energy.label), \(energy.score) out of 100. Signals: \(energy.signals.joined(separator: ", ")).

            THE USER'S CATALOGUE OF MODULES AND ACTIVITIES
            \(catalog.isEmpty ? "(no catalogue linked)" : catalog)

            TRANSCRIPT OF THE LAST FEW MINUTES
            \(tr)
            """
            let req = ClaudeRequest(model: Prefs.fastModel, system: Bench.paceSystem(ctx), prompt: prompt, timeout: 60)
            Task {
                let (text, err) = await self.call(req)
                var idea = Bench.parsePace(text)
                idea.auto = auto
                idea.error = err
                DispatchQueue.main.async {
                    st.paceBusy = false
                    if err != nil || !idea.title.isEmpty { st.pace = idea }
                    if auto, err == nil { NSSound(named: "Tink")?.play() }
                }
            }
        }
    }

    // MARK: termometro dichiarato

    /// Propone una domanda breve da fare all'aula.
    func suggestThermo() {
        lastThermoSuggest = Date()
        state.thermoQuestion = Thermo.questions[thermoIndex % Thermo.questions.count]
        thermoIndex += 1
    }

    /// L'utente ha fatto la domanda: per 90 secondi raccolgo le risposte di Loro.
    func thermoAsked() {
        state.thermoVotes = []
        state.thermoWords = []
        state.thermoCollecting = true
        state.thermoUntil = Date().addingTimeInterval(90)
    }

    /// Voto aggiunto a mano: alzate di mano o risposte lette in chat.
    func thermoVote(_ n: Int) {
        guard state.thermoCollecting else { return }
        state.thermoVotes.append(n)
    }

    func closeThermo() {
        state.thermoCollecting = false
        state.thermoUntil = nil
        let votes = state.thermoVotes
        if !votes.isEmpty {
            state.thermoPrev = state.thermoLast
            state.thermoLast = Double(votes.reduce(0, +)) / Double(votes.count)
            state.thermoCount = votes.count
            state.thermoAt = Date()
        } else if !state.thermoWords.isEmpty {
            state.thermoAt = Date()
        }
        state.thermoQuestion = nil
    }

    func dismissThermo() {
        state.thermoQuestion = nil
        state.thermoCollecting = false
        lastThermoSuggest = Date()
    }

    // MARK: intuizioni

    /// Ogni 45 secondi circa chiede a Claude se c'è un'apertura per un tuo contributo.
    /// Se c'è, la foto profilo si anima per 5 secondi. Al massimo un avviso ogni 3 minuti.
    private func checkInsight() {
        insightBusy = true
        lastInsightCheck = Date()
        wordsSinceInsight = 0
        let tr = transcript(minutes: 4, maxChars: 4000)
        let ctx = PromptContext.current(briefing: state.briefing)
        let req = ClaudeRequest(model: Prefs.fastModel, system: Bench.insightSystem(ctx), prompt: "TRANSCRIPT\n\(tr)", timeout: 30)
        let st = state
        Task {
            let (text, _) = await call(req)
            let found = Bench.parseInsight(text)
            DispatchQueue.main.async {
                self.insightBusy = false
                guard let found, Prefs.insightAlerts, st.listening else { return }
                self.lastInsight = Date()
                st.insight = found
                st.insightActive = true
                NSSound(named: "Glass")?.play()
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { st.insightActive = false }
            }
        }
    }

    // MARK: approfondimenti e collegamenti

    func refreshTraining() {
        guard !state.trainingBusy else { return }
        state.trainingBusy = true
        lastTraining = Date()
        wordsSinceTraining = 0
        let tr = transcript(minutes: 15, maxChars: 12000)
        let ctx = PromptContext.current(briefing: state.briefing)
        let snippets = knowledge.search(String(tr.suffix(1500)), k: 4)
        let past = pastSessionsIndex()
        let st = state
        loadCatalog { [weak self] catalog in
            guard let self else { return }
            var prompt = "TRANSCRIPT OF THE LAST 15 MINUTES\n\(tr)\n\nCATALOGUE OF MODULES AND ACTIVITIES\n"
            prompt += catalog.isEmpty ? "(no catalogue linked)" : String(catalog.prefix(15000))
            prompt += "\n\nPAST SESSIONS\n" + (past.isEmpty ? "(none)" : past)
            if !snippets.isEmpty {
                prompt += "\n\nFROM THE USER'S LIBRARY\n" + snippets.map { "[\($0.source)] \($0.text.prefix(500))" }.joined(separator: "\n")
            }
            let req = ClaudeRequest(model: Prefs.deepModel, system: Bench.trainingSystem(ctx), prompt: prompt, timeout: 120)
            Task {
                let (text, err) = await self.call(req)
                let parsed = Bench.parseTraining(text)
                DispatchQueue.main.async {
                    st.trainingBusy = false
                    if !parsed.0.isEmpty { st.deepDives = parsed.0 }
                    if !parsed.1.isEmpty { st.links = parsed.1 }
                    st.trainingUpdated = Date()
                    if let err { st.status = err }
                }
            }
        }
    }

    // MARK: spunti per i contenuti

    func extractContent() {
        guard !state.contentBusy, !state.segments.isEmpty else { return }
        state.contentBusy = true
        let tr = transcript(minutes: 90, maxChars: 20000)
        let ctx = PromptContext.current(briefing: state.briefing)
        let req = ClaudeRequest(model: Prefs.deepModel, system: Bench.contentSystem(ctx), prompt: "TRANSCRIPT\n\(tr)", timeout: 120)
        let st = state
        Task {
            let (text, err) = await call(req)
            let ideas = Bench.parseContent(text)
            DispatchQueue.main.async {
                st.contentBusy = false
                if !ideas.isEmpty { st.contentIdeas = ideas }
                if let err { st.status = err }
            }
        }
    }

    // MARK: registro degli impegni

    func extractCommitments() {
        guard !state.commitBusy else { return }
        let start = max(0, min(commitCursor, state.segments.count) - 3)
        let segs = Array(state.segments[start...])
        guard !segs.isEmpty else { return }
        state.commitBusy = true
        lastCommit = Date()
        wordsSinceCommit = 0
        commitCursor = state.segments.count
        let tr = segs.map { "[\($0.speaker.rawValue)] \($0.text)" }.joined(separator: "\n")
        let known = state.commitments.map { "\($0.who) | \($0.what) | \($0.when)" }.joined(separator: "\n")
        let prompt = "COMMITMENTS ALREADY LOGGED\n\(known.isEmpty ? "(none)" : known)\n\nNEW PASSAGE OF THE TRANSCRIPT\n\(tr)"
        let req = ClaudeRequest(model: Prefs.fastModel, system: Bench.commitSystem(), prompt: prompt, timeout: 45)
        let st = state
        Task {
            let (text, err) = await call(req)
            let found = Bench.parseCommitments(text)
            DispatchQueue.main.async {
                st.commitBusy = false
                for c in found where !st.commitments.contains(where: { Bench.similar($0.what, c.what) }) {
                    st.commitments.append(c)
                }
                if let err { st.status = err }
            }
        }
    }

    func addCommitment() {
        state.commitments.append(Commitment(who: "Me", what: "New commitment", when: ""))
    }

    // MARK: controllo dei numeri

    func checkManual() {
        let claim = state.manualClaim.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !claim.isEmpty else { return }
        state.manualClaim = ""
        enqueueCheck(claim, speaker: .me, force: true)
    }

    /// Verifica sul web l'ultima frase detta (anche quella ancora in corso).
    func checkLast() {
        var text = state.live[.others] ?? ""
        var speaker = Speaker.others
        if text.trimmingCharacters(in: .whitespaces).isEmpty, let last = state.segments.last {
            text = last.text
            speaker = last.speaker
        }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else {
            state.status = "Nothing to check yet: start listening."
            return
        }
        enqueueCheck(t, speaker: speaker, force: true)
    }

    private func enqueueCheck(_ text: String, speaker: Speaker, force: Bool = false) {
        let key = text.lowercased().filter { $0.isLetter || $0.isNumber }
        guard force || !seenClaims.contains(key) else { return }
        seenClaims.insert(key)
        let c = NumberCheck(claim: text, speaker: speaker)
        UsageStats.shared.recordCheck()
        state.numberChecks.insert(c, at: 0)
        if state.numberChecks.count > 40 { state.numberChecks.removeLast() }
        numberQueue.append(c.id)
        if numberQueue.count > 5 {   // durante una raffica di numeri verifico i più recenti
            let dropped = numberQueue.removeFirst()
            modifyCheck(dropped) { $0.done = true; $0.error = "skipped: too many figures in a short time" }
        }
        runNextCheck()
    }

    private func modifyCheck(_ id: UUID, _ change: (inout NumberCheck) -> Void) {
        guard let i = state.numberChecks.firstIndex(where: { $0.id == id }) else { return }
        change(&state.numberChecks[i])
    }

    private func runNextCheck() {
        guard !numberBusy, !numberQueue.isEmpty else { return }
        let id = numberQueue.removeFirst()
        guard let check = state.numberChecks.first(where: { $0.id == id }) else { runNextCheck(); return }
        numberBusy = true
        let req = ClaudeRequest(model: Prefs.fastModel, system: Bench.numberSystem(),
                                prompt: "SENTENCE SAID DURING THE SESSION\n\(check.claim)",
                                allowedTools: ["WebSearch"], maxTurns: 5, timeout: 90)
        Task {
            let (text, err) = await call(req)
            let parsed = Bench.parseNumber(text)
            DispatchQueue.main.async {
                self.modifyCheck(id) {
                    $0.fact = parsed.fact
                    $0.status = parsed.status
                    $0.source = parsed.source
                    $0.note = parsed.note
                    $0.error = err
                    $0.done = true
                }
                self.numberBusy = false
                self.runNextCheck()
            }
        }
    }

    // MARK: scheda cliente

    func prepareClientCard() {
        let client = state.clientName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !client.isEmpty, !state.clientBusy else { return }
        state.clientBusy = true
        state.clientCard = ""
        let files = (try? FileManager.default.contentsOfDirectory(at: SessionLog.folder, includingPropertiesForKeys: nil)) ?? []
        let needle = client.lowercased()
        let sessions = files.filter { $0.lastPathComponent.hasPrefix("session_") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .filter { ((try? String(contentsOf: $0, encoding: .utf8)) ?? "").lowercased().contains(needle) }
            .prefix(3)
        var material = ""
        for f in sessions {
            guard let text = try? String(contentsOf: f, encoding: .utf8) else { continue }
            let parts = text.components(separatedBy: "\nTRANSCRIPT\n")
            let head = parts.first ?? ""
            let body = parts.dropFirst().joined().components(separatedBy: "\nSUGGESTIONS\n").first ?? ""
            material += "\n\n=== \(f.lastPathComponent) ===\n\(head)\nTRANSCRIPT (last part)\n\(body.suffix(7000))"
            let stamp = f.lastPathComponent.replacingOccurrences(of: "session_", with: "").replacingOccurrences(of: ".txt", with: "")
            let report = SessionLog.folder.appendingPathComponent("report_\(stamp).txt")
            if let r = try? String(contentsOf: report, encoding: .utf8) {
                material += "\n\nREPORT OF THAT SESSION\n\(r.prefix(5000))"
            }
        }
        let tools = Prefs.clientTools
        let found = sessions.count
        let prompt = "CLIENT\n\(client)\n\nSAVED SESSIONS WITH THIS CLIENT\n" + (material.isEmpty ? "(no saved session mentions it)" : material)
        let req = ClaudeRequest(model: Prefs.deepModel, system: Bench.clientSystem(useTools: !tools.isEmpty),
                                prompt: prompt, allowedTools: tools, maxTurns: tools.isEmpty ? 1 : 10,
                                allowMCP: !tools.isEmpty, timeout: 180)
        let st = state
        Task {
            let (text, err) = await call(req)
            let card = Prompt.clean(text)
            DispatchQueue.main.async {
                st.clientBusy = false
                st.clientCard = err.map { "I cannot prepare the card: \($0)" }
                    ?? (card.isEmpty ? "No information found about \(client)." : card)
                st.status = "Client card ready: \(found) saved sessions read" + (tools.isEmpty ? "." : ", plus the linked notes.")
            }
        }
    }

    // MARK: mail di follow-up

    func writeFollowUp() {
        guard !state.followUpBusy else { return }
        state.followUpBusy = true
        let commitments = state.commitments.map {
            "- [\($0.done ? "done" : "open")] \($0.who): \($0.what)" + ($0.when.isEmpty ? "" : " (\($0.when))")
        }.joined(separator: "\n")
        let tr = transcript(minutes: 90, maxChars: 15000)
        var prompt = "CLIENT\n\(state.clientName)\n\nRECIPIENT\n\(state.followUpTo.isEmpty ? "(not given: use a generic greeting)" : state.followUpTo)"
        prompt += "\n\nCOMMITMENTS LOG\n\(commitments.isEmpty ? "(none logged)" : commitments)"
        prompt += "\n\nCONTEXT\n\(Prefs.sessionNotes)\n\nTRANSCRIPT\n\(tr)"
        let req = ClaudeRequest(model: Prefs.deepModel, system: Bench.mailSystem(signature: Prefs.mailSignature),
                                prompt: prompt, timeout: 120)
        let st = state
        Task {
            let (text, err) = await call(req)
            let mail = Bench.parseMail(text)
            DispatchQueue.main.async {
                st.followUpBusy = false
                if let err { st.status = err; return }
                st.followUpSubject = mail.0
                st.followUp = mail.1
            }
        }
    }

    func openFollowUpInMail() {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = state.followUpTo.contains("@") ? state.followUpTo : ""
        c.queryItems = [URLQueryItem(name: "subject", value: state.followUpSubject),
                        URLQueryItem(name: "body", value: state.followUp)]
        if let url = c.url { NSWorkspace.shared.open(url) }
    }

    // MARK: note: Granola, Otter, Read.ai

    private var noteTitle: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        let client = state.clientName.trimmingCharacters(in: .whitespaces)
        return "Sherlock · \(Prefs.mode.rawValue)" + (client.isEmpty ? "" : " · \(client)") + " · \(f.string(from: state.segments.first?.date ?? Date()))"
    }

    private var fullTranscript: String {
        SessionLog.transcriptText(state.segments)
            .replacingOccurrences(of: "] Me:", with: "] \(Prefs.userName.isEmpty ? "Me" : Prefs.userName):")
            .replacingOccurrences(of: "] Others:", with: "] Participants:")
    }

    func saveToGranola() {
        guard state.noteBusy == nil else { return }
        guard !state.segments.isEmpty else {
            state.noteStatus[NoteService.granola.rawValue] = "There is no transcript to save yet."
            return
        }
        state.noteBusy = NoteService.granola.rawValue
        state.noteStatus[NoteService.granola.rawValue] = "Saving to Granola…"
        let prompt = "TITLE\n\(noteTitle)\n\nTRANSCRIPT\n\(fullTranscript.suffix(120000))"
        let req = ClaudeRequest(model: Prefs.fastModel, system: Bench.granolaSystem(),
                                prompt: prompt, allowedTools: ["mcp__" + NoteService.granola.server],
                                maxTurns: 6, allowMCP: true, timeout: 240)
        let st = state
        Task {
            let (text, err) = await call(req)
            let line = Prompt.clean(text).split(separator: "\n").last.map(String.init) ?? ""
            DispatchQueue.main.async {
                st.noteBusy = nil
                st.noteStatus[NoteService.granola.rawValue] = err ?? (line.isEmpty ? "No answer from Granola." : line)
            }
        }
    }

    func testService(_ s: NoteService) {
        guard state.noteBusy == nil else { return }
        state.noteBusy = s.rawValue
        state.noteStatus[s.rawValue] = "Testing the connection…"
        let req = ClaudeRequest(model: Prefs.fastModel, system: Bench.testSystem(s.rawValue),
                                prompt: "Test the connection to \(s.rawValue).",
                                allowedTools: ["mcp__" + s.server], maxTurns: 3, allowMCP: true, timeout: 90)
        let st = state
        Task {
            let (text, err) = await call(req)
            let line = Prompt.clean(text).split(separator: "\n").last.map(String.init) ?? ""
            DispatchQueue.main.async {
                st.noteBusy = nil
                st.noteStatus[s.rawValue] = err ?? (line.isEmpty ? "ERROR: no answer" : line)
            }
        }
    }

    /// Salva la trascrizione come file Markdown e la mostra nel Finder.
    func exportMarkdown() {
        guard !state.segments.isEmpty else { return }
        var md = "# \(noteTitle)\n\n"
        let notes = Prefs.sessionNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty { md += "Context: \(notes)\n\n" }
        if !state.commitments.isEmpty {
            md += "## Commitments\n\n" + state.commitments.map {
                "- [\($0.done ? "x" : " ")] \($0.who): \($0.what)" + ($0.when.isEmpty ? "" : " (\($0.when))")
            }.joined(separator: "\n") + "\n\n"
        }
        md += "## Transcript\n\n" + fullTranscript.split(separator: "\n").map { "\($0)  " }.joined(separator: "\n") + "\n"
        try? FileManager.default.createDirectory(at: SessionLog.folder, withIntermediateDirectories: true)
        let url = SessionLog.folder.appendingPathComponent("transcript_\(SessionLog.stamp(state.segments.first?.date ?? Date())).md")
        try? md.write(to: url, atomically: true, encoding: .utf8)
        NSWorkspace.shared.activateFileViewerSelecting([url])
        state.status = "Transcript saved in Documents/Sherlock/\(url.lastPathComponent)"
    }

    func copyTranscript() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(fullTranscript, forType: .string)
        state.copiedKey = "transcript"
    }
}

// MARK: riconoscimento dei dati citati

enum NumberSpotter {
    private static let patterns = [
        #"\d+([.,]\d+)?\s?(%|per ?cento)"#,
        #"\d+([.,]\d+)?\s?(milioni|miliardi|mila)\b"#,
        #"\b(\d+|uno|una|due|tre|quattro|cinque|sei|sette|otto|nove|dieci)\s+(su|ogni)\s+(\d+|dieci|cento|mille)\b"#,
        #"\b(\d+([.,]\d+)?|due|tre|quattro|cinque|dieci)\s+volte\s+(più|meno|in più)"#,
        #"\b(secondo|stando a|uno studio|una ricerca|un'indagine|un report|i dati di)\b.*\d"#,
        #"\d+([.,]\d+)?\s?(percent|per cent)\b"#,
        #"\d+([.,]\d+)?\s?(million|billion|thousand|bn|m)\b"#,
        #"\b(\d+|one|two|three|four|five|six|seven|eight|nine|ten)\s+(in|out of)\s+(\d+|ten|a hundred|a thousand)\b"#,
        #"\b(\d+([.,]\d+)?|two|three|four|five|ten)\s+times\s+(more|less|higher|lower|faster)"#,
        #"\b(according to|a study|research shows|a survey|a report|data from)\b.*\d"#
    ]
    private static let regexes: [NSRegularExpression] = patterns.compactMap {
        try? NSRegularExpression(pattern: $0, options: [.caseInsensitive])
    }

    static func looksLikeStatistic(_ text: String) -> Bool {
        guard Heuristics.wordCount(text) >= 6 else { return false }
        let range = NSRange(text.startIndex..., in: text)
        return regexes.contains { $0.firstMatch(in: text, range: range) != nil }
    }
}

// MARK: istruzioni per Claude e lettura delle risposte

enum Bench {
    static let style = Prompt.style

    static func paceSystem(_ c: PromptContext) -> String {
        """
        You are the user's classroom assistant. The room's energy is dropping. Suggest ONE change of pace to do right now: a short activity, an exercise, a question to the room, an active break.

        \(c.common)

        If the catalogue contains a suitable module or activity, pick it from there and cite its code or name. If nothing fits, suggest your own activity and write "not in catalogue". Keep the current topic in mind: the activity must bring the room back to the subject, not take it elsewhere.

        HOW YOU ANSWER
        Exactly four lines:
        Title: name of the activity, at most 6 words.
        Why: one sentence on what you noticed and what it solves.
        How: instructions ready to say to the room, with the duration in minutes. At most 3 sentences.
        Module: code and name from the catalogue, or not in catalogue.

        \(style)
        """
    }

    static func parsePace(_ s: String) -> PaceIdea {
        var p = PaceIdea()
        for line in s.split(separator: "\n").map(String.init) {
            let l = line.lowercased().trimmingCharacters(in: .whitespaces)
            let value = Prompt.clean(line.split(separator: ":", maxSplits: 1).dropFirst().joined())
            if l.hasPrefix("title:") || l.hasPrefix("titolo:") { p.title = value }
            else if l.hasPrefix("why:") || l.hasPrefix("perché:") || l.hasPrefix("perche:") { p.why = value }
            else if l.hasPrefix("how:") || l.hasPrefix("come:") { p.how = value }
            else if l.hasPrefix("module:") || l.hasPrefix("modulo:") { p.module = value }
        }
        return p
    }

    static func insightSystem(_ c: PromptContext) -> String {
        """
        You listen to a work conversation alongside the user. Decide whether right now there is an opening for an interesting, thought-provoking contribution from them: a question left hanging, a topic where their experience adds something concrete, a statement worth enriching or challenging.

        \(c.common)

        \(Prompt.transcriptNote)

        Be selective. Answer YES only if the opening is clear and the moment is now, in the last few exchanges. When in doubt answer NO.

        HOW YOU ANSWER
        A single line.
        YES | the point to bring in, at most 14 words
        or
        NO
        """
    }

    static func parseInsight(_ s: String) -> String? {
        let line = Prompt.clean(s).split(separator: "\n").first.map(String.init) ?? ""
        let up = line.uppercased().trimmingCharacters(in: .whitespaces)
        guard up.hasPrefix("YES") || up.hasPrefix("SI") || up.hasPrefix("SÌ") else { return nil }
        let parts = line.split(separator: "|", maxSplits: 1)
        let text = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        return text.isEmpty ? nil : text
    }

    static func trainingSystem(_ c: PromptContext) -> String {
        """
        You work alongside the user while they run a training session. Read the last few minutes, find the topics worth exploring further, then connect them to what the user has already done.

        \(c.common)

        \(Prompt.transcriptNote)

        HOW YOU ANSWER
        Two sections, each with 2 or 3 lines in the format "Title | text".

        DEEP DIVES
        Title: the topic that came up, at most 5 words. Text: a question to ask the room to dig deeper, then an example, a figure or a concrete case to bring in. At most 2 sentences. If you cite a figure, it must be well known and verifiable, otherwise leave it out.

        CONNECTIONS
        Title: the code and name of the module from the catalogue, or the past session (date and client) or the library file. Text: how to connect it right now, in one sentence. Use only modules, sessions and files that actually appear in the material you received. If nothing is relevant, write a single line: No connection | I cannot find modules or past sessions on these topics.

        \(style)
        """
    }

    static func parseTraining(_ s: String) -> ([TrainingItem], [TrainingItem]) {
        var deep: [TrainingItem] = []
        var links: [TrainingItem] = []
        var section = 0
        for raw in s.split(separator: "\n").map(String.init) {
            let line = Prompt.clean(raw).trimmingCharacters(in: CharacterSet(charactersIn: "-• ").union(.whitespaces))
            let up = line.uppercased()
            if up.hasPrefix("DEEP DIVES") || up.hasPrefix("APPROFONDIMENTI") { section = 1; continue }
            if up.hasPrefix("CONNECTIONS") || up.hasPrefix("COLLEGAMENTI") { section = 2; continue }
            let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, !parts[0].isEmpty else { continue }
            let item = TrainingItem(title: parts[0], body: parts[1])
            if section == 2 { links.append(item) } else { deep.append(item) }
        }
        return (Array(deep.prefix(4)), Array(links.prefix(4)))
    }

    static func contentSystem(_ c: PromptContext) -> String {
        """
        You help the user turn a session into content for LinkedIn and their newsletter.

        \(c.common)

        \(Prompt.transcriptNote)

        Pick the 3 best sentences of the session: the ones that surprise, sum up an idea or contain a question that sticks. Quote the sentence as it appears in the transcript, fixing only obvious recognition errors. Prefer the user's sentences. If a sentence comes from a participant, do not say who said it: the user will use it anonymously and ask permission if needed.

        HOW YOU ANSWER
        Three lines in the format:
        Sentence | content idea in one sentence (the angle, not the post text) | Post or Newsletter

        \(style)
        """
    }

    static func parseContent(_ s: String) -> [ContentIdea] {
        s.split(separator: "\n").compactMap { raw in
            let line = Prompt.clean(String(raw)).trimmingCharacters(in: CharacterSet(charactersIn: "-• ").union(.whitespaces))
            let p = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            guard p.count >= 2, !p[0].isEmpty else { return nil }
            let quote = p[0].trimmingCharacters(in: CharacterSet(charactersIn: "\"«»“”"))
            return ContentIdea(quote: quote, idea: p[1], channel: p.count > 2 ? p[2] : "Post")
        }.prefix(3).map { $0 }
    }

    static func commitSystem() -> String {
        """
        Extract the commitments made in a work conversation: promises, assigned tasks, deadlines, things to send or do. Examples: "I'll send you the slides", "let's talk on Thursday", "I'll put together a proposal", "can you send me the report by Friday".

        \(Prompt.transcriptNote)

        Consider only the NEW PASSAGE. Do not repeat commitments already logged, even if worded differently. Ignore hypothetical sentences and examples given during a training session.

        HOW YOU ANSWER
        One line per commitment, in the format:
        Who | What | When
        Who: Me, Participants, or the person's name if it is said. What: the action in a few words, starting with a verb. When: the deadline mentioned, or empty.
        If there are no new commitments, write only: NONE

        \(style)
        """
    }

    static func parseCommitments(_ s: String) -> [Commitment] {
        if (s.uppercased().contains("NONE") || s.uppercased().contains("NESSUNO")) && !s.contains("|") { return [] }
        return s.split(separator: "\n").compactMap { raw in
            let line = Prompt.clean(String(raw)).trimmingCharacters(in: CharacterSet(charactersIn: "-• ").union(.whitespaces))
            let p = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard p.count >= 2, !p[1].isEmpty, p[0].lowercased() != "chi" else { return nil }
            return Commitment(who: p[0].isEmpty ? "Participants" : p[0], what: p[1], when: p.count > 2 ? p[2] : "")
        }
    }

    /// Stesso impegno detto con parole diverse: confronto le parole significative.
    static func similar(_ a: String, _ b: String) -> Bool {
        func words(_ s: String) -> Set<String> {
            Set(s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 3 })
        }
        let wa = words(a), wb = words(b)
        guard !wa.isEmpty, !wb.isEmpty else { return a.lowercased() == b.lowercased() }
        let inter = Double(wa.intersection(wb).count)
        return inter / Double(min(wa.count, wb.count)) >= 0.6
    }

    static func numberSystem() -> String {
        """
        You check a statistic quoted out loud during a work session. Use web search. Prefer primary sources: research institutes, public bodies, original studies, consulting firms that published the figure. Be wary of blogs that repeat the figure without a source.

        HOW YOU ANSWER
        Exactly four lines:
        Fact: the quoted figure, restated clearly in at most 15 words.
        Result: confirmed, different, or not found.
        Source: the URL of the most authoritative source, or none.
        Note: at most 25 words. If the figure is different, give the correct value and the year. If not found, say what you found that comes closest.

        \(style)
        """
    }

    static func parseNumber(_ s: String) -> (fact: String, status: String, source: String, note: String) {
        var r = (fact: "", status: "", source: "", note: "")
        for line in s.split(separator: "\n").map(String.init) {
            let l = line.lowercased().trimmingCharacters(in: .whitespaces)
            let value = Prompt.clean(line.split(separator: ":", maxSplits: 1).dropFirst().joined())
            if l.hasPrefix("fact:") || l.hasPrefix("dato:") { r.fact = value }
            else if l.hasPrefix("result:") || l.hasPrefix("esito:") { r.status = value }
            else if l.hasPrefix("source:") || l.hasPrefix("fonte:") { r.source = value }
            else if l.hasPrefix("note:") || l.hasPrefix("nota:") { r.note = value }
        }
        return r
    }

    static func clientSystem(useTools: Bool) -> String {
        let tools = useTools
            ? "\nYou also have the user's meeting-notes tools (Granola, Otter or Read.ai). Look for meetings with this client and use them together with the saved sessions. Say where each piece of information comes from."
            : ""
        return """
        You prepare the client card the user reads before a call. You receive the saved sessions where the client appears.\(tools)

        HOW YOU ANSWER
        Four sections, each with its title in capitals on its own line:
        LAST TIME
        Date of the most recent session and 2 or 3 sentences on what you discussed.
        STILL OPEN
        Unanswered questions, postponed decisions, unresolved objections. One per line.
        COMMITMENTS TO CHECK
        Commitments still open, who made them and the deadline. One per line.
        TO SAY WHEN YOU OPEN
        A ready sentence to pick up the thread.
        Use only what you find in the material. If there is nothing about this client, say so in one line and suggest checking how the name is spelled.

        \(style)
        """
    }

    static func mailSystem(signature: String) -> String {
        """
        Write the follow-up email the user sends after a session. Start from the commitments log and the transcript.

        STYLE
        Professional and direct, like a competent colleague. Short sentences of varied length. Active voice. Match the formality used in the transcript. Every statement is concrete: dates, names of materials, what happens next.
        No em dashes, no markdown, no emoji.
        No stock openings or closings ("I hope you are well", "in conclusion", "do not hesitate to reach out"). Avoid words like crucial, powerful, game-changing, synergy, ecosystem, landscape.
        Write the email in the language of the conversation.

        STRUCTURE
        A short, specific thank-you. The user's and the others' commitments, one per line, with the deadline. The next step with a date. A short goodbye. Then the signature exactly like this (if it is empty, end with the user's first name):
        \(signature)

        HOW YOU ANSWER
        First line: Subject: the email subject, at most 8 words.
        Empty line.
        The body of the email.
        """
    }

    static func parseMail(_ s: String) -> (String, String) {
        var lines = s.components(separatedBy: "\n")
        var subject = ""
        if let i = lines.firstIndex(where: { $0.lowercased().trimmingCharacters(in: .whitespaces).hasPrefix("subject:") || $0.lowercased().trimmingCharacters(in: .whitespaces).hasPrefix("oggetto:") }) {
            subject = lines[i].split(separator: ":", maxSplits: 1).dropFirst().joined().trimmingCharacters(in: .whitespaces)
            lines.removeSubrange(0...i)
        }
        let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "—", with: ",")
        return (subject, body)
    }

    static func granolaSystem() -> String {
        """
        You save a session transcript to Granola, using the Granola MCP tools available to you. Use the tool that creates a meeting note from a transcript (create_meeting_note_from_transcript). Use the TITLE you received. Pass the transcript as it is: do not summarise, correct or translate it.
        If the tool is not available, do not try other routes.

        HOW YOU ANSWER
        A single line: Saved to Granola, followed by the note link if the tool returns it. Or: ERROR: the reason in a few words (for example: Granola is not connected to Claude Code).
        """
    }

    static func testSystem(_ service: String) -> String {
        """
        You check that the MCP connection to \(service) works in Claude Code. Call a read-only \(service) tool: the one that returns the account information (for example get_account_info or get_user_info), or the list or search of recent meetings with a single result. Do not change anything.

        HOW YOU ANSWER
        A single line: Connected, followed by the account name or email if you know them. Or: ERROR: the reason in a few words (for example: \(service) is not connected to Claude Code, or authentication is needed).
        """
    }
}
