import Foundation
import AppKit
import AVFoundation

/// Collega ascolto, trascrizione, archivio e suggerimenti.
final class Engine {
    let state: AppState
    let knowledge = KnowledgeBase()
    /// schede Formazione, Registro e Note
    lazy var bench = Workbench(state: state, knowledge: knowledge)
    var onReportStarted: (() -> Void)?

    private var transcribers: [StreamTranscriber] = []
    private let mic = MicCapture()
    private let system = SystemAudioCapture()
    private var wordsSinceAnalysis = 0
    private var wordsSinceRadar = 0
    private var lastAnalysis = Date.distantPast
    private var lastRadar = Date.distantPast
    private var pending = false
    private var inFlight = 0
    private var sessionStart = Date()
    private var starting = false
    private var radarTimer: Timer?
    private var levelTimer: Timer?
    private let micMeter = LevelMeter()
    private let sysMeter = LevelMeter()
    private var healthChecked = false
    private var sessionVotes = 0
    private var liveTriggered = Set<Speaker>()
    private var lastCoachEval = Date.distantPast
    private var lastLiveTrigger = ""

    // coach dal vivo, avvisi, stop nei silenzi (idee da Call.md)
    let coach = LiveCoach()
    /// la sessione aperta: chi l'ha avviata può ricevere il pannello indietro dopo la condivisione
    var onShield: ((_ sharing: Bool, _ mode: String) -> Void)?
    private var utteranceStart: [Speaker: Date] = [:]
    private var lastVoice = Date()
    private var quietSnoozeUntil = Date.distantPast
    private var quietAskedAt: Date?
    private var guardTimer: Timer?
    private var micBusySince: Date?
    private var callSnoozeUntil = Date.distantPast
    private var sleptAt: Date?

    let cam = FaceCam()

    init(state: AppState) {
        self.state = state
        system.onStop = { [weak self] msg in
            self?.state.status = "System audio interrupted: \(msg)"
        }
        cam.onGesture = { [weak self] g in self?.handleGesture(g) }
        cam.onMetrics = { [weak self] m in self?.state.mirror = m }
        cam.onError = { [weak self] msg in
            self?.state.cameraError = msg
            self?.state.cameraOn = false
        }
        reindexArchive()
        startGuard()
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sleptAt = Date()
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.didWake()
        }
    }

    // MARK: camera: gesti e Specchio

    /// La camera è accesa se servono i gesti durante l'ascolto, oppure se lo Specchio è aperto.
    func updateCamera() {
        let want = Prefs.cameraTermsAccepted && ((Prefs.gesturesOn && state.listening) || state.mirrorOn)
        if want && !state.cameraOn {
            state.cameraError = nil
            state.cameraOn = true
            cam.start()
        } else if !want && state.cameraOn {
            state.cameraOn = false
            state.mirror = MirrorMetrics()
            cam.stop()
        }
    }

    func toggleMirror() {
        guard Prefs.cameraTermsAccepted else { return }
        state.mirrorOn.toggle()
        updateCamera()
    }

    private func handleGesture(_ g: HandGesture) {
        // fuori dall'ascolto i gesti si vedono nello Specchio ma non fanno niente
        let action = g.action
        let active = state.listening && Prefs.gesturesOn
        state.lastGesture = g.rawValue + (active ? " → " + action.rawValue : " (test)")
        guard active, action != .nessuna else { return }
        state.gestureToast = "\(g.rawValue) → \(action.rawValue)"
        NSSound(named: "Pop")?.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            if self?.state.gestureToast?.hasPrefix(g.rawValue) == true { self?.state.gestureToast = nil }
        }
        Log.write("gesture: \(g.key) -> \(action.rawValue)")
        switch action {
        case .nessuna: break
        case .risposta: quick(.risposta)
        case .considerazione: quick(.considerazione)
        case .battuta: quick(.battuta)
        case .suggerisci: analyze()
        case .utile:
            if let s = state.suggestions.first, s.vote != .up { vote(s.id, .up) }
        case .compatto: state.compact.toggle()
        case .ascolto: toggleListening()
        }
    }

    // MARK: archivio (1)

    func reindexArchive() {
        knowledge.reindex(folder: Prefs.archiveFolder) { [weak self] files, chunks in
            self?.state.archiveFiles = files
            self?.state.archiveChunks = chunks
        }
    }

    func openArchive() {
        let f = Prefs.archiveFolder
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        NSWorkspace.shared.open(f)
    }

    // MARK: ascolto

    func toggleListening() {
        if state.listening { stop() } else { Task { await self.start() } }
    }

    func start() async {
        guard !starting else { return }
        starting = true
        defer { starting = false }

        status("Checking permissions…")
        let speechOK = await Permissions.speech()
        Log.write("speech recognition permission: \(speechOK)")
        guard speechOK else {
            status("Speech Recognition permission is needed: System Settings > Privacy & Security.")
            return
        }
        let wantMic = Prefs.captureMic
        let wantSystem = Prefs.captureSystem
        if wantMic {
            let micAllowed = await Permissions.microphone()
            if !micAllowed {
                status("Microphone permission is needed: System Settings > Privacy & Security.")
                return
            }
        }
        let locale = Locale(identifier: Prefs.language)
        let micT = wantMic ? StreamTranscriber(speaker: .me, locale: locale) : nil
        let sysT = wantSystem ? StreamTranscriber(speaker: .others, locale: locale) : nil
        if (wantMic && micT == nil) || (wantSystem && sysT == nil) {
            status("Speech recognition is not available for \(Prefs.language).")
            return
        }

        var warnings: [String] = []
        if ClaudeCode.resolvePath() == nil {
            warnings.append("Claude Code not found: I will listen and transcribe, but suggestions will not run.")
        }
        var systemOK = false
        if let sysT {
            let screenOK = Permissions.screenCapture()
            Log.write("screen and audio recording permission: \(screenOK)")
            if !screenOK {
                warnings.append("To hear the others, grant \"Screen & System Audio Recording\" to Sherlock and restart the app.")
            } else {
                do {
                    let m = sysMeter
                    m.reset()
                    try await system.start { buffer in sysT.append(buffer); m.push(buffer) }
                    Log.write("system audio: capture started")
                    systemOK = true
                } catch {
                    Log.write("system audio: error \(error.localizedDescription)")
                    warnings.append("System audio not active: \(error.localizedDescription)")
                }
            }
        }
        let activeSystem = systemOK ? sysT : nil
        let collected = warnings
        DispatchQueue.main.async {
            self.finishStart(micT: micT, sysT: activeSystem, warnings: collected)
        }
    }

    private func finishStart(micT: StreamTranscriber?, sysT: StreamTranscriber?, warnings: [String]) {
        var warnings = warnings
        transcribers = []
        state.micActive = false
        state.systemActive = false
        state.segments = []
        state.suggestions = []
        state.live = [:]
        state.radar = RadarMetrics()
        state.radarLines = []
        wordsSinceAnalysis = 0
        wordsSinceRadar = 0
        sessionVotes = 0
        lastRadar = Date()
        sessionStart = Date()
        bench.sessionStarted()
        coach.reset()
        state.nudge = nil
        utteranceStart = [:]
        lastVoice = Date()
        quietAskedAt = nil
        quietSnoozeUntil = .distantPast
        if state.notice?.kind == .callDetected || state.notice?.kind == .meetingOver { state.notice = nil }

        if let micT {
            do {
                let m = micMeter
                m.reset()
                try mic.start { buffer in micT.append(buffer); m.push(buffer) }
                state.micActive = true
                Log.write("microphone: capture started")
                wire(micT)
            } catch {
                warnings.append("Microphone not active: \(error.localizedDescription)")
            }
        }
        if let sysT {
            wire(sysT)
            state.systemActive = true
        }
        healthChecked = false
        Log.write("listening started: microphone \(micT != nil), system audio \(sysT != nil), warnings: \(warnings.joined(separator: " | "))")

        guard !transcribers.isEmpty else {
            state.status = warnings.joined(separator: " ")
            return
        }
        state.listening = true
        updateCamera()
        state.listeningSince = Date()
        levelTimer?.invalidate()
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            guard let self else { return }
            let me = self.micMeter.read()
            let others = self.sysMeter.read()
            let st = self.state
            if abs(me - st.levelMe) > 0.02 { st.levelMe = me }
            if abs(others - st.levelOthers) > 0.02 { st.levelOthers = others }
            let v = max(me, others)
            if abs(v - st.level) > 0.02 { st.level = v }
            st.buffersMe = self.micMeter.buffers
            st.buffersOthers = self.sysMeter.buffers
            self.healthCheck()
        }
        radarTimer?.invalidate()
        radarTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            self?.radarTick()
        }
        let local = transcribers.allSatisfy { $0.isOnDevice }
        let base = local ? "Listening (transcribing on the Mac)." : "Listening (transcribing via Apple's servers)."
        state.status = ([base] + warnings).joined(separator: " ")
        if Prefs.consentNotice {
            showNotice(LiveNotice(kind: .consent, icon: "hand.raised",
                                  title: "Let participants know",
                                  text: "Copy a line to paste into the call chat, or say it out loud.",
                                  primary: "Copy the line", secondary: "Close"), autoClose: 60)
        }
    }

    /// Dopo 6 secondi controlla che l'audio entri davvero da entrambe le fonti.
    private func healthCheck() {
        guard !healthChecked, let since = state.listeningSince,
              Date().timeIntervalSince(since) > 6 else { return }
        healthChecked = true
        var problems: [String] = []
        if state.micActive && micMeter.buffers == 0 {
            problems.append("No audio from the microphone: check System Settings > Privacy & Security > Microphone.")
        }
        if state.systemActive && sysMeter.buffers == 0 {
            problems.append("No audio from the Mac: check Privacy & Security > Screen & System Audio Recording, then restart the app.")
        }
        Log.write("check after 6 s: microphone buffers \(micMeter.buffers), system audio buffers \(sysMeter.buffers)")
        if !problems.isEmpty { state.status = problems.joined(separator: " ") }
    }

    private func wire(_ t: StreamTranscriber) {
        t.onIssue = { [weak self] _, message in self?.state.status = message }
        t.onPartial = { [weak self] speaker, text in
            if self?.utteranceStart[speaker] == nil { self?.utteranceStart[speaker] = Date() }
            self?.lastVoice = Date()
            self?.state.live[speaker] = text
            self?.handlePartial(speaker: speaker, text: text)
        }
        t.onFinal = { [weak self] speaker, text in self?.handleFinal(speaker: speaker, text: text) }
        t.start()
        transcribers.append(t)
    }

    func stop() {
        mic.stop()
        let sys = system
        Task { await sys.stop() }
        transcribers.forEach { $0.stop() }
        transcribers = []
        radarTimer?.invalidate()
        radarTimer = nil
        levelTimer?.invalidate()
        levelTimer = nil
        state.level = 0
        state.levelMe = 0
        state.levelOthers = 0
        state.micActive = false
        state.systemActive = false
        state.listeningSince = nil
        Log.write("listening stopped: \(state.segments.count) sentences transcribed")
        state.listening = false
        state.live = [:]
        state.nudge = nil
        utteranceStart = [:]
        if state.notice?.kind == .meetingOver || state.notice?.kind == .consent { state.notice = nil }
        if !state.segments.isEmpty {
            UsageStats.shared.recordSession(start: sessionStart, end: Date(), commitments: state.commitments.count)
        }
        if let url = SessionLog.save(start: sessionStart, segments: state.segments,
                                     suggestions: state.suggestions, mode: Prefs.mode,
                                     notes: Prefs.sessionNotes, client: state.clientName,
                                     commitments: state.commitments) {
            state.status = "Listening stopped. Session saved in Documents/Sherlock/\(url.lastPathComponent)"
            if Prefs.postSession, state.segments.count >= 4 { makeReport() }
            bench.sessionEnded(mode: Prefs.mode)
        } else {
            state.status = "Listening stopped."
        }
        updateCamera()
    }

    func clear() {
        state.suggestions = []
        state.segments = []
        state.live = [:]
        state.radarLines = []
        wordsSinceAnalysis = 0
        bench.reset()
    }

    private func counts(_ speaker: Speaker) -> Bool {
        speaker == .others || Prefs.triggerOnMic
    }

    /// Mentre l'altro parla: se sta facendo una domanda o il discorso è già abbastanza lungo,
    /// parto subito, senza aspettare la fine della frase.
    private func handlePartial(speaker: Speaker, text: String) {
        guard counts(speaker), Prefs.autoAnalyze, Prefs.liveSuggestions, !state.busy else { return }
        let words = Heuristics.wordCount(text)
        let since = Date().timeIntervalSince(lastAnalysis)
        let isQuestion = Heuristics.looksLikeQuestion(text) && words >= 6
        let longEnough = wordsSinceAnalysis + words >= max(18, Prefs.minWords / 2)
            && since >= max(8, Prefs.minInterval / 2)
        guard (isQuestion && since > 5) || longEnough else { return }
        guard !text.hasPrefix(lastLiveTrigger) || lastLiveTrigger.isEmpty
                || words > Heuristics.wordCount(lastLiveTrigger) + 12 else { return }
        lastLiveTrigger = text
        liveTriggered.insert(speaker)
        analyze(trigger: text)
    }

    private func handleFinal(speaker: Speaker, text: String) {
        if !state.segments.contains(where: { $0.speaker == speaker }) {
            Log.write("first sentence transcribed from \(speaker.rawValue)")
        }
        let seg = Segment(speaker: speaker, text: text, date: Date(), start: utteranceStart.removeValue(forKey: speaker))
        lastVoice = Date()
        state.segments.append(seg)
        if state.segments.count > 1500 { state.segments.removeFirst(200) }
        state.live[speaker] = nil
        bench.onFinal(seg)

        guard counts(speaker) else { return }
        let words = Heuristics.wordCount(text)
        wordsSinceRadar += words
        let alreadyLive = liveTriggered.remove(speaker) != nil
        lastLiveTrigger = ""
        guard Prefs.autoAnalyze else { return }
        wordsSinceAnalysis += words
        let since = Date().timeIntervalSince(lastAnalysis)
        // La frase è già stata suggerita mentre veniva detta: non la ripeto.
        if alreadyLive && since < 12 { return }

        if Heuristics.looksLikeQuestion(text), words >= 3, since > 4 {
            analyze(trigger: text)
        } else if wordsSinceAnalysis >= Prefs.minWords, since >= Prefs.minInterval {
            analyze(trigger: text)
        }
    }

    // MARK: suggerimenti (3: risposta rapida e spunti ragionati in parallelo)

    func analyze(trigger: String? = nil) {
        if state.busy { pending = true; return }
        let transcript = buildTranscript(seconds: 240, maxLines: 40, maxChars: 6000)
        guard !transcript.isEmpty else {
            state.status = "I have not heard anything to analyse yet."
            return
        }
        guard ClaudeCode.resolvePath() != nil else {
            state.status = ClaudeCodeError.notFound.localizedDescription
            return
        }

        let s = Suggestion(trigger: trigger ?? lastLine())
        UsageStats.shared.recordSuggestion()
        state.suggestions.insert(s, at: 0)
        if state.suggestions.count > 60 { state.suggestions.removeLast() }
        state.busy = true
        inFlight = 2
        lastAnalysis = Date()
        wordsSinceAnalysis = 0

        let id = s.id
        let ctx = PromptContext.current(briefing: state.briefing)
        let snippets = knowledge.search(String(transcript.suffix(900)), k: 4)
        let recentSpunti = state.suggestions.dropFirst().prefix(3)
            .flatMap { [$0.spunto, $0.opportunita] }
            .filter { !$0.isEmpty }
        state.modify(id) { $0.sources = Array(Set(snippets.map { $0.source })).sorted() }
        let prompt = "TRANSCRIPT\n\(transcript)"
        let st = self.state

        // Risposta: modello rapido
        let fast = ClaudeRequest(model: Prefs.fastModel, system: Prompt.answerSystem(ctx),
                                 prompt: prompt, timeout: 45)
        Task {
            var err: String?
            var output = ""
            do {
                output = try await ClaudeCode.run(fast) { full in
                    let text = Prompt.cleanAnswer(full)
                    DispatchQueue.main.async { st.modify(id) { $0.answer = text } }
                }
            } catch { err = error.localizedDescription }
            let text = Prompt.cleanAnswer(output)
            let e = err
            DispatchQueue.main.async {
                st.modify(id) {
                    if !text.isEmpty { $0.answer = text }
                    $0.answerDone = true
                    if let e { $0.error = e }
                }
                if e == nil, Prefs.verifyEnabled, text.lowercased().hasPrefix("correzione") {
                    self.verify(id: id, answer: text, transcript: String(transcript.suffix(1500)))
                }
                self.partDone(error: e)
            }
        }

        // Spunti: modello ragionato con archivio
        let deep = ClaudeRequest(model: Prefs.deepModel,
                                 system: Prompt.bridgeSystem(ctx, snippets: snippets, recent: recentSpunti),
                                 prompt: prompt, timeout: 75)
        Task {
            var err: String?
            var output = ""
            do {
                output = try await ClaudeCode.run(deep) { full in
                    let p = Prompt.parseBridge(full)
                    DispatchQueue.main.async {
                        st.modify(id) { $0.spunto = p.0; $0.opportunita = p.1; $0.provocazione = p.2 }
                    }
                }
            } catch { err = error.localizedDescription }
            let p = Prompt.parseBridge(output)
            let e = err
            DispatchQueue.main.async {
                st.modify(id) {
                    if !p.0.isEmpty || !p.1.isEmpty || !p.2.isEmpty {
                        $0.spunto = p.0; $0.opportunita = p.1; $0.provocazione = p.2
                    }
                    $0.bridgeDone = true
                    if let e, $0.error == nil { $0.error = e }
                }
                self.partDone(error: e)
            }
        }
    }

    private func partDone(error: String?) {
        if let error { Log.write("Claude Code: \(error)") }
        inFlight -= 1
        if let error { state.status = error }
        guard inFlight <= 0 else { return }
        inFlight = 0
        state.busy = false
        if error == nil { state.status = state.listening ? "Listening." : "Ready." }
        if pending {
            pending = false
            if wordsSinceAnalysis > 0 { analyze() }
        }
    }

    // MARK: barra "Chiedi"

    func ask() {
        let question = state.askText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        state.askText = ""
        runAsk(prompt: "THE USER'S QUESTION\n\(question)", trigger: "You: " + question, kind: "Question", seconds: 600)
    }

    /// Risposta, considerazione o battuta, subito, sulla trascrizione di questo momento
    /// (compresa la frase che qualcuno sta ancora dicendo).
    func quick(_ action: QuickAction, focus: String? = nil) {
        let trigger = focus ?? lastLine()
        state.tab = .palco
        runAsk(prompt: "THE USER'S REQUEST\n\(action.instruction(focus: focus))",
               trigger: trigger, kind: action.rawValue, seconds: 300)
    }

    /// Tre spunti per rilanciare la conversazione, sugli ultimi dieci minuti.
    func spunti() {
        state.tab = .palco
        runAsk(prompt: """
            THE USER'S REQUEST
            Suggest three conversation openers the user can launch right now to move the discussion forward: an open question, a link to a concrete case or figure, a change of perspective. All tied to what was just said. One per line, each a short sentence, with no numbers, dashes or bullet points.
            """, trigger: lastLine(), kind: "Openers", seconds: 600)
    }

    private func runAsk(prompt request: String, trigger: String, kind: String, seconds: TimeInterval) {
        guard ClaudeCode.resolvePath() != nil else {
            state.status = ClaudeCodeError.notFound.localizedDescription
            return
        }
        var s = Suggestion(trigger: trigger)
        UsageStats.shared.recordSuggestion()
        s.bridgeDone = true
        s.kind = kind
        state.suggestions.insert(s, at: 0)
        if state.suggestions.count > 60 { state.suggestions.removeLast() }
        let id = s.id
        let ctx = PromptContext.current(briefing: state.briefing)
        let transcript = buildTranscript(seconds: seconds, maxLines: 80, maxChars: 9000)
        let prompt = (transcript.isEmpty ? "" : "TRANSCRIPT\n\(transcript)\n\n") + request
        let req = ClaudeRequest(model: Prefs.fastModel, system: Prompt.askSystem(ctx), prompt: prompt, timeout: 60)
        let st = self.state
        Task {
            var output = ""
            var err: String?
            do {
                output = try await ClaudeCode.run(req) { full in
                    let t = Prompt.clean(full)
                    DispatchQueue.main.async { st.modify(id) { $0.answer = t } }
                }
            } catch { err = error.localizedDescription }
            let t = Prompt.clean(output)
            let e = err
            DispatchQueue.main.async {
                st.modify(id) {
                    if !t.isEmpty { $0.answer = t }
                    $0.answerDone = true
                    if let e { $0.error = e }
                }
            }
        }
    }

    // MARK: verifica (5)

    private func verify(id: UUID, answer: String, transcript: String) {
        state.modify(id) { $0.verification = Verification() }
        let req = ClaudeRequest(model: Prefs.deepModel, system: Prompt.verifySystem(),
                                prompt: Prompt.verifyPrompt(answer: answer, transcript: transcript),
                                allowedTools: ["WebSearch"], maxTurns: 6, timeout: 90)
        let st = self.state
        Task {
            var v: Verification
            do {
                let text = try await ClaudeCode.run(req)
                v = Prompt.parseVerification(text)
                if v.status.isEmpty { v.note = String(Prompt.clean(text).prefix(160)) }
            } catch {
                v = Verification()
                v.error = error.localizedDescription
            }
            v.done = true
            let result = v
            DispatchQueue.main.async { st.modify(id) { $0.verification = result } }
        }
    }

    // MARK: radar (4)

    private func radarTick() {
        guard state.listening else { return }
        liveCoachTick()
        if quietTick() { return }
        bench.tick(listeningSince: state.listeningSince)
        state.radar = computeMetrics()
        state.coach = computeCoach(for: state.coachTarget)
        if Prefs.mode == .publicSpeaking, !state.coachBusy,
           Date().timeIntervalSince(lastCoachEval) >= Prefs.radarMinutes * 60,
           state.coach.wordsPerMinute > 0 {
            evaluateSpeaker()
        }
        guard Prefs.radarEnabled, !state.radarBusy,
              Date().timeIntervalSince(lastRadar) >= Prefs.radarMinutes * 60,
              wordsSinceRadar >= 30 else { return }
        refreshRadar()
    }

    func refreshRadar() {
        guard !state.radarBusy else { return }
        let transcript = buildTranscript(seconds: 720, maxLines: 120, maxChars: 12000)
        guard !transcript.isEmpty, ClaudeCode.resolvePath() != nil else { return }
        state.radar = computeMetrics()
        state.radarBusy = true
        lastRadar = Date()
        wordsSinceRadar = 0
        let ctx = PromptContext.current(briefing: state.briefing)
        let req = ClaudeRequest(model: Prefs.deepModel, system: Prompt.radarSystem(ctx, metrics: state.radar),
                                prompt: "TRANSCRIPT\n\(transcript)", timeout: 75)
        let st = self.state
        Task {
            var lines: [String] = []
            var err: String?
            do {
                let raw = try await ClaudeCode.run(req)
                lines = Prompt.parseLines(raw)
            }
            catch { err = error.localizedDescription }
            let l = lines
            let e = err
            DispatchQueue.main.async {
                st.radarBusy = false
                if !l.isEmpty { st.radarLines = Array(l.prefix(3)); st.radarUpdated = Date() }
                if let e { st.status = "Radar: \(e)" }
            }
        }
    }

    private func computeMetrics() -> RadarMetrics {
        let now = Date()
        let window = state.segments.filter { now.timeIntervalSince($0.date) <= 600 }
        let others = window.filter { $0.speaker == .others }
        let wordsOthers = others.reduce(0) { $0 + Heuristics.wordCount($1.text) }
        let wordsAll = window.reduce(0) { $0 + Heuristics.wordCount($1.text) }
        var m = RadarMetrics()
        m.othersShare = wordsAll > 0 ? Int((Double(wordsOthers) / Double(wordsAll) * 100).rounded()) : 0
        m.questions = window.filter { counts($0.speaker) && Heuristics.looksLikeQuestion($0.text) }.count
        if let last = state.segments.last(where: { $0.speaker == .others }) {
            m.minutesSinceOthers = now.timeIntervalSince(last.date) / 60
        }
        if let first = window.first {
            let minutes = max(1, now.timeIntervalSince(first.date) / 60)
            m.wordsPerMinute = Int(Double(wordsAll) / minutes)
        }
        let recurringSource = state.segments
            .filter { now.timeIntervalSince($0.date) <= 900 && counts($0.speaker) }
            .map { $0.text }
        m.recurring = Terms.top(recurringSource, k: 6)
        return m
    }

    private static let fillerWords: Set<String> = [
        "um", "uh", "erm", "like", "basically", "actually", "literally", "you know", "i mean", "sort of", "kind of",
        "cioè", "tipo", "praticamente", "diciamo", "insomma", "allora", "quindi", "ehm", "eh",
        "mmm", "boh", "niente", "sostanzialmente", "letteralmente", "ok", "okay", "attimino", "vabbè"
    ]

    func refreshCoach() {
        state.coach = computeCoach(for: state.coachTarget)
    }

    /// Valutazione da coach di public speaking della persona scelta (tu o loro).
    func evaluateSpeaker() {
        guard !state.coachBusy, ClaudeCode.resolvePath() != nil else { return }
        let target = state.coachTarget
        let lines = state.segments
            .filter { Date().timeIntervalSince($0.date) <= 600 }
            .map { "[\($0.speaker.rawValue)] \($0.text)" }
        guard !lines.isEmpty else {
            state.status = "I have not heard enough to assess yet."
            return
        }
        let metrics = computeCoach(for: target)
        state.coach = metrics
        state.coachBusy = true
        lastCoachEval = Date()
        let who = target == .me ? "the user ([Me])" : "the other person ([Others])"
        let ctx = PromptContext.current(briefing: state.briefing)
        let req = ClaudeRequest(model: Prefs.deepModel,
                                system: Prompt.speakingCoachSystem(ctx, who: who, metrics: metrics),
                                prompt: "TRANSCRIPT\n" + String(lines.joined(separator: "\n").suffix(12000)),
                                timeout: 90)
        let st = self.state
        Task {
            var output = ""
            var err: String?
            do { output = try await ClaudeCode.run(req) } catch { err = error.localizedDescription }
            let parsed = Prompt.parseCoach(output)
            let e = err
            DispatchQueue.main.async {
                st.coachBusy = false
                if !parsed.0.isEmpty || !parsed.1.isEmpty {
                    st.coachScores = parsed.0
                    st.coachNotes = parsed.1
                    st.coachUpdated = Date()
                }
                if let e { st.status = "Coach: \(e)" }
            }
        }
    }

    private func computeCoach(for target: Speaker) -> CoachMetrics {
        let now = Date()
        let window = state.segments.filter { now.timeIntervalSince($0.date) <= 600 }
        let mine = window.filter { $0.speaker == target }
        var c = CoachMetrics()
        let myWords = mine.reduce(0) { $0 + Heuristics.wordCount($1.text) }
        let allWords = window.reduce(0) { $0 + Heuristics.wordCount($1.text) }
        c.myShare = allWords > 0 ? Int((Double(myWords) / Double(allWords) * 100).rounded()) : 0
        if let first = mine.first {
            let minutes = max(1, now.timeIntervalSince(first.date) / 60)
            c.wordsPerMinute = Int(Double(myWords) / minutes)
        }
        var counts: [String: Int] = [:]
        for seg in mine {
            for w in seg.text.lowercased().components(separatedBy: CharacterSet.letters.inverted)
            where Self.fillerWords.contains(w) {
                counts[w, default: 0] += 1
            }
        }
        c.fillers = counts.values.reduce(0, +)
        c.topFillers = counts.sorted { $0.value > $1.value }.prefix(3).map { "\($0.key) ×\($0.value)" }
        c.myQuestions = mine.filter { Heuristics.looksLikeQuestion($0.text) }.count
        // monologo più lungo: frasi tue consecutive senza interventi degli altri
        var longest: TimeInterval = 0
        var runStart: Date?
        var runEnd: Date?
        for seg in window {
            if seg.speaker == target {
                if runStart == nil { runStart = seg.date }
                runEnd = seg.date
            } else {
                if let a = runStart, let b = runEnd { longest = max(longest, b.timeIntervalSince(a)) }
                runStart = nil
                runEnd = nil
            }
        }
        if let a = runStart, let b = runEnd { longest = max(longest, b.timeIntervalSince(a)) }
        c.longestMonologue = Int(longest)
        return c
    }

    // MARK: briefing (2)

    func addBriefingFiles(_ urls: [URL]) {
        for url in urls {
            guard let text = TextExtractor.text(from: url), !text.isEmpty else {
                state.status = "Format not readable: \(url.lastPathComponent). Use txt, md, csv, pdf, docx or rtf."
                continue
            }
            state.briefingFiles.append(BriefingFile(name: url.lastPathComponent, text: String(text.prefix(20000))))
        }
    }

    func removeBriefingFile(_ id: UUID) {
        state.briefingFiles.removeAll { $0.id == id }
    }

    func pickBriefingFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = []
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK { addBriefingFiles(panel.urls) }
    }

    func prepareBriefing() {
        guard !state.briefingBusy else { return }
        guard ClaudeCode.resolvePath() != nil else {
            state.status = ClaudeCodeError.notFound.localizedDescription
            return
        }
        var material = "CONTEXT NOTES\n\(Prefs.sessionNotes)\n"
        for f in state.briefingFiles {
            material += "\n\nFILE: \(f.name)\n\(f.text.prefix(12000))"
        }
        let existing = state.briefing.trimmingCharacters(in: .whitespacesAndNewlines)
        if !existing.isEmpty { material += "\n\nPREVIOUS BRIEFING TO UPDATE\n\(existing)" }

        let tools = Prefs.briefingTools
        let req = ClaudeRequest(model: Prefs.deepModel, system: Prompt.briefingSystem(useTools: !tools.isEmpty),
                                prompt: material, allowedTools: tools,
                                maxTurns: tools.isEmpty ? 1 : 10, allowMCP: !tools.isEmpty, timeout: 180)
        state.briefingBusy = true
        state.status = "Preparing the briefing…"
        let st = self.state
        Task {
            var text = ""
            var err: String?
            do { text = try await ClaudeCode.run(req) } catch { err = error.localizedDescription }
            let t = Prompt.clean(text)
            let e = err
            DispatchQueue.main.async {
                st.briefingBusy = false
                if !t.isEmpty { st.briefing = t }
                st.status = e ?? "Briefing ready. I will use it in every suggestion."
            }
        }
    }

    // MARK: voti (7)

    func vote(_ id: UUID, _ v: Vote) {
        let old = state.suggestions.first(where: { $0.id == id })?.vote ?? .none
        state.modify(id) { $0.vote = ($0.vote == v) ? .none : v }
        let new = state.suggestions.first(where: { $0.id == id })?.vote ?? .none
        UsageStats.shared.recordVote(old: old, new: new)
        guard let s = state.suggestions.first(where: { $0.id == id }), s.vote != .none else { return }
        Learning.record(s, mode: Prefs.mode)
        sessionVotes += 1
    }

    private func learnFromVotes(_ voted: [Suggestion]) {
        guard !voted.isEmpty else { return }
        var input = "CURRENT RULES\n\(Learning.load())\n\nRATED SUGGESTIONS\n"
        for s in voted {
            input += "\nRating \(s.vote.rawValue > 0 ? "+1" : "-1") | Mode \(Prefs.mode.rawValue)\n"
            input += "On: \(s.trigger)\nAnswer: \(s.answer)\nIdea: \(s.spunto)\nOpportunity: \(s.opportunita)\nChallenge: \(s.provocazione)\n"
        }
        let req = ClaudeRequest(model: Prefs.deepModel, system: Prompt.learnSystem(), prompt: input, timeout: 90)
        Task {
            if let rules = try? await ClaudeCode.run(req) {
                let r = Prompt.parseLines(rules).prefix(12).joined(separator: "\n")
                if !r.isEmpty { Learning.save(r) }
            }
        }
    }

    // MARK: report di fine sessione (6)

    func makeReport() {
        guard !state.reportBusy, !state.segments.isEmpty else { return }
        guard ClaudeCode.resolvePath() != nil else {
            state.status = ClaudeCodeError.notFound.localizedDescription
            return
        }
        state.reportBusy = true
        state.report = ""
        onReportStarted?()

        let ctx = PromptContext.current(briefing: state.briefing)
        let transcript = Self.headAndTail(SessionLog.transcriptText(state.segments), max: 60000)
        let shown = String(SessionLog.suggestionsText(state.suggestions).suffix(15000))
        let prompt = "FULL TRANSCRIPT\n\(transcript)\n\nSUGGESTIONS SHOWN\n\(shown)"
        let req = ClaudeRequest(model: Prefs.deepModel, system: Prompt.reportSystem(ctx),
                                prompt: prompt, timeout: 240)
        let start = sessionStart
        let voted = sessionVotes >= 3 ? state.suggestions.filter { $0.vote != .none } : []
        let st = self.state
        Task {
            var text = ""
            var err: String?
            do {
                text = try await ClaudeCode.run(req) { full in
                    let t = Prompt.clean(full)
                    DispatchQueue.main.async { st.report = t }
                }
            } catch { err = error.localizedDescription }
            let t = Prompt.clean(text)
            let e = err
            DispatchQueue.main.async {
                st.reportBusy = false
                if !t.isEmpty {
                    st.report = t
                    if let url = SessionLog.saveReport(t, start: start) {
                        st.status = "Report saved in Documents/Sherlock/\(url.lastPathComponent)"
                    }
                }
                if let e {
                    st.status = "Report: \(e)"
                    if t.isEmpty { st.report = "I could not write the report.\n\n\(e)\n\nThe transcript is saved in Documents/Sherlock anyway: once fixed, open the menu and choose Report to generate it again." }
                }
                self.learnFromVotes(voted)
            }
        }
    }

    // MARK: utilità

    func openPrivacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    func copy(_ text: String, key: String) {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        state.copiedKey = key
        let st = state
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            if st.copiedKey == key { st.copiedKey = nil }
        }
    }

    // MARK: coach dal vivo

    private func liveCoachTick() {
        let now = Date()
        if var n = state.nudge {
            if !n.resolved, coach.resolved(n, segments: state.segments) {
                n.resolved = true
                state.nudge = n
                Log.write("live coach: tip followed (\(n.kind.rawValue))")
            }
            let age = now.timeIntervalSince(n.at)
            if age > 110 || (n.resolved && age > 20) { state.nudge = nil }
        }
        guard Prefs.liveCoach, state.nudge == nil else { return }
        if let n = coach.evaluate(segments: state.segments, sessionStart: sessionStart, mode: Prefs.mode, now: now) {
            state.nudge = n
            Log.write("live coach: \(n.kind.rawValue)")
        }
    }

    func dismissNudge() { state.nudge = nil }

    // MARK: avvisi con pulsanti

    private func showNotice(_ n: LiveNotice, autoClose: TimeInterval? = nil) {
        state.notice = n
        guard let autoClose else { return }
        let id = n.id
        DispatchQueue.main.asyncAfter(deadline: .now() + autoClose) { [weak self] in
            if self?.state.notice?.id == id { self?.state.notice = nil }
        }
    }

    static let consentLine = "I'm using an assistant that transcribes this conversation to help me take notes. If you'd rather I didn't, just tell me and I'll turn it off."

    /// primary: il pulsante principale. Gli avvisi di condivisione sono gestiti dal pannello (nasconde la finestra).
    func noticeAction(_ n: LiveNotice, primary: Bool) {
        state.notice = nil
        switch n.kind {
        case .consent:
            if primary { copy(Self.consentLine, key: "consent"); state.status = "Line copied: paste it into the call chat." }
        case .callDetected:
            if primary {
                Task { await self.start() }
            } else {
                callSnoozeUntil = Date().addingTimeInterval(30 * 60)
            }
        case .meetingOver:
            if primary {
                stop()
            } else {
                quietAskedAt = nil
                quietSnoozeUntil = Date().addingTimeInterval(10 * 60)
            }
        case .sharing:
            if primary { onShield?(true, "nascondi") }   // il pannello torna da solo a fine condivisione
        }
    }

    // MARK: stop automatico nei silenzi

    /// Nessuno parla da 5 minuti (15 se nessuno ha ancora parlato): chiedo se la riunione è finita.
    /// Nessuna risposta e ancora silenzio dopo altri 2 minuti: fermo e salvo. Torna true se ha fermato.
    private func quietTick() -> Bool {
        guard Prefs.autoStop else { return false }
        let now = Date()
        let quiet = now.timeIntervalSince(lastVoice)
        if let asked = quietAskedAt {
            if quiet < now.timeIntervalSince(asked) {
                // qualcuno ha ripreso a parlare
                quietAskedAt = nil
                if state.notice?.kind == .meetingOver { state.notice = nil }
                return false
            }
            if now.timeIntervalSince(asked) >= 120 {
                quietAskedAt = nil
                if state.notice?.kind == .meetingOver { state.notice = nil }
                Log.write("auto stop after \(Int(quiet / 60)) minutes of silence")
                stop()
                state.status = "I stopped listening after \(Int(quiet / 60)) minutes of silence. The session is saved."
                return true
            }
            return false
        }
        let limit: TimeInterval = state.segments.isEmpty ? 15 * 60 : 5 * 60
        guard quiet >= limit, now >= quietSnoozeUntil, state.notice == nil else { return false }
        quietAskedAt = now
        showNotice(LiveNotice(kind: .meetingOver, icon: "moon.zzz",
                              title: "Meeting over?",
                              text: "I have not heard anyone for \(Int(quiet / 60)) minutes. If you do not answer, I will stop and save in 2 minutes.",
                              primary: "Stop and save", secondary: "Keep going"))
        return false
    }

    /// Il Mac ha dormito 15 minuti o più mentre ascoltavo: la sessione è finita.
    private func didWake() {
        defer { sleptAt = nil }
        guard state.listening, Prefs.autoStop, let slept = sleptAt,
              Date().timeIntervalSince(slept) >= 15 * 60 else { return }
        Log.write("stop on wake: the Mac slept for \(Int(Date().timeIntervalSince(slept) / 60)) minutes")
        stop()
        state.status = "The Mac slept for a long time: I stopped listening and saved the session."
    }

    // MARK: guardiano: condivisione schermo e call in corso

    private func startGuard() {
        guardTimer?.invalidate()
        guardTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.guardTick() }
    }

    private func guardTick() {
        // condivisione dello schermo
        let shield = Prefs.shareShield
        if shield != "spento" {
            let sharing = CallGuard.isSharingScreen() ?? false
            if sharing != state.sharingScreen {
                state.sharingScreen = sharing
                Log.write("screen sharing: \(sharing ? "started" : "ended") (shield: \(shield))")
                if sharing {
                    if shield == "avviso" {
                        showNotice(LiveNotice(kind: .sharing, icon: "rectangle.on.rectangle",
                                              title: "You are sharing your screen",
                                              text: "Sherlock asks macOS to stay hidden, but with some call apps that is not guaranteed.",
                                              primary: "Hide Sherlock", secondary: "Stay visible"))
                    } else {
                        onShield?(true, shield)
                    }
                } else {
                    if state.notice?.kind == .sharing { state.notice = nil }
                    onShield?(false, shield)
                }
            }
        } else if state.sharingScreen {
            state.sharingScreen = false
        }

        // una call partita senza Sherlock in ascolto
        guard Prefs.callWatch, !state.listening else { micBusySince = nil; return }
        if CallGuard.micInUse() {
            if micBusySince == nil { micBusySince = Date() }
            if let since = micBusySince, Date().timeIntervalSince(since) >= 10,
               Date() >= callSnoozeUntil, state.notice == nil {
                let app = CallGuard.runningCallApp()
                showNotice(LiveNotice(kind: .callDetected, icon: "phone.bubble",
                                      title: app.map { "Are you on a \($0) call?" } ?? "Looks like you are on a call",
                                      text: "Another app has been using the microphone for a few seconds. Should I listen too?",
                                      primary: "Start listening", secondary: "Not now"))
                Log.write("call detected: microphone in use\(app.map { " (\($0))" } ?? "")")
            }
        } else {
            micBusySince = nil
            if state.notice?.kind == .callDetected { state.notice = nil }
        }
    }

    /// Per i testi lunghi tengo inizio e fine: lì stanno presentazioni, decisioni e prossimi passi.
    static func headAndTail(_ text: String, max: Int) -> String {
        guard text.count > max else { return text }
        let head = Int(Double(max) * 0.35)
        return String(text.prefix(head)) + "\n\n[… middle of the session left out for length …]\n\n"
            + String(text.suffix(max - head))
    }

    func testConnection(completion: @escaping (String) -> Void) {
        let req = ClaudeRequest(model: Prefs.fastModel, system: "Reply only with the word: connected",
                                prompt: "test", timeout: 60)
        Task {
            let start = Date()
            var msg: String
            do {
                let t = try await ClaudeCode.run(req)
                msg = "Answered in \(String(format: "%.1f", Date().timeIntervalSince(start))) seconds: \(t.prefix(40))"
            } catch {
                msg = error.localizedDescription
            }
            let m = msg
            DispatchQueue.main.async { completion(m) }
        }
    }

    private func lastLine() -> String {
        if let p = state.live[.others], !p.isEmpty { return p }
        return state.segments.last?.text ?? ""
    }

    private func buildTranscript(seconds: TimeInterval, maxLines: Int, maxChars: Int) -> String {
        let cutoff = Date().addingTimeInterval(-seconds)
        var segs = state.segments.filter { $0.date >= cutoff }
        if segs.count < 4 { segs = Array(state.segments.suffix(6)) }
        segs = Array(segs.suffix(maxLines))

        var lines = segs.map { "[\($0.speaker.rawValue)] \($0.text)" }
        for sp in [Speaker.me, Speaker.others] {
            if let p = state.live[sp], !p.isEmpty { lines.append("[\(sp.rawValue)] \(p)") }
        }
        guard !lines.isEmpty else { return "" }
        lines[lines.count - 1] = ">>> " + lines[lines.count - 1]

        var text = lines.joined(separator: "\n")
        if text.count > maxChars { text = String(text.suffix(maxChars)) }
        return text
    }

    private func status(_ s: String) {
        onMain { self.state.status = s }
    }
}
