import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Il pannello, struttura da app mobile con il design system ispirato a ClickUp.
// Spazi: margini laterali 16, 20 tra le sezioni, 8 tra etichetta e contenuto, 12 dentro i pannelli.
// Ogni sezione si apre con un'etichetta mono. I colori forti stanno solo in icone, numeri e nel riquadro dell'AI.
// Niente @State: lo stato sta in AppState (il compilatore del Mac non ha le macro SwiftUI).

struct StageView: View {
    @ObservedObject var state: AppState
    let engine: Engine
    let ui: UIActions
    @AppStorage("panelOpacity") private var opacity: Double = 1.0
    @AppStorage("mode") private var modeRaw: String = Mode.formazione.rawValue
    @AppStorage("sessionNotes") private var sessionNotes = ""
    @AppStorage("granolaAuto") private var granolaAuto = false
    @AppStorage("clientUseGranola") private var clientUseGranola = false
    @AppStorage("clientUseOtter") private var clientUseOtter = false
    @AppStorage("clientUseReadai") private var clientUseReadai = false

    /// La risposta principale: gli spunti di conversazione hanno la loro area e non la sostituiscono.
    private var current: Suggestion? { state.suggestions.first(where: { $0.kind != "Openers" }) }
    private var mode: Mode { Mode(rawValue: modeRaw) ?? .formazione }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 760
            ZStack {
                Theme.canvas
                VStack(spacing: 0) {
                    header
                    if state.onboardingStep != nil {
                        OnboardingView(state: state, engine: engine, openFeatures: ui.openFeatures)
                    } else if wide {
                        HStack(spacing: 0) {
                            sideRail
                            VStack(spacing: 0) {
                                titleRow(wide: true)
                                profileHeader(wide: true, lean: geo.size.height < 900)
                                page(wide: true)
                                askBar
                            }
                        }
                    } else {
                        titleRow(wide: false)
                        profileHeader(wide: false, lean: geo.size.height < 1000)
                        page(wide: false)
                        askBar
                        tabBar
                    }
                    Signature()
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, Space.sm)
                        .background(Theme.canvas)
                }
            }
        }
        .font(Theme.font(13))
        .ignoresSafeArea()   // niente fascia vuota in alto: si parte dal bordo della finestra
        .opacity(opacity)
    }

    @ViewBuilder
    private func page(wide: Bool) -> some View {
        if state.tab == .palco && liveMode {
            liveStage(wide: wide)
        } else {
            scrollPage(wide: wide)
        }
    }

    private func scrollPage(wide: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.lg) {
                switch state.tab {
                case .palco: if wide { palcoWide } else { palco }
                case .ascolto: ascolto
                case .formazione: formazioneTab
                case .registro: registroTab
                case .coach: coach
                case .espressioni: ExpressionsTab(state: state, engine: engine)
                case .briefing: briefing
                case .note: noteTab
                }
            }
            .padding(.horizontal, wide ? Space.xl : 16)
            .padding(.top, Space.xs)
            .padding(.bottom, Space.lg)
            .frame(maxWidth: wide ? 1100 : 560)
            .frame(maxWidth: .infinity)
            .animation(.easeOut(duration: 0.2), value: current?.id)
        }
    }

    // MARK: mattoni

    /// Sezione: etichetta mono, poi il contenuto a 8 punti.
    private func section<C: View>(_ label: String, trailing: String? = nil, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            SectionLabel(text: label, trailing: trailing)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pageTitle(_ eyebrow: String, _ title: String, _ subtitle: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            SectionLabel(text: eyebrow)
            Text(title).font(Theme.display(24)).tracking(Theme.tight(24)).foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle).font(Theme.font(13)).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func divider() -> some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }

    // MARK: barra in alto (ancorata)

    private var header: some View {
        HStack(spacing: Space.sm) {
            TrafficLights(state: state, ui: ui).fixedSize()
            Spacer(minLength: Space.sm)
            if let toast = state.gestureToast {
                Label(toast, systemImage: "hand.raised")
                    .font(Theme.font(11, .semibold))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(Capsule().fill(Theme.accentSoft))
                    .transition(.opacity)
            } else if state.cameraOn {
                Image(systemName: "video.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.success)
                    .help("Camera on for gestures or Mirror")
            }
            tourButton
            listeningBadge.fixedSize()
            Button { state.undetectable.toggle() } label: {
                Image(systemName: state.undetectable ? "eye.slash" : "eye")
            }
            .buttonStyle(CircleStyle(size: 28))
            .help(state.undetectable ? "Hidden from screen sharing" : "Visible in screen sharing")
            Button { ui.minimize() } label: { Image(systemName: "pip.enter") }
                .buttonStyle(CircleStyle(size: 28))
                .help("Shrink to one line under the webcam (⌃⌥C)")
            moreMenu
        }
        .padding(.horizontal, Space.md)
        .frame(height: 44)
        .background(Theme.canvas)
        .background(WindowDragArea())
    }

    /// Il tour delle funzioni, accanto allo stato dell'ascolto. Se lo spazio è poco resta solo l'icona.
    private var tourButton: some View {
        ViewThatFits(in: .horizontal) {
            Button { state.onboardingStep = 0 } label: {
                Label("Discover Sherlock", systemImage: "graduationcap")
                    .font(Theme.font(12, .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .panel(Radius.md)
            }
            .buttonStyle(PressStyle())
            .fixedSize()
            Button { state.onboardingStep = 0 } label: { Image(systemName: "graduationcap") }
                .buttonStyle(CircleStyle(size: 28))
        }
        .help("Discover Sherlock: the feature tour")
    }

    private var listeningBadge: some View {
        HStack(spacing: 6) {
            Circle().fill(state.listening ? Theme.recording : Theme.muted.opacity(0.4)).frame(width: 6, height: 6)
            if let since = state.listeningSince {
                TimelineView(.periodic(from: since, by: 1)) { ctx in
                    Text(elapsed(from: since, to: ctx.date))
                        .font(Theme.mono(12))
                        .foregroundStyle(Theme.ink)
                }
            } else {
                Text("paused").font(Theme.mono(12)).foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .panel(Radius.md)
    }

    private var moreMenu: some View {
        Menu {
            Button { engine.makeReport(); ui.showReport() } label: {
                Label("End-of-session report", systemImage: "doc.text")
            }
            Menu {
                Button { state.appearance = "auto" } label: { Label("Automatic", systemImage: "circle.lefthalf.filled") }
                Button { state.appearance = "light" } label: { Label("Light", systemImage: "sun.max") }
                Button { state.appearance = "dark" } label: { Label("Dark", systemImage: "moon") }
            } label: {
                Label("Appearance", systemImage: "circle.lefthalf.filled")
            }
            Menu {
                Button { state.windowMode = "sopra" } label: {
                    Label("Always on top", systemImage: state.windowMode == "sopra" ? "checkmark" : "pin")
                }
                Button { state.windowMode = "normale" } label: {
                    Label("Normal window", systemImage: state.windowMode == "normale" ? "checkmark" : "macwindow")
                }
            } label: {
                Label("Window", systemImage: "macwindow.on.rectangle")
            }
            Button { engine.clear() } label: { Label("Clear the stage", systemImage: "eraser") }
            Divider()
            Button { ProfileArt.shared.pick(.avatar) } label: { Label("Change profile photo…", systemImage: "person.crop.circle") }
            Button { ProfileArt.shared.pick(.cover) } label: { Label("Change cover…", systemImage: "photo") }
            Divider()
            Button { state.onboardingStep = 0 } label: { Label("Discover Sherlock", systemImage: "graduationcap") }
            Button { ui.openSettings() } label: { Label("Settings…", systemImage: "gearshape") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 28)
                .foregroundStyle(Theme.ink)
                .panel(Radius.md)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
    }

    private func elapsed(from: Date, to: Date) -> String {
        let s = max(0, Int(to.timeIntervalSince(from)))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%02d:%02d", s / 60, s % 60)
    }

    // MARK: barra laterale per finestre larghe

    /// Nella finestra larga le schede stanno in una colonna che galleggia sullo sfondo,
    /// con lo stesso riquadro da fumetto della barra in basso della vista stretta.
    private var sideRail: some View {
        VStack(spacing: 4) {
            ForEach(DrawerTab.allCases) { t in
                if t == DrawerTab.allCases.first(where: { $0.phase == t.phase }) {
                    HStack(spacing: 4) {
                        Rectangle().fill(Theme.hairline).frame(height: 1)
                        Text(t.phase.rawValue.uppercased())
                            .font(Theme.mono(9)).tracking(0.6).foregroundStyle(Theme.muted)
                            .fixedSize()
                        Rectangle().fill(Theme.hairline).frame(height: 1)
                    }
                    .padding(.top, t.phase == .prima ? 2 : Space.sm)
                    .padding(.bottom, 2)
                }
                Button { state.tab = t } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 15, weight: .medium))
                        Text(t.rawValue).font(Theme.font(10, state.tab == t ? .semibold : .medium))
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(state.tab == t ? Theme.onPrimary : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                        .fill(state.tab == t ? Theme.primary : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help(t.hint)
            }
        }
        .padding(6)
        .frame(width: 92)
        .mangaPanel(Radius.xxl)
        .padding(.leading, 16)
        .padding(.top, Space.xs)
        .padding(.bottom, Space.md)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: scheda Palco

    /// Il titolo grande e centrato. Si fa più piccolo mentre la trascrizione occupa il Palco.
    private func titleRow(wide: Bool) -> some View {
        let small = !wide && state.tab == .palco && liveMode
        return HStack {
            Spacer(minLength: 0)
            MangaTitle(size: small ? 26 : (wide ? 44 : 38), symmetric: true)
            Spacer(minLength: 0)
        }
        .padding(.top, small ? 0 : Space.xs)
        .padding(.bottom, small ? Space.xs : Space.md)
        .background(Theme.canvas)
        .background(WindowDragArea())
    }

    /// La carta profilo sta sopra ogni scheda, fuori dallo scorrimento.
    /// Nella finestra stretta, mentre la trascrizione occupa il Palco, diventa una riga.
    private func profileHeader(wide: Bool, lean: Bool) -> some View {
        VStack(spacing: Space.sm) {
            ProfileCard(state: state, mode: mode,
                        forceCompact: !wide && state.tab == .palco && liveMode,
                        wide: wide,
                        lean: lean,
                        onInsight: { engine.quick(.considerazione, focus: nil) },
                        onMic: { engine.toggleListening() })
            if let n = state.notice { noticeCard(n).transition(.opacity) }
            if let n = state.nudge { nudgeStrip(n).transition(.opacity) }
            if state.listening || state.thermoQuestion != nil || state.thermoLast != nil || !state.thermoWords.isEmpty {
                ThermoBar(state: state, engine: engine)
            }
        }
            .animation(.easeOut(duration: 0.2), value: state.notice?.id)
            .animation(.easeOut(duration: 0.2), value: state.nudge?.id)
            .frame(maxWidth: wide ? 1100 : 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, wide ? Space.xl : 16)
            .padding(.top, Space.xs)
            .padding(.bottom, Space.md)
    }

    @ViewBuilder
    private var palco: some View {
        if current == nil { startPanel }
        palcoTools(columns: false)
        if state.listening || !state.segments.isEmpty {
            section("Room") { statsStrip }
        }
        if state.listening || !state.live.isEmpty || !state.segments.isEmpty { captions }
        if let s = current {
            answerCard(s)
                .id(s.id)
                .transition(.opacity)
            if s.kind.isEmpty { world(s) }
        }
        modePicker
        if state.suggestions.count > 1 { history }
    }

    @ViewBuilder
    private var palcoWide: some View {
        HStack(alignment: .top, spacing: Space.lg) {
            VStack(alignment: .leading, spacing: Space.lg) {
                if current == nil { startPanel }
                palcoTools(columns: true)
                if let s = current {
                    answerCard(s)
                        .id(s.id)
                        .transition(.opacity)
                    if s.kind.isEmpty { world(s) }
                }
                if state.listening || !state.live.isEmpty || !state.segments.isEmpty { captions }
                if state.suggestions.count > 1 { history }
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: Space.lg) {
                if state.listening || !state.segments.isEmpty {
                    section("Room") { statsStrip }
                }
                modePicker
            }
            .frame(width: 320)
        }
    }

    // MARK: avvisi e coach dal vivo (idee da Call.md)

    private func noticeCard(_ n: LiveNotice) -> some View {
        HStack(alignment: .center, spacing: Space.md) {
            IconTile(icon: n.icon, tint: Theme.accent, fill: Theme.accentSoft, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(n.title).font(Theme.display(14)).tracking(Theme.tight(14)).foregroundStyle(Theme.ink)
                Text(n.text).font(Theme.font(11)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Space.sm)
            if let second = n.secondary {
                Button(second) { engine.noticeAction(n, primary: false) }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
            }
            Button(n.primary) { engine.noticeAction(n, primary: true) }
                .buttonStyle(PillStyle(kind: .primary, compact: true))
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(Radius.xl, fill: Theme.card)
    }

    private func nudgeStrip(_ n: Nudge) -> some View {
        HStack(alignment: .center, spacing: Space.sm) {
            Image(systemName: n.resolved ? "checkmark.circle.fill" : n.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(n.resolved ? Theme.success : Theme.orange)
                .frame(width: 22)
            Text(n.resolved ? "Done. \(n.message)" : n.message)
                .font(Theme.font(12, .medium))
                .foregroundStyle(n.resolved ? Theme.muted : Theme.ink)
                .strikethrough(n.resolved, color: Theme.muted)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.sm)
            if n.kind == .unanswered, !n.resolved, let q = n.question {
                Button { engine.quick(.risposta, focus: q) } label: {
                    Label("Answer", systemImage: "arrowshape.turn.up.left")
                }
                .buttonStyle(PillStyle(kind: .secondary, compact: true))
            }
            Button { engine.dismissNudge() } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(PressStyle())
            .help("Dismiss the tip")
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(Radius.lg, fill: Theme.paleOrange)
    }

    // MARK: Palco: le tre aree di lavoro

    /// Rispondi alle domande, spunti di conversazione, verifica le fonti.
    /// In colonne nella finestra larga, una sotto l'altra negli spazi stretti.
    @ViewBuilder
    private func palcoTools(columns: Bool) -> some View {
        if columns {
            HStack(alignment: .top, spacing: Space.md) {
                questionsArea
                spuntiArea
                sourcesArea
            }
            .fixedSize(horizontal: false, vertical: true)   // tre colonne alte uguali
        } else {
            VStack(alignment: .leading, spacing: Space.md) {
                questionsArea
                spuntiArea
                sourcesArea
            }
        }
    }

    private func toolArea<C: View>(_ title: String, icon: String, tint: Color, pale: Color, hint: String,
                                   action: String, actionIcon: String, run: @escaping () -> Void,
                                   @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(alignment: .top, spacing: Space.sm) {
                IconTile(icon: icon, tint: tint, fill: pale, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.display(15)).tracking(Theme.tight(15)).foregroundStyle(Theme.ink)
                    Text(hint).font(Theme.font(11)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            content()
            Spacer(minLength: 0)
            Button(action: run) { Label(action, systemImage: actionIcon) }
                .buttonStyle(PillStyle(kind: .secondary, compact: true))
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .panel(Radius.xxl)
    }

    /// Le domande si riconoscono dal punto interrogativo o da come comincia la frase.
    private func isQuestion(_ t: String) -> Bool {
        let l = t.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if l.contains("?") { return true }
        let starts = ["come ", "perché", "perche ", "cosa ", "che cosa", "quando ", "quanto", "quanti", "quante",
                      "chi ", "dove ", "qual", "secondo te", "secondo lei", "secondo voi", "mi sai", "ci puoi",
                      "ci può", "puoi ", "può ", "è possibile", "si può", "in che modo"]
        return starts.contains { l.hasPrefix($0) }
    }

    private var recentQuestions: [String] {
        var qs = state.segments.filter { $0.speaker == .others && isQuestion($0.text) }.map(\.text)
        if let p = state.live[.others], !p.isEmpty, isQuestion(p) { qs.append(p) }
        return Array(qs.suffix(3).reversed())
    }

    private var questionsArea: some View {
        let qs = recentQuestions
        return toolArea("Answer questions", icon: "questionmark.bubble", tint: Theme.blue, pale: Theme.paleBlue,
                        hint: "Other people's questions, as soon as they ask. Tap the arrow for a ready answer.",
                        action: "Answer the last one", actionIcon: "arrowshape.turn.up.left",
                        run: { engine.quick(.risposta) }) {
            if qs.isEmpty {
                emptyLine(state.listening ? "No questions yet." : "Questions show up here while listening.")
            } else {
                VStack(alignment: .leading, spacing: Space.sm) {
                    ForEach(qs, id: \.self) { q in
                        HStack(alignment: .top, spacing: Space.sm) {
                            Text("“\(q)”").font(Theme.font(12)).foregroundStyle(Theme.ink)
                                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Button { engine.quick(.risposta, focus: q) } label: {
                                Image(systemName: "arrowshape.turn.up.left")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Theme.accent)
                                    .frame(width: 26, height: 26)
                                    .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Theme.accentSoft))
                            }
                            .buttonStyle(PressStyle())
                            .help("Ready answer to this question")
                        }
                    }
                }
            }
        }
    }

    private var spuntiArea: some View {
        let last = state.suggestions.first(where: { $0.kind == "Openers" })
        return toolArea("Conversation openers", icon: "bubble.left.and.bubble.right", tint: Theme.orange, pale: Theme.paleOrange,
                        hint: "Three openers to restart the discussion, drawn from what is being said.",
                        action: last == nil ? "Give me three openers" : "Three more openers", actionIcon: "sparkles",
                        run: { engine.spunti() }) {
            if let s = last {
                if s.answer.isEmpty && !s.answerDone {
                    ThinkingDots(label: "Finding openers…")
                } else if let e = s.error, s.answer.isEmpty {
                    Label(e, systemImage: "exclamationmark.circle.fill")
                        .font(Theme.font(12, .medium)).foregroundStyle(Theme.error)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    let lines = s.answer.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }.prefix(3)
                    VStack(alignment: .leading, spacing: Space.sm) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            HStack(alignment: .top, spacing: Space.sm) {
                                Circle().fill(Theme.orange).frame(width: 6, height: 6).padding(.top, 6)
                                Text(line).font(Theme.font(12)).foregroundStyle(Theme.ink)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            } else {
                emptyLine(state.listening ? "Press the button when the conversation slows down." : "They work best after a few minutes of listening.")
            }
        }
    }

    private var sourcesArea: some View {
        let checks = Array(state.numberChecks.prefix(3))
        return toolArea("Check sources", icon: "checkmark.seal", tint: Theme.teal, pale: Theme.paleTeal,
                        hint: "Figures, names and quotes said in the session, checked on the web with a source.",
                        action: "Check the last sentence", actionIcon: "magnifyingglass",
                        run: { engine.bench.checkLast() }) {
            if checks.isEmpty {
                emptyLine("Quoted numbers are checked automatically. For anything else, press the button while it is being discussed.")
            } else {
                VStack(alignment: .leading, spacing: Space.sm) {
                    ForEach(checks) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(c.claim).font(Theme.font(12)).foregroundStyle(Theme.ink)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: Space.sm) {
                                if !c.done {
                                    ThinkingDots(label: "Checking…")
                                } else if c.error != nil && c.status.isEmpty {
                                    Tag(text: "not checked", icon: "questionmark.circle", tint: Theme.warning)
                                } else {
                                    let low = c.status.lowercased()
                                    let ok = (low.contains("confirm") || low.contains("confermat")) && !low.contains("wrong")
                                    let wrong = low.contains("wrong") || low.contains("differ") || low.contains("sbagliat")
                                    Tag(text: c.status.isEmpty ? "checked" : low,
                                        icon: ok ? "checkmark.seal.fill" : (wrong ? "xmark.seal.fill" : "questionmark.circle"),
                                        tint: ok ? Theme.success : (wrong ? Theme.error : Theme.warning))
                                }
                                if let url = URL(string: c.source), url.scheme?.hasPrefix("http") == true {
                                    Link(url.host ?? c.source, destination: url)
                                        .font(Theme.font(11, .medium)).foregroundStyle(Theme.link).lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Pannello d'apertura: cosa fare adesso, con l'azione principale in nero.
    private var startPanel: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(spacing: Space.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.listening ? "Listening" : "Ready for the session")
                        .font(Theme.display(16)).tracking(Theme.tight(16)).foregroundStyle(Theme.ink)
                    Text(state.listening
                         ? "Waiting for the first question. You can ask for a line whenever you like."
                         : "Start listening when the call begins. It works with the call in the foreground too.")
                        .font(Theme.font(12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: Space.sm) {
                Button {
                    if state.listening { engine.analyze() } else { engine.toggleListening() }
                } label: {
                    Label(state.listening ? "Line now" : "Listen",
                          systemImage: state.listening ? "sparkles" : "mic.fill")
                }
                .buttonStyle(PillStyle(kind: .primary, compact: true))
                Text(state.listening ? "⌃⌥Space" : "⌃⌥L")
                    .font(Theme.mono(12))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 8).frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Theme.chip))
                Spacer()
            }
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(Radius.xxl)
    }

    // tre numeri in un'unica striscia, con divisori sottili
    private var statsStrip: some View {
        let m = state.radar
        let last = m.minutesSinceOthers.map { $0 < 1 ? "ora" : "\(Int($0)) min" } ?? "-"
        return HStack(spacing: 0) {
            stat("\(m.othersShare)%", "they talk", Theme.blue)
            Rectangle().fill(Theme.hairline).frame(width: 1)
            stat("\(m.questions)", "domande", Theme.purple)
            Rectangle().fill(Theme.hairline).frame(width: 1)
            stat(last, "last voice", Theme.orange)
        }
        .fixedSize(horizontal: false, vertical: true)
        .panel()
    }

    private func stat(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: 6) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(label.uppercased()).font(Theme.mono(10)).tracking(0.4).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Text(value).font(Theme.display(22)).tracking(Theme.tight(22)).foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: palco dal vivo: trascrizione al centro, richieste rapide, risposte sotto

    /// Dall'avvio dell'ascolto fino a "Clear the stage" il Palco mostra la trascrizione dal vivo.
    private var liveMode: Bool { state.listening || !state.segments.isEmpty }

    private struct FeedItem: Identifiable {
        let id: String
        let speaker: Speaker
        let text: String
        let live: Bool
    }

    private var feed: [FeedItem] {
        var items = state.segments.suffix(80).map {
            FeedItem(id: $0.id.uuidString, speaker: $0.speaker, text: $0.text, live: false)
        }
        for sp in [Speaker.me, Speaker.others] {
            if let p = state.live[sp], !p.isEmpty {
                items.append(FeedItem(id: "live-\(sp.rawValue)", speaker: sp, text: p, live: true))
            }
        }
        return items
    }

    /// cambia a ogni parola nuova: serve a scorrere in fondo da solo
    private var feedSignature: String {
        "\(state.segments.count)-\(state.live[.others]?.count ?? 0)-\(state.live[.me]?.count ?? 0)"
    }

    @ViewBuilder
    private func liveStage(wide: Bool) -> some View {
        if wide {
            HStack(alignment: .top, spacing: Space.lg) {
                VStack(spacing: Space.md) {
                    transcriptPanel.frame(maxHeight: .infinity)
                    quickBar
                }
                .frame(maxWidth: .infinity)
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.lg) {
                        liveResults
                        palcoTools(columns: false)
                        section("Room") { statsStrip }
                        modePicker
                    }
                    .padding(.bottom, Space.lg)
                }
                .frame(width: 380)
            }
            .padding(.horizontal, Space.xl)
            .padding(.top, Space.xs)
            .padding(.bottom, Space.md)
        } else {
            GeometryReader { g in
                VStack(spacing: Space.md) {
                    transcriptPanel
                        .frame(maxHeight: max(170, g.size.height * 0.42))
                    quickBar
                    ScrollView {
                        VStack(alignment: .leading, spacing: Space.lg) {
                            if current != nil { liveResults }
                            palcoTools(columns: false)
                        }
                        .padding(.trailing, 4)
                        .padding(.bottom, Space.md)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, Space.xs)
            .padding(.bottom, Space.sm)
        }
    }

    @ViewBuilder
    private var liveResults: some View {
        if let s = current {
            answerCard(s)
                .id(s.id)
                .transition(.opacity)
            if s.kind.isEmpty { world(s) }
        } else {
            Ghost("The answer appears when someone asks a question, or when you press Answer, Insight or Quip. You can also touch your ear.") {
                answerCard(Samples.suggestion)
            }
        }
        if state.suggestions.count > 1 { history }
    }

    private var transcriptPanel: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(state.listening ? Theme.recording : Theme.muted.opacity(0.4)).frame(width: 6, height: 6)
                Text(state.listening ? "LIVE TRANSCRIPT" : "TRANSCRIPT")
                    .font(Theme.mono(11)).tracking(0.6).foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                modeMenu
                sourceChip("You", ok: state.micActive && state.buffersMe > 0, active: state.micActive)
                sourceChip("Them", ok: state.systemActive && state.buffersOthers > 0, active: state.systemActive)
            }
            .padding(.horizontal, Space.md)
            .frame(height: 38)
            divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Space.md) {
                        let items = feed
                        if items.isEmpty {
                            HStack(spacing: Space.sm) {
                                if state.listening { ThinkingDots() }
                                Text(state.listening ? "Listening. Words appear here as they are spoken." : "No transcript.")
                                    .font(Theme.font(13)).foregroundStyle(Theme.muted)
                            }
                        }
                        ForEach(items) { item in feedRow(item) }
                        if state.listening && Prefs.captureSystem && !state.systemActive {
                            Button { state.tab = .ascolto } label: {
                                Label("The others' audio is not coming in: fix it", systemImage: "exclamationmark.triangle")
                                    .font(Theme.font(12, .semibold))
                            }
                            .buttonStyle(PressStyle())
                            .foregroundStyle(Theme.orange)
                        }
                        Color.clear.frame(height: 1).id("fondo")
                    }
                    .padding(Space.md)
                }
                .onAppear { proxy.scrollTo("fondo", anchor: .bottom) }
                .onChange(of: feedSignature) { _, _ in
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("fondo", anchor: .bottom) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .panel()
    }

    private func feedRow(_ item: FeedItem) -> some View {
        HStack(alignment: .top, spacing: Space.xs) {
            message(item.speaker, item.text, live: item.live)
            if item.speaker == .others {
                Button { engine.quick(.risposta, focus: item.text) } label: {
                    Image(systemName: "arrowshape.turn.up.left")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 24, height: 24)
                        .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Theme.accentSoft))
                }
                .buttonStyle(PressStyle())
                .help("Answer this sentence")
            }
        }
        .contextMenu {
            ForEach(QuickAction.allCases) { a in
                Button { engine.quick(a, focus: item.text) } label: {
                    Label("\(a.rawValue) on this sentence", systemImage: a.icon)
                }
            }
            Divider()
            Button { engine.copy(item.text, key: "riga-\(item.id)") } label: { Label("Copy", systemImage: "doc.on.doc") }
        }
    }

    /// cambio modalità anche durante l'ascolto
    private var modeMenu: some View {
        Menu {
            ForEach(Mode.allCases) { m in
                Button {
                    modeRaw = m.rawValue
                    if m == .publicSpeaking { state.coachTarget = .others }
                } label: { Label(m.rawValue, systemImage: m.icon) }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: mode.icon).font(.system(size: 9, weight: .semibold))
                Text(mode.rawValue).font(Theme.mono(10)).lineLimit(1)
            }
            .foregroundStyle(Theme.soft)
            .padding(.horizontal, 7).frame(height: 20)
            .background(Capsule().fill(Theme.chip))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Change mode")
    }

    /// Le tre richieste rapide: partono subito, senza aspettare la fine della frase.
    private var quickBar: some View {
        HStack(spacing: Space.sm) {
            ForEach(QuickAction.allCases) { a in
                Button { engine.quick(a) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: a.icon).font(.system(size: 11, weight: .semibold))
                        Text(a.rawValue).font(Theme.font(12, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .foregroundStyle(a == .risposta ? Theme.onPrimary : Theme.accent)
                    .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                        .fill(a == .risposta ? Theme.primary : Theme.accentSoft))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help(a.help)
            }
        }
    }

    // MARK: modalità: chip in fila, descrizione sotto

    private var modePicker: some View {
        section("Session") {
            FlowLayout(spacing: 6) {
                ForEach(Mode.allCases) { m in
                    Button {
                        modeRaw = m.rawValue
                        if m == .publicSpeaking { state.coachTarget = .others }
                    } label: {
                        Text(m.rawValue)
                            .font(Theme.mono(12))
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .foregroundStyle(m == mode ? Theme.onPrimary : Theme.ink)
                            .background(Capsule().fill(m == mode ? Theme.primary : Theme.card))
                            .overlay(Capsule().strokeBorder(m == mode ? Color.clear : Theme.hairline))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressStyle())
                    .help(m.subtitle)
                }
            }
            HStack(alignment: .top, spacing: Space.sm) {
                Image(systemName: mode.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 16)
                    .padding(.top, 2)
                Text(mode.subtitle).font(Theme.font(12)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
    }

    // MARK: trascrizione come messaggi di lavoro

    private struct CaptionLine {
        let speaker: Speaker
        let text: String
        let live: Bool
    }

    private var captionLines: [CaptionLine] {
        var lines = state.segments.suffix(2).map { CaptionLine(speaker: $0.speaker, text: $0.text, live: false) }
        for sp in [Speaker.others, Speaker.me] {
            if let p = state.live[sp], !p.isEmpty { lines.append(CaptionLine(speaker: sp, text: p, live: true)) }
        }
        return Array(lines.suffix(3))
    }

    private func message(_ sp: Speaker, _ text: String, live: Bool, limit: Int? = nil) -> some View {
        let mine = sp == .me
        return HStack(alignment: .top, spacing: 10) {
            Text(mine ? "ME" : "TH")
                .font(Theme.mono(9))
                .foregroundStyle(mine ? Theme.accent : Theme.blue)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                    .fill(mine ? Theme.accentSoft : Theme.paleBlue))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(mine ? "You" : "Them").font(Theme.font(12, .semibold)).foregroundStyle(Theme.ink)
                    if live {
                        Text("live").font(Theme.mono(10)).foregroundStyle(Theme.recording)
                    }
                }
                Text(text)
                    .font(Theme.font(13))
                    .foregroundStyle(live ? Theme.ink : Theme.soft)
                    .lineLimit(limit)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private var captions: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: 6) {
                SectionLabel(text: "Live")
                sourceChip("You", ok: state.micActive && state.buffersMe > 0, active: state.micActive)
                sourceChip("Them", ok: state.systemActive && state.buffersOthers > 0, active: state.systemActive)
            }
            VStack(alignment: .leading, spacing: Space.md) {
                let lines = captionLines
                if lines.isEmpty {
                    Text("The transcript appears here.").font(Theme.font(13)).foregroundStyle(Theme.muted)
                }
                ForEach(0..<lines.count, id: \.self) { i in
                    message(lines[i].speaker, lines[i].text, live: lines[i].live, limit: 3)
                }
                if state.listening && Prefs.captureSystem && !state.systemActive {
                    Button { state.tab = .ascolto } label: {
                        Label("The others' audio is not coming in: fix it", systemImage: "exclamationmark.triangle.fill")
                            .font(Theme.font(12, .semibold))
                    }
                    .buttonStyle(PressStyle())
                    .foregroundStyle(Theme.orange)
                }
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
        }
    }

    private func sourceChip(_ label: String, ok: Bool, active: Bool) -> some View {
        HStack(spacing: 4) {
            Circle().fill(ok ? Theme.success : (active ? Theme.orange : Theme.muted.opacity(0.4)))
                .frame(width: 6, height: 6)
            Text(label).font(Theme.mono(10)).foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 7).frame(height: 20)
        .background(Capsule().fill(Theme.chip))
        .fixedSize()
        .help(ok ? "\(label): sound is coming in" : (active ? "\(label): no sound" : "\(label): off"))
    }

    // MARK: la battuta, nel riquadro dell'AI

    private func answerCard(_ s: Suggestion) -> some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(spacing: Space.sm) {
                Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(s.kind.isEmpty ? "YOUR LINE" : s.kind.uppercased())
                    .font(Theme.mono(11)).tracking(0.6).foregroundStyle(Theme.accent)
                Spacer()
                voteButtons(s)
                CopyButton(state: state, engine: engine, text: s.answer, key: "answer-\(s.id)")
            }
            if !s.trigger.isEmpty {
                Text("“\(s.trigger)”").font(Theme.font(12)).foregroundStyle(Theme.muted).lineLimit(2)
            }
            if s.answer.isEmpty && !s.answerDone {
                ThinkingDots(label: "Finding the right line…")
            } else {
                Text(s.answer.isEmpty ? "Nothing to answer for now." : s.answer)
                    .font(s.hasAnswer ? Theme.display(19) : Theme.font(14))
                    .tracking(s.hasAnswer ? Theme.tight(19) : 0)
                    .foregroundStyle(s.hasAnswer ? Theme.ink : Theme.muted)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let v = s.verification { verification(v) }
            if let e = s.error {
                Label(e, systemImage: "exclamationmark.circle.fill")
                    .font(Theme.font(12, .medium)).foregroundStyle(Theme.error)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(Radius.xxl, fill: Theme.accentSoft)
    }

    @ViewBuilder
    private func verification(_ v: Verification) -> some View {
        if !v.done {
            ThinkingDots(label: "Checking the correction on the web…")
        } else if let e = v.error {
            Tag(text: "check failed: \(e.prefix(60))", icon: "questionmark.circle", tint: Theme.warning)
        } else {
            let lower = v.status.lowercased()
            let ok = lower.contains("confirm") || lower.contains("confermat")
            let wrong = lower.contains("wrong") || lower.contains("sbagliat")
            VStack(alignment: .leading, spacing: Space.xs) {
                Tag(text: v.status.isEmpty ? "checked" : v.status.lowercased(),
                    icon: ok ? "checkmark.seal.fill" : (wrong ? "xmark.seal.fill" : "questionmark.circle"),
                    tint: ok ? Theme.success : (wrong ? Theme.error : Theme.warning))
                if !v.note.isEmpty {
                    Text(v.note).font(Theme.font(12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let url = URL(string: v.source), url.scheme?.hasPrefix("http") == true {
                    Link(url.host ?? v.source, destination: url).font(Theme.font(12, .medium)).foregroundStyle(Theme.link)
                }
            }
        }
    }

    private func voteButtons(_ s: Suggestion) -> some View {
        HStack(spacing: Space.xs) {
            Button { engine.vote(s.id, .up) } label: {
                Image(systemName: s.vote == .up ? "hand.thumbsup.fill" : "hand.thumbsup")
                    .foregroundStyle(s.vote == .up ? Theme.success : Theme.muted)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Theme.card))
            }
            .buttonStyle(PressStyle())
            .help("Useful: I learn what you need")
            Button { engine.vote(s.id, .down) } label: {
                Image(systemName: s.vote == .down ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                    .foregroundStyle(s.vote == .down ? Theme.error : Theme.muted)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Theme.card))
            }
            .buttonStyle(PressStyle())
            .help("Not useful")
        }
        .font(.system(size: 11, weight: .semibold))
    }

    // MARK: nel tuo mondo: un pannello, tre righe

    private func world(_ s: Suggestion) -> some View {
        let waiting = s.spunto.isEmpty && s.opportunita.isEmpty && s.provocazione.isEmpty && !s.bridgeDone
        let rows: [(String, String, Color, Color, String)] = [
            ("Idea", "lightbulb", Theme.orange, Theme.paleOrange, s.spunto),
            ("Opportunity", "arrow.up.right", Theme.blue, Theme.paleBlue, s.opportunita),
            ("Challenge", "bolt", Theme.pink, Theme.palePink, s.provocazione)
        ]
        let trailing: String? = s.sources.isEmpty ? nil : (s.sources.count == 1 ? s.sources[0] : "\(s.sources.count) file")
        return section("In your world", trailing: trailing) {
            if s.bridgeDone && s.spunto.isEmpty && s.opportunita.isEmpty && s.provocazione.isEmpty {
                Text("No ideas needed for this question.").font(Theme.font(13)).foregroundStyle(Theme.muted)
            } else {
                VStack(spacing: 0) {
                    ForEach(0..<rows.count, id: \.self) { i in
                        if i > 0 { divider() }
                        worldRow(rows[i].0, rows[i].1, rows[i].2, rows[i].3, rows[i].4, waiting: waiting, id: s.id)
                    }
                }
                .panel()
            }
        }
    }

    private func worldRow(_ title: String, _ icon: String, _ tint: Color, _ fill: Color, _ text: String,
                          waiting: Bool, id: UUID) -> some View {
        HStack(alignment: .top, spacing: Space.md) {
            IconTile(icon: icon, tint: tint, fill: fill, size: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title.uppercased()).font(Theme.mono(10)).tracking(0.4).foregroundStyle(tint)
                if waiting {
                    ThinkingDots()
                } else {
                    Text(text.isEmpty ? "-" : text)
                        .font(Theme.font(13, .medium))
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(2)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            CopyButton(state: state, engine: engine, text: text, key: "\(title)-\(id)")
        }
        .padding(Space.md)
    }

    private var history: some View {
        section("Earlier lines", trailing: "\(state.suggestions.count - 1)") {
            VStack(spacing: 0) {
                let past = Array(state.suggestions.dropFirst().prefix(6))
                ForEach(0..<past.count, id: \.self) { i in
                    if i > 0 { divider() }
                    VStack(alignment: .leading, spacing: 3) {
                        Text((past[i].kind.isEmpty ? "" : past[i].kind.uppercased() + " · ") + past[i].trigger)
                            .font(Theme.mono(10)).foregroundStyle(Theme.muted).lineLimit(1)
                        Text(past[i].hasAnswer ? past[i].answer : past[i].spunto)
                            .font(Theme.font(13)).foregroundStyle(Theme.ink)
                            .lineLimit(3)
                            .textSelection(.enabled)
                    }
                    .padding(Space.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .panel()
        }
    }

    // MARK: scheda Ascolto

    @ViewBuilder
    private var ascolto: some View {
        pageTitle("Listening", "What I hear", "Audio sources, transcript and how the room is going.")
        section("Sources") {
            HStack(spacing: Space.sm) {
                sourceCard("You", "Microphone", "mic", state.levelMe, state.buffersMe, state.micActive)
                sourceCard("Them", "Mac audio", "speaker.wave.2", state.levelOthers, state.buffersOthers, state.systemActive)
            }
        }
        if state.listening && Prefs.captureSystem && !state.systemActive {
            permissionCard("The others' audio is not coming in",
                           "Screen & System Audio Recording permission is needed. macOS drops it after every new install: remove Sherlock from the list with the minus button, add it again and restart the app.",
                           pane: "Privacy_ScreenCapture")
        }
        if state.listening && Prefs.captureMic && state.micActive && state.buffersMe == 0 {
            permissionCard("The microphone is not coming in", "Check that Sherlock is enabled in the Microphone list.",
                           pane: "Privacy_Microphone")
        }
        section("Transcript", trailing: state.segments.isEmpty ? nil : "\(state.segments.count) sentences") {
            VStack(alignment: .leading, spacing: Space.md) {
                let recent = Array(state.segments.suffix(30))
                if recent.isEmpty && state.live.isEmpty {
                    Ghost(state.listening ? "Listening: sentences appear as they are spoken." : "It scrolls here as soon as you start listening. You is the microphone, Them is the Mac's audio.") {
                        VStack(alignment: .leading, spacing: Space.md) {
                            message(.others, Samples.lineOthers, live: false)
                            message(.me, Samples.lineMe, live: false)
                        }
                    }
                }
                ForEach(recent) { seg in message(seg.speaker, seg.text, live: false) }
                ForEach([Speaker.me, Speaker.others], id: \.self) { sp in
                    if let p = state.live[sp], !p.isEmpty { message(sp, p, live: true) }
                }
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
        }
        sala
    }

    private func sourceCard(_ who: String, _ source: String, _ icon: String, _ level: Double, _ buffers: Int, _ active: Bool) -> some View {
        let ok = active && buffers > 0
        let status = !active ? "spento" : (buffers > 0 ? "arriva" : "no sound")
        return VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.sm) {
                IconTile(icon: icon, tint: who == "You" ? Theme.accent : Theme.blue,
                         fill: who == "You" ? Theme.accentSoft : Theme.paleBlue, size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(who).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                    Text(source).font(Theme.font(11)).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                Circle().fill(ok ? Theme.success : (active ? Theme.orange : Theme.muted.opacity(0.4))).frame(width: 6, height: 6)
                Text(status).font(Theme.mono(10)).foregroundStyle(Theme.muted)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.chip)
                    Capsule().fill(Theme.accent).frame(width: max(3, g.size.width * level))
                }
            }
            .frame(height: 4)
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity)
        .panel()
    }

    private func permissionCard(_ title: String, _ text: String, pane: String) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .font(Theme.font(13, .semibold)).foregroundStyle(Theme.orange)
            Text(text).font(Theme.font(12)).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.sm) {
                Button("Open settings") { engine.openPrivacy(pane) }
                    .buttonStyle(PillStyle(kind: .primary, compact: true))
                Button("Restart the app") { ui.relaunch() }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
            }
            .padding(.top, Space.xs)
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(fill: Theme.paleOrange)
    }

    private var sala: some View {
        section("The room") {
            statsStrip
            let m = state.radar
            if !m.recurring.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(m.recurring.prefix(6), id: \.self) { w in Tag(text: w) }
                }
            }
            if state.radarBusy {
                ThinkingDots(label: "Reading how the session is going…")
            } else if !state.radarLines.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<state.radarLines.count, id: \.self) { i in
                        if i > 0 { divider() }
                        Text(state.radarLines[i]).font(Theme.font(13)).foregroundStyle(Theme.ink)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(Space.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .panel()
            }
            Button { engine.refreshRadar() } label: { Label("Read the room now", systemImage: "sparkles") }
                .buttonStyle(PillStyle(kind: .secondary, compact: true))
        }
    }

    // MARK: scheda Coach

    @ViewBuilder
    private var coach: some View {
        pageTitle("Coach", state.coachTarget == .me ? "How you are speaking" : "How the other person is speaking")
        HStack(spacing: 2) {
            ForEach([Speaker.me, Speaker.others], id: \.self) { sp in
                Button {
                    state.coachTarget = sp
                    engine.refreshCoach()
                } label: {
                    Text(sp == .me ? "Assess me" : "Assess the other person")
                        .font(Theme.font(12, .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .foregroundStyle(state.coachTarget == sp ? Theme.ink : Theme.muted)
                        .background {
                            if state.coachTarget == sp {
                                RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Theme.card)
                                    .shadow(color: Color.black.opacity(0.08), radius: 2, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).fill(Theme.chip))

        let c = state.coach
        section("Measurements", trailing: "last 10 min") {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    stat(c.wordsPerMinute > 0 ? "\(c.wordsPerMinute)" : "-", "parole/min", Theme.blue)
                    Rectangle().fill(Theme.hairline).frame(width: 1)
                    stat("\(c.myShare)%", "talk share", Theme.purple)
                    Rectangle().fill(Theme.hairline).frame(width: 1)
                    stat("\(c.myQuestions)", "domande", Theme.teal)
                }
                .fixedSize(horizontal: false, vertical: true)
                divider()
                HStack(spacing: 0) {
                    stat(c.topFillers.first.map { "\(c.fillers) · \($0)" } ?? "\(c.fillers)", "riempitivi", Theme.orange)
                    Rectangle().fill(Theme.hairline).frame(width: 1)
                    stat(c.longestMonologue >= 60 ? "\(c.longestMonologue / 60) min" : "\(c.longestMonologue) s",
                         "longest monologue", Theme.pink)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .panel()
        }

        section("Coach assessment") {
            VStack(alignment: .leading, spacing: Space.md) {
                if state.coachBusy { ThinkingDots(label: "Assessing…") }
                if state.coachScores.isEmpty && !state.coachBusy {
                    Ghost(mode == .publicSpeaking
                          ? "In Public speaking coach mode it appears on its own every \(Int(Prefs.radarMinutes)) minutes. You can also ask for it now."
                          : "It appears when you press Assess now: a score from 1 to 5 on six aspects, with an example taken from the conversation.") {
                        VStack(alignment: .leading, spacing: Space.md) {
                            ForEach(0..<Samples.scores.count, id: \.self) { i in
                                scoreRow(Samples.scores[i].0, Samples.scores[i].1, Samples.scores[i].2)
                            }
                        }
                    }
                }
                ForEach(state.coachScores) { sc in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(sc.name).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                            Spacer()
                            Text("\(sc.score)/5").font(Theme.mono(11)).foregroundStyle(Theme.muted)
                        }
                        HStack(spacing: 3) {
                            ForEach(1...5, id: \.self) { i in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(i <= sc.score ? scoreTint(sc.score) : Theme.chip)
                                    .frame(height: 5)
                            }
                        }
                        if !sc.note.isEmpty {
                            Text(sc.note).font(Theme.font(12)).foregroundStyle(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                ForEach(state.coachNotes, id: \.self) { n in
                    HStack(alignment: .top, spacing: Space.sm) {
                        Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.accent).padding(.top, 3)
                        Text(n).font(Theme.font(13)).foregroundStyle(Theme.ink)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button { engine.evaluateSpeaker() } label: { Label("Assess now", systemImage: "sparkles") }
                    .buttonStyle(PillStyle(kind: .primary, compact: true))
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
        }

        Text("Measurements are calculated on the Mac. Claude writes the assessment.")
            .font(Theme.font(11)).foregroundStyle(Theme.muted)
    }

    private func scoreTint(_ score: Int) -> Color {
        score >= 4 ? Theme.success : (score == 3 ? Theme.warning : Theme.error)
    }

    // MARK: scheda Briefing

    private func editor(_ text: Binding<String>, minH: CGFloat, maxH: CGFloat) -> some View {
        TextEditor(text: text)
            .font(Theme.font(13))
            .foregroundStyle(Theme.ink)
            .scrollContentBackground(.hidden)
            .frame(minHeight: minH, maxHeight: maxH)
            .padding(Space.sm)
            .panel(Radius.lg, stroke: Theme.border, shadow: false)
    }

    @ViewBuilder
    private var briefing: some View {
        pageTitle("Briefing", "Session context", "I use it in every line.")
        section("Context") {
            editor($sessionNotes, minH: 64, maxH: 120)
            Text("Client, goal, participants, what you want to walk away with.").font(Theme.font(11)).foregroundStyle(Theme.muted)
        }

        section("Client materials", trailing: state.briefingFiles.isEmpty ? nil : "\(state.briefingFiles.count) file") {
            HStack(spacing: Space.md) {
                IconTile(icon: "tray.and.arrow.down", tint: Theme.muted, fill: Theme.chip, size: 28)
                Text("Drop a proposal, slides or notes here")
                    .font(Theme.font(13)).foregroundStyle(Theme.muted)
                Spacer()
                Button("Choose") { engine.pickBriefingFiles() }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
            }
            .padding(Space.md)
            .background(
                RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5]))
                    .foregroundStyle(state.dropTargeted ? Theme.accent : Theme.border)
            )
            .background(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)
                .fill(state.dropTargeted ? Theme.accentSoft : Color.clear))
            .onDrop(of: [UTType.fileURL], isTargeted: $state.dropTargeted) { providers in
                for p in providers {
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        if let url { DispatchQueue.main.async { engine.addBriefingFiles([url]) } }
                    }
                }
                return true
            }
            if !state.briefingFiles.isEmpty {
                VStack(spacing: 0) {
                    ForEach(0..<state.briefingFiles.count, id: \.self) { i in
                        let f = state.briefingFiles[i]
                        if i > 0 { divider() }
                        HStack(spacing: Space.sm) {
                            Image(systemName: "doc.text").foregroundStyle(Theme.muted)
                            Text(f.name).font(Theme.font(13)).foregroundStyle(Theme.ink).lineLimit(1)
                            Spacer()
                            Button { engine.removeBriefingFile(f.id) } label: { Image(systemName: "xmark") }
                                .buttonStyle(PressStyle())
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.horizontal, Space.md)
                        .padding(.vertical, 10)
                    }
                }
                .panel()
            }
        }

        section("Briefing") {
            HStack {
                if state.briefingBusy {
                    ThinkingDots(label: "Preparing the briefing…")
                } else {
                    Button { engine.prepareBriefing() } label: { Label("Prepare the briefing", systemImage: "sparkles") }
                        .buttonStyle(PillStyle(kind: .secondary, compact: true))
                }
                Spacer()
            }
            editor($state.briefing, minH: 110, maxH: 220)
        }

        section("Your library") {
            HStack(spacing: Space.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(state.archiveFiles) file").font(Theme.display(20)).tracking(Theme.tight(20)).foregroundStyle(Theme.ink)
                    Text("\(state.archiveChunks) excerpts ready to cite").font(Theme.font(12)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("Re-read") { engine.reindexArchive() }.buttonStyle(PillStyle(kind: .tertiary, compact: true))
                Button("Open") { engine.openArchive() }.buttonStyle(PillStyle(kind: .tertiary, compact: true))
            }
            .padding(Space.md)
            .panel()
        }
    }

    // MARK: scheda Formazione

    private func energyTint(_ e: Energy) -> Color {
        guard e.ready else { return Theme.muted }
        return e.score >= 65 ? Theme.success : (e.score >= 40 ? Theme.warning : Theme.error)
    }

    private func itemList(_ items: [TrainingItem], tint: Color, icon: String, fill: Color) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<items.count, id: \.self) { i in
                if i > 0 { divider() }
                HStack(alignment: .top, spacing: Space.md) {
                    IconTile(icon: icon, tint: tint, fill: fill, size: 26)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(items[i].title).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                        Text(items[i].body).font(Theme.font(13)).foregroundStyle(Theme.soft)
                            .lineSpacing(2)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    CopyButton(state: state, engine: engine, text: items[i].title + ": " + items[i].body, key: "item-\(items[i].id)")
                }
                .padding(Space.md)
            }
        }
        .panel()
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text).font(Theme.font(12)).foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var formazioneTab: some View {
        pageTitle("Training", "In the room", Prefs.isTrainingMode
                  ? "Energy, change of pace, deep dives, connections and content."
                  : "The automatic features run in Training, Workshop and Keynote modes. You are now in \(mode.rawValue): you can use the buttons.")

        let e = state.energy
        section("Room energy", trailing: e.ready ? e.label.lowercased() : nil) {
            if e.ready {
                energyPanel(e)
            } else {
                Ghost(state.listening
                      ? "I measure after the first 4 minutes of listening, over the last 5 minutes."
                      : "It appears while listening: questions from the room, silences, length of contributions, talk share.") {
                    energyPanel(Samples.energy)
                }
            }
        }

        section("Change of pace", trailing: Prefs.autoPace ? "automatic below 40" : nil) {
            if state.paceBusy { ThinkingDots(label: "Looking for the right activity in the catalogue…") }
            if let p = state.pace {
                paceCard(p)
            } else if !state.paceBusy {
                Ghost("It appears on its own when energy drops below 40, at most every 8 minutes, with a discreet sound. Or press Suggest now.") {
                    paceCard(Samples.pace)
                }
            }
            HStack(spacing: Space.sm) {
                Button { engine.bench.suggestPace() } label: { Label("Suggest now", systemImage: "sparkles") }
                    .buttonStyle(PillStyle(kind: .secondary, compact: true))
                Spacer()
            }
        }

        section("Deep dives", trailing: state.trainingUpdated.map { "upd. " + $0.formatted(date: .omitted, time: .shortened) }) {
            if state.trainingBusy { ThinkingDots(label: "Reading the last 15 minutes…") }
            if state.deepDives.isEmpty && !state.trainingBusy {
                Ghost("They appear after a few minutes of listening and update on their own every 6 minutes.") {
                    itemList(Samples.deep, tint: Theme.blue, icon: "magnifyingglass", fill: Theme.paleBlue)
                }
            } else if !state.deepDives.isEmpty {
                itemList(state.deepDives, tint: Theme.blue, icon: "magnifyingglass", fill: Theme.paleBlue)
            }
        }

        section("Connections") {
            if !state.links.isEmpty {
                itemList(state.links, tint: Theme.teal, icon: "link", fill: Theme.paleTeal)
            } else if !state.trainingBusy {
                Ghost("Catalogue modules, past sessions and library files, alongside the deep dives. Works best with the catalogue linked.") {
                    itemList(Samples.links, tint: Theme.teal, icon: "link", fill: Theme.paleTeal)
                }
            }
            HStack(spacing: Space.sm) {
                Image(systemName: "square.stack.3d.up").font(.system(size: 11)).foregroundStyle(Theme.muted)
                Text(state.catalogInfo.isEmpty ? "Module catalogue: " + (Prefs.catalogSource.isEmpty ? "not linked" : "to read") : state.catalogInfo)
                    .font(Theme.font(12)).foregroundStyle(Theme.muted).lineLimit(2)
                Spacer()
                Button("Link") { engine.bench.pickCatalog() }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
            }
            Button { engine.bench.refreshTraining() } label: { Label("Refresh deep dives and connections", systemImage: "sparkles") }
                .buttonStyle(PillStyle(kind: .secondary, compact: true))
                .disabled(state.trainingBusy || state.segments.isEmpty)
        }

        section("Content ideas") {
            if state.contentBusy { ThinkingDots(label: "Finding the best sentences…") }
            if state.contentIdeas.isEmpty && !state.contentBusy {
                Ghost("They appear on their own when you stop listening, or press Extract the best sentences.") {
                    contentList(Samples.content)
                }
            }
            if !state.contentIdeas.isEmpty {
                contentList(state.contentIdeas)
            }
            Button { engine.bench.extractContent() } label: { Label("Extract the best sentences", systemImage: "quote.opening") }
                .buttonStyle(PillStyle(kind: .secondary, compact: true))
                .disabled(state.contentBusy || state.segments.isEmpty)
        }
    }

    // MARK: pezzi riusati dagli esempi sfumati

    private func energyPanel(_ e: Energy) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Text("\(e.score)").font(Theme.display(28)).tracking(Theme.tight(28)).foregroundStyle(Theme.ink)
                Text("out of 100").font(Theme.mono(11)).foregroundStyle(Theme.muted)
                Spacer()
                Text(e.label).font(Theme.font(12, .semibold)).foregroundStyle(energyTint(e))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.chip)
                    Capsule().fill(energyTint(e)).frame(width: max(4, g.size.width * CGFloat(e.score) / 100))
                }
            }
            .frame(height: 5)
            FlowLayout(spacing: 6) { ForEach(e.signals, id: \.self) { Tag(text: $0) } }
        }
        .padding(Space.md)
        .panel()
    }

    private func paceCard(_ p: PaceIdea) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.sm) {
                Image(systemName: "bolt").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(p.auto ? "SUGGESTED AUTOMATICALLY: ENERGY DROPPING" : "CHANGE OF PACE")
                    .font(Theme.mono(11)).tracking(0.6).foregroundStyle(Theme.accent)
                Spacer()
                CopyButton(state: state, engine: engine, text: "\(p.title)\n\(p.how)", key: "pace")
            }
            if let err = p.error {
                Label(err, systemImage: "exclamationmark.circle").font(Theme.font(12)).foregroundStyle(Theme.error)
            } else {
                Text(p.title).font(Theme.display(18)).tracking(Theme.tight(18)).foregroundStyle(Theme.ink)
                if !p.why.isEmpty { Text(p.why).font(Theme.font(12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true) }
                Text(p.how).font(Theme.font(14, .medium)).foregroundStyle(Theme.ink).lineSpacing(2)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if !p.module.isEmpty { Tag(text: p.module, icon: "square.stack.3d.up", tint: Theme.accent) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(Radius.xxl, fill: Theme.accentSoft)
    }

    private func contentList(_ ideas: [ContentIdea]) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<ideas.count, id: \.self) { i in
                let c = ideas[i]
                if i > 0 { divider() }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top) {
                        Text("“\(c.quote)”").font(Theme.display(15, .semibold)).tracking(Theme.tight(15))
                            .foregroundStyle(Theme.ink).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Space.sm)
                        CopyButton(state: state, engine: engine, text: "“\(c.quote)”\n\(c.idea)", key: "content-\(c.id)")
                    }
                    Text(c.idea).font(Theme.font(12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    Tag(text: c.channel, icon: c.channel.lowercased().contains("news") ? "envelope" : "text.bubble",
                        tint: c.channel.lowercased().contains("news") ? Theme.orange : Theme.blue)
                }
                .padding(Space.md)
            }
        }
        .panel()
    }

    private func clientCardView(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.isEmpty {
                    Color.clear.frame(height: 2)
                } else if t == t.uppercased() && t.count > 3 && t.rangeOfCharacter(from: .letters) != nil {
                    Text(t).font(Theme.mono(11)).tracking(0.6).foregroundStyle(Theme.accent).padding(.top, 4)
                } else {
                    Text(t).font(Theme.font(13)).foregroundStyle(Theme.ink)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
    }

    private var ghostCommitments: some View {
        VStack(spacing: 0) {
            ForEach(0..<Samples.commitments.count, id: \.self) { i in
                let c = Samples.commitments[i]
                if i > 0 { divider() }
                HStack(alignment: .top, spacing: Space.sm) {
                    Image(systemName: "square").font(.system(size: 14)).foregroundStyle(Theme.muted).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.what).font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
                        Text("\(c.who) · \(c.when)").font(Theme.mono(11)).foregroundStyle(Theme.accent)
                    }
                    Spacer(minLength: 0)
                }
                .padding(Space.md)
            }
        }
        .panel()
    }

    private func numbersList(_ checks: [NumberCheck]) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<checks.count, id: \.self) { i in
                let c = checks[i]
                if i > 0 { divider() }
                HStack(alignment: .top, spacing: Space.md) {
                    if c.done {
                        Image(systemName: numberIcon(c)).font(.system(size: 14)).foregroundStyle(numberTint(c)).frame(width: 18)
                    } else {
                        ThinkingDots().frame(width: 26)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.fact.isEmpty ? c.claim : c.fact)
                            .font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
                            .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        if c.done {
                            Text((c.status.isEmpty ? "" : c.status.uppercased() + " · ") + (c.error ?? c.note))
                                .font(Theme.font(12)).foregroundStyle(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                            if let url = URL(string: c.source), url.scheme?.hasPrefix("http") == true {
                                Link(url.host ?? c.source, destination: url).font(Theme.font(12, .medium)).foregroundStyle(Theme.link)
                            }
                        } else {
                            Text("checking on the web…").font(Theme.mono(10)).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(Space.md)
            }
        }
        .panel()
    }

    private func mailPreview(_ subject: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.sm) {
                Text("SUBJECT").font(Theme.mono(10)).foregroundStyle(Theme.muted)
                Text(subject).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
            }
            .padding(Space.md)
            divider()
            Text(body).font(Theme.font(13)).foregroundStyle(Theme.ink)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Space.md)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(Radius.lg, stroke: Theme.border, shadow: false)
    }

    private func scoreRow(_ name: String, _ score: Int, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Text("\(score)/5").font(Theme.mono(11)).foregroundStyle(Theme.muted)
            }
            HStack(spacing: 3) {
                ForEach(1...5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i <= score ? scoreTint(score) : Theme.chip)
                        .frame(height: 5)
                }
            }
            if !note.isEmpty {
                Text(note).font(Theme.font(12)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Dati finti per gli esempi sfumati delle schede vuote.
    private enum Samples {
        static var suggestion: Suggestion {
            var s = Suggestion(trigger: "How do I get my team to use AI without scaring them?")
            s.kind = "Answer"
            s.answer = "I wouldn't start from the tool. Pick together the task that weighs on you most and try it with AI for a week."
            s.answerDone = true
            s.bridgeDone = true
            return s
        }
        static let lineOthers = "We tried Copilot, but after two weeks nobody was using it any more."
        static let lineMe = "That happens a lot: usually the first concrete use case is missing."
        static let scores: [(String, Int, String)] = [
            ("Clarity", 4, "Concrete examples, short sentences."),
            ("Pace", 3, "Speeds up when getting into technical details."),
            ("Engagement", 2, "Few questions to the room in the last 10 minutes.")
        ]
        static let energy = Energy(score: 34, label: "Low",
                                   signals: ["no questions from the room", "the room has been silent for 4 minutes", "you are doing almost all the talking (93%)"],
                                   ready: true)
        static let pace = PaceIdea(title: "Boring-task hunt", why: "The room has been listening for 15 minutes without speaking.",
                                   how: "Pairs, 5 minutes: write down the task that eats the most of your week. Then we try it together with AI.",
                                   module: "M19 · Prompting for processes", auto: true)
        static let deep = [
            TrainingItem(title: "Fear of getting it wrong", body: "Ask: what happens today when a colleague gets a prompt wrong? Bring the case of the team that keeps a log of useful mistakes."),
            TrainingItem(title: "Confidential data", body: "Ask which data they would never use. Show the difference between the business and the free versions.")
        ]
        static let links = [
            TrainingItem(title: "M12 · AI usage policy", body: "Tie it to the question about confidential data: the checklist is ready."),
            TrainingItem(title: "Session on 8 October · same client", body: "Bring back the sales email exercise that worked well.")
        ]
        static let content = [
            ContentIdea(quote: "AI doesn't replace people who ask good questions: it makes them faster.", idea: "Post on asking good questions as a skill", channel: "Post"),
            ContentIdea(quote: "The first prompt is always a draft.", idea: "Opening for the newsletter on iteration", channel: "Newsletter")
        ]
        static let client = """
        LAST TIME
        8 October: you agreed on the three processes to map and the date of the second day.
        STILL OPEN
        Who signs off the AI usage policy.
        COMMITMENTS TO CHECK
        Me: send the use-case checklist.
        TO SAY WHEN YOU OPEN
        Did we manage to clarify who signs the policy?
        """
        static let commitments = [
            Commitment(who: "Me", what: "Send the day's slides", when: "by Friday"),
            Commitment(who: "Julia", what: "Share the list of processes to map", when: "next week")
        ]
        static var checks: [NumberCheck] {
            var c = NumberCheck(claim: "70% of AI projects fail", speaker: .others)
            c.fact = "70% of AI projects fail"
            c.status = "different"
            c.note = "The 70% is an estimate about transformation programmes, not AI projects."
            c.done = true
            return [c]
        }
        static let mailSubject = "Slides and next steps"
        static let mailBody = "Hi Julia,\nthanks for today.\nI'll send you the slides by Friday.\nYou'll share the list of processes to map by next week.\nTalk on Thursday at 10."
    }

    // MARK: scheda Registro

    private func commitBinding(_ id: UUID, _ kp: WritableKeyPath<Commitment, String>) -> Binding<String> {
        Binding(
            get: { state.commitments.first(where: { $0.id == id })?[keyPath: kp] ?? "" },
            set: { v in
                if let i = state.commitments.firstIndex(where: { $0.id == id }) { state.commitments[i][keyPath: kp] = v }
            })
    }

    private func numberTint(_ c: NumberCheck) -> Color {
        let s = c.status.lowercased()
        if c.error != nil { return Theme.muted }
        if s.contains("confirm") || s.contains("conferm") { return Theme.success }
        if s.contains("differ") || s.contains("divers") { return Theme.error }
        return Theme.warning
    }

    private func numberIcon(_ c: NumberCheck) -> String {
        let s = c.status.lowercased()
        if c.error != nil { return "minus.circle" }
        if s.contains("confirm") || s.contains("conferm") { return "checkmark.seal" }
        if s.contains("differ") || s.contains("divers") { return "xmark.seal" }
        return "questionmark.circle"
    }

    @ViewBuilder
    private var registroTab: some View {
        pageTitle("Log", "Commitments, facts and client", "What is left after the call: who does what, the checked numbers, the ready email.")

        section("Client card") {
            HStack(spacing: Space.sm) {
                HStack(spacing: Space.sm) {
                    Image(systemName: "person.crop.square").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    TextField("Client or company name", text: $state.clientName)
                        .textFieldStyle(.plain).font(Theme.font(13)).foregroundStyle(Theme.ink)
                        .onSubmit { engine.bench.prepareClientCard() }
                }
                .padding(.horizontal, Space.md).frame(height: 36)
                .panel(Radius.lg, stroke: Theme.border, shadow: false)
                Button("Prepare") { engine.bench.prepareClientCard() }
                    .buttonStyle(PillStyle(kind: .primary, compact: true))
                    .disabled(state.clientBusy || state.clientName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if state.clientBusy { ThinkingDots(label: "Re-reading saved sessions…") }
            if !state.clientCard.isEmpty {
                clientCardView(state.clientCard)
            } else if !state.clientBusy {
                Ghost("Type the name and press Prepare before the call. I re-read the saved sessions with that name. The name is also added to today's session.") {
                    clientCardView(Samples.client)
                }
            }
        }

        section("Commitments", trailing: state.commitments.isEmpty ? nil : "\(state.commitments.filter { !$0.done }.count) open") {
            if state.commitments.isEmpty {
                Ghost(state.listening ? "Listening for promises: they appear here about every minute." : "While listening I collect everyone's promises, about every minute. Then you tick them off or fix them.") {
                    ghostCommitments
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(0..<state.commitments.count, id: \.self) { i in
                        let c = state.commitments[i]
                        if i > 0 { divider() }
                        HStack(alignment: .top, spacing: Space.sm) {
                            Button {
                                if let j = state.commitments.firstIndex(where: { $0.id == c.id }) { state.commitments[j].done.toggle() }
                            } label: {
                                Image(systemName: c.done ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 14))
                                    .foregroundStyle(c.done ? Theme.success : Theme.muted)
                            }
                            .buttonStyle(PressStyle())
                            .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 3) {
                                TextField("What", text: commitBinding(c.id, \.what))
                                    .textFieldStyle(.plain).font(Theme.font(13, .medium))
                                    .foregroundStyle(c.done ? Theme.muted : Theme.ink)
                                    .strikethrough(c.done)
                                HStack(spacing: 6) {
                                    TextField("Who", text: commitBinding(c.id, \.who))
                                        .textFieldStyle(.plain).font(Theme.mono(11)).foregroundStyle(Theme.accent)
                                        .frame(maxWidth: 110)
                                    Text("·").foregroundStyle(Theme.muted)
                                    TextField("When", text: commitBinding(c.id, \.when))
                                        .textFieldStyle(.plain).font(Theme.mono(11)).foregroundStyle(Theme.muted)
                                }
                            }
                            Button { state.commitments.removeAll { $0.id == c.id } } label: { Image(systemName: "xmark") }
                                .buttonStyle(PressStyle())
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Theme.muted)
                                .padding(.top, 3)
                        }
                        .padding(Space.md)
                    }
                }
                .panel()
            }
            HStack(spacing: Space.sm) {
                Button { engine.bench.extractCommitments() } label: {
                    Label(state.commitBusy ? "Searching…" : "Search now", systemImage: "sparkles")
                }
                .buttonStyle(PillStyle(kind: .secondary, compact: true))
                .disabled(state.commitBusy || state.segments.isEmpty)
                Button { engine.bench.addCommitment() } label: { Label("Add", systemImage: "plus") }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                Spacer()
            }
        }

        section("Quoted figures", trailing: state.numberChecks.isEmpty ? nil : "\(state.numberChecks.count)") {
            HStack(spacing: Space.sm) {
                Image(systemName: "number").font(.system(size: 12)).foregroundStyle(Theme.muted)
                TextField("Check a figure: “70% of AI projects fail”", text: $state.manualClaim)
                    .textFieldStyle(.plain).font(Theme.font(13)).foregroundStyle(Theme.ink)
                    .onSubmit { engine.bench.checkManual() }
            }
            .padding(.horizontal, Space.md).frame(height: 36)
            .panel(Radius.lg, stroke: Theme.border, shadow: false)
            if state.numberChecks.isEmpty {
                Ghost("When someone quotes a percentage, a “one in three” or “according to a study”, I quietly check it on the web.") {
                    numbersList(Samples.checks)
                }
            } else {
                numbersList(state.numberChecks)
            }
        }

        section("Follow-up email") {
            HStack(spacing: Space.sm) {
                HStack(spacing: Space.sm) {
                    Image(systemName: "envelope").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    TextField("To: name or email (optional)", text: $state.followUpTo)
                        .textFieldStyle(.plain).font(Theme.font(13)).foregroundStyle(Theme.ink)
                }
                .padding(.horizontal, Space.md).frame(height: 36)
                .panel(Radius.lg, stroke: Theme.border, shadow: false)
                Button(state.followUp.isEmpty ? "Write" : "Rewrite") { engine.bench.writeFollowUp() }
                    .buttonStyle(PillStyle(kind: .primary, compact: true))
                    .disabled(state.followUpBusy)
            }
            if state.followUpBusy { ThinkingDots(label: "Writing the email in your style…") }
            if !state.followUp.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Space.sm) {
                        Text("SUBJECT").font(Theme.mono(10)).foregroundStyle(Theme.muted)
                        TextField("Subject", text: $state.followUpSubject)
                            .textFieldStyle(.plain).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                    }
                    .padding(Space.md)
                    divider()
                    TextEditor(text: $state.followUp)
                        .font(Theme.font(13)).foregroundStyle(Theme.ink)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 200, maxHeight: 360)
                        .padding(Space.sm)
                }
                .panel(Radius.lg, stroke: Theme.border, shadow: false)
                HStack(spacing: Space.sm) {
                    Button { engine.bench.openFollowUpInMail() } label: { Label("Open in Mail", systemImage: "envelope") }
                        .buttonStyle(PillStyle(kind: .primary, compact: true))
                    Button {
                        engine.copy("Subject: \(state.followUpSubject)\n\n\(state.followUp)", key: "mail")
                    } label: { Label(state.copiedKey == "mail" ? "Copied" : "Copy", systemImage: "doc.on.doc") }
                        .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                    Spacer()
                }
            } else if !state.followUpBusy {
                Ghost("Press Write at the end of the call: it starts from the commitments and the transcript, with your style and signature. Nothing is sent automatically: you open it in Mail and send it yourself.") {
                    mailPreview(Samples.mailSubject, Samples.mailBody)
                }
            }
        }
    }

    // MARK: scheda Note

    private func useInClient(_ s: NoteService) -> Binding<Bool> {
        switch s {
        case .granola: return $clientUseGranola
        case .otter: return $clientUseOtter
        case .readai: return $clientUseReadai
        }
    }

    private func serviceCard(_ s: NoteService) -> some View {
        let status = state.noteStatus[s.rawValue]
        return VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.sm) {
                IconTile(icon: s.icon, tint: s.canWrite ? Theme.accent : Theme.blue,
                         fill: s.canWrite ? Theme.accentSoft : Theme.paleBlue, size: 28)
                Text(s.rawValue).font(Theme.font(14, .semibold)).foregroundStyle(Theme.ink)
                Tag(text: s.canWrite ? "saves and reads" : "read only", tint: s.canWrite ? Theme.success : Theme.muted)
                Spacer()
                if state.noteBusy == s.rawValue { ThinkingDots() }
            }
            Text(s.canWrite
                 ? "Receives the transcript as a new meeting note. It can also feed past meeting context to the client card."
                 : "Through MCP, \(s.rawValue) only lets me read the meetings recorded with \(s.rawValue): it does not accept transcripts from outside. I use it to enrich the client card.")
                .font(Theme.font(12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            if let status {
                Text(status).font(Theme.font(12, .medium))
                    .foregroundStyle((status.uppercased().hasPrefix("ERROR") || status.uppercased().hasPrefix("ERRORE")) ? Theme.error : Theme.ink)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("CONNECT IT ONCE, IN TERMINAL").font(Theme.mono(10)).foregroundStyle(Theme.muted)
                HStack(spacing: Space.sm) {
                    Text(s.setupCommand).font(Theme.mono(10)).foregroundStyle(Theme.ink)
                        .textSelection(.enabled).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    CopyButton(state: state, engine: engine, text: s.setupCommand, key: "setup-\(s.server)")
                }
                .padding(Space.sm)
                .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Theme.chip))
                Text("Then type claude, then /mcp, choose \(s.server) and Authenticate." + (s == .readai ? " European account: use https://prod-eu-api.read.ai/mcp." : ""))
                    .font(Theme.font(11)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Space.sm) {
                Button("Test") { engine.bench.testService(s) }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                    .disabled(state.noteBusy != nil)
                Toggle("Client card", isOn: useInClient(s))
                    .toggleStyle(.switch).controlSize(.mini).font(Theme.font(12))
                Spacer()
            }
            if s == .granola {
                Toggle("Save to Granola automatically at the end of the session", isOn: $granolaAuto)
                    .toggleStyle(.switch).controlSize(.mini).font(Theme.font(12))
            }
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
    }

    @ViewBuilder
    private var noteTab: some View {
        pageTitle("Notes", "Save the session", "Granola receives the transcript. Otter and Read.ai can only be read through MCP.")

        section("This session", trailing: state.segments.isEmpty ? nil : "\(state.segments.count) sentences") {
            VStack(alignment: .leading, spacing: Space.sm) {
                HStack(spacing: Space.sm) {
                    Button { engine.bench.saveToGranola() } label: { Label("Save to Granola", systemImage: "note.text.badge.plus") }
                        .buttonStyle(PillStyle(kind: .primary, compact: true))
                        .disabled(state.segments.isEmpty || state.noteBusy != nil)
                    Button { engine.bench.exportMarkdown() } label: { Label(".md file", systemImage: "arrow.down.doc") }
                        .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                        .disabled(state.segments.isEmpty)
                    Button { engine.bench.copyTranscript() } label: {
                        Label(state.copiedKey == "transcript" ? "Copied" : "Copy", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                    .disabled(state.segments.isEmpty)
                    Spacer(minLength: 0)
                }
                emptyLine(state.segments.isEmpty
                          ? "There is no transcript yet."
                          : "The .md file goes to Documents/Sherlock, with commitments and transcript. You can import it into Otter, Notion or wherever you like.")
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
        }

        section("Connected services") {
            ForEach(NoteService.allCases) { s in serviceCard(s) }
        }

        Text("Transcripts stay on the Mac until you save them. Before saving them to an outside service, make sure participants have been informed.")
            .font(Theme.font(11)).foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: barra Chiedi

    private var askBar: some View {
        HStack(spacing: Space.sm) {
            HStack(spacing: Space.sm) {
                Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                TextField("Ask something about the conversation", text: $state.askText)
                    .textFieldStyle(.plain)
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.ink)
                    .onSubmit { engine.ask() }
                if !state.askText.isEmpty {
                    Button { engine.ask() } label: {
                        Image(systemName: "arrow.up").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.onPrimary)
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Theme.primary))
                    }
                    .buttonStyle(PressStyle())
                }
            }
            .padding(.leading, Space.md)
            .padding(.trailing, 7)
            .frame(height: 40)
            .panel(Radius.lg, stroke: Theme.border, shadow: false)

            Button { engine.analyze(); state.tab = .palco } label: {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.pink)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).fill(Theme.palePink))
            }
            .buttonStyle(PressStyle())
            .help("Line now (⌃⌥Space)")
        }
        .padding(.horizontal, 16)
        .padding(.top, Space.sm)
        .padding(.bottom, Space.xs)
        .background(Theme.canvas)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    // MARK: barra delle schede, compatta, con il microfono al centro

    private func micButton(size: CGFloat) -> some View {
        Button { engine.toggleListening() } label: {
            Image(systemName: state.listening ? "stop.fill" : "mic.fill")
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(state.listening ? Color.white : Theme.onPrimary)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(state.listening ? Theme.recording : Theme.primary))
                .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(Theme.blue).offset(x: 3, y: 3))
        }
        .buttonStyle(PressStyle())
        .help(state.listening ? "Stop listening (⌃⌥L)" : "Start listening (⌃⌥L)")
    }

    private var tabBar: some View {
        HStack(spacing: Space.xs) {
            tabItem(.palco)
            tabItem(.ascolto)
            tabItem(.formazione)
            tabItem(.registro)
            moreTabs
        }
        .padding(6)
        .mangaPanel(Radius.xxl)
        .padding(.horizontal, 16)
        .padding(.top, Space.sm)
        .padding(.bottom, Space.sm)
        .background(Theme.canvas)
    }

    /// Coach, Briefing e Note stanno sotto "More": la barra resta leggibile anche stretta.
    private var moreTabs: some View {
        let extra: [DrawerTab] = [.briefing, .coach, .espressioni, .note]
        let selected = extra.contains(state.tab)
        return Menu {
            ForEach(DrawerTab.Phase.allCases, id: \.self) { ph in
                let items = extra.filter { $0.phase == ph }
                if !items.isEmpty {
                    Section(ph.rawValue) {
                        ForEach(items) { t in
                            Button { state.tab = t } label: { Label(t.rawValue + " · " + t.hint, systemImage: t.icon) }
                        }
                    }
                }
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: selected ? state.tab.icon : "ellipsis").font(.system(size: 14, weight: .medium))
                Text(selected ? state.tab.rawValue : "More").font(Theme.font(10, selected ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            .foregroundStyle(selected ? Theme.onPrimary : Theme.muted)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                .fill(selected ? Theme.primary : Color.clear))
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(maxWidth: .infinity)
        .help("Briefing, Coach, Expressions, Notes")
    }

    private func tabItem(_ t: DrawerTab) -> some View {
        Button { state.tab = t } label: {
            VStack(spacing: 3) {
                Image(systemName: t.icon).font(.system(size: 14, weight: .medium))
                Text(t.rawValue).font(Theme.font(10, state.tab == t ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            .foregroundStyle(state.tab == t ? Theme.onPrimary : Theme.muted)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                .fill(state.tab == t ? Theme.primary : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}
