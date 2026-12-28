import SwiftUI
import ServiceManagement

/// Stato della finestra Impostazioni (al posto di @State, che sul tuo Mac non compila).
final class SettingsModel: ObservableObject {
    @Published var section: SettingsSection = .generale
    @Published var mode: Mode = Prefs.mode
    @Published var running = false
    @Published var result = ""
    @Published var token = TokenStore.load() ?? ""
    @Published var tokenSaved = false
}

enum SettingsSection: String, CaseIterable, Identifiable {
    // nell'ordine in cui servono: impostare, preparare, ascoltare, chiudere, il resto
    case generale = "General"
    case claude = "Claude"
    case archivio = "Library and briefing"
    case modalita = "Modes"
    case ascolto = "Listening"
    case dopo = "After the session"
    case scorciatoie = "Shortcuts"
    case etica = "Ethics & privacy"
    case funzioni = "All features"
    case info = "About"

    var id: String { rawValue }

    var group: String {
        switch self {
        case .generale, .claude: return "Base"
        case .archivio, .modalita: return "Before"
        case .ascolto: return "During"
        case .dopo: return "After"
        case .scorciatoie, .etica, .funzioni, .info: return "More"
        }
    }

    var icon: String {
        switch self {
        case .generale: return "gearshape"
        case .claude: return "sparkles"
        case .archivio: return "books.vertical"
        case .modalita: return "rectangle.grid.2x2"
        case .ascolto: return "ear"
        case .dopo: return "doc.text.magnifyingglass"
        case .scorciatoie: return "command"
        case .etica: return "checkmark.shield"
        case .funzioni: return "square.grid.3x3"
        case .info: return "info.circle"
        }
    }

    /// Colore della piastrella dell'icona, come nelle Impostazioni di macOS.
    var tile: Color {
        switch self {
        case .generale: return Theme.muted
        case .modalita: return Theme.purple
        case .ascolto: return Theme.blue
        case .claude: return Theme.accent
        case .archivio: return Theme.teal
        case .dopo: return Theme.orange
        case .scorciatoie: return Theme.muted
        case .etica: return Theme.success
        case .funzioni: return Theme.accent
        case .info: return Theme.pink
        }
    }
}

struct SettingsView: View {
    let engine: Engine
    @ObservedObject var state: AppState
    @ObservedObject var model: SettingsModel
    @ObservedObject var check = SelfCheck.shared

    @AppStorage("fastModel") private var fastModel = "haiku"
    @AppStorage("deepModel") private var deepModel = "sonnet"
    @AppStorage("claudePath") private var claudePath = ""
    @AppStorage("fastStart") private var fastStart = true
    @AppStorage("language") private var language = "en-US"
    @AppStorage("captureMic") private var captureMic = true
    @AppStorage("captureSystem") private var captureSystem = true
    @AppStorage("triggerOnMic") private var triggerOnMic = false
    @AppStorage("autoAnalyze") private var autoAnalyze = true
    @AppStorage("liveSuggestions") private var liveSuggestions = true
    @AppStorage("minWords") private var minWords = 40
    @AppStorage("minInterval") private var minInterval = 20
    @AppStorage("sessionNotes") private var sessionNotes = ""
    @AppStorage("radarEnabled") private var radarEnabled = true
    @AppStorage("radarMinutes") private var radarMinutes = 4
    @AppStorage("verifyEnabled") private var verifyEnabled = true
    @AppStorage("postSession") private var postSession = true
    @AppStorage("briefingTools") private var briefingTools = ""
    @AppStorage("archivePath") private var archivePath = ""
    @AppStorage("catalogSource") private var catalogSource = ""
    @AppStorage("autoPace") private var autoPace = true
    @AppStorage("autoTraining") private var autoTraining = true
    @AppStorage("autoCommitments") private var autoCommitments = true
    @AppStorage("autoNumbers") private var autoNumbers = true
    @AppStorage("insightAlerts") private var insightAlerts = true
    @AppStorage("gesturesOn") private var gesturesOn = false
    @AppStorage("cameraTermsAccepted") private var cameraTermsAccepted = false
    @AppStorage("usage.demo") private var usageDemo = false
    @AppStorage("userName") private var userName = ""
    @AppStorage("liveCoach") private var liveCoach = true
    @AppStorage("shareShield") private var shareShield = "avviso"
    @AppStorage("callWatch") private var callWatch = true
    @AppStorage("autoStop") private var autoStop = true
    @AppStorage("consentNotice") private var consentNotice = true
    @AppStorage("mailSignature") private var mailSignature = Prefs.defaultSignature
    @AppStorage("mode") private var activeMode = Mode.formazione.rawValue

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    content
                }
                .padding(.horizontal, 28)
                .padding(.top, 44)
                .padding(.bottom, 28)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.canvas)
        }
        .frame(minWidth: 720, minHeight: 520)
        .tint(Theme.accent)
        .font(Theme.font(13))
    }

    // MARK: barra laterale

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    MangaTitle(size: 18).foregroundStyle(Theme.ink)
                    Text("Settings").font(Theme.font(12)).foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 40)
            .padding(.bottom, 14)

            ForEach(SettingsSection.allCases) { sec in
                if sec == SettingsSection.allCases.first(where: { $0.group == sec.group }) {
                    Text(sec.group.uppercased())
                        .font(Theme.mono(9)).tracking(0.6).foregroundStyle(Theme.muted)
                        .padding(.leading, 10)
                        .padding(.top, sec == .generale ? 0 : 10)
                        .padding(.bottom, 2)
                }
                Button { model.section = sec } label: {
                    HStack(spacing: 10) {
                        Image(systemName: sec.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(model.section == sec ? Theme.onPrimary : sec.tile)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(model.section == sec ? Color.white.opacity(0.15) : Theme.card))
                            .overlay(Circle().strokeBorder(model.section == sec ? Color.clear : Theme.ink, lineWidth: 1.5))
                        Text(sec.rawValue).font(Theme.font(13, model.section == sec ? .bold : .medium))
                            .foregroundStyle(model.section == sec ? Theme.onPrimary : Theme.soft)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .fill(model.section == sec ? Theme.primary : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
            Spacer()
            Signature(stacked: true)
            .padding(10)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .frame(width: 240)
        .background(Theme.card)
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.hairline).frame(width: 1) }
    }

    // MARK: contenuto

    @ViewBuilder
    private var content: some View {
        header(model.section.rawValue, subtitle(model.section))
        switch model.section {
        case .generale: generale
        case .modalita: modalita
        case .ascolto: ascolto
        case .claude: claude
        case .archivio: archivio
        case .dopo: dopo
        case .scorciatoie: scorciatoie
        case .etica: etica
        case .funzioni: FeaturesView()
        case .info: info
        }
    }

    private func subtitle(_ s: SettingsSection) -> String {
        switch s {
        case .generale: return "How Sherlock behaves on your Mac."
        case .modalita: return "Choose the type of session and write your own instructions for each one."
        case .ascolto: return "What to listen to and when to suggest a line."
        case .claude: return "The connection to your subscription through Claude Code."
        case .archivio: return "Your materials and the session context."
        case .dopo: return "Report, profile and rules learned from your ratings."
        case .scorciatoie: return "They work with the call in the foreground too."
        case .etica: return "What the app does, what it does not do, and how to inform participants."
        case .funzioni: return "Everything Sherlock does and everything you can do, area by area."
        case .info: return "Version, diagnostic log and author."
        }
    }

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.display(26)).tracking(Theme.tight(26)).foregroundStyle(Theme.ink)
            Text(subtitle).font(Theme.font(14)).foregroundStyle(Theme.muted)
        }
    }

    // gruppo di righe, come le carte delle impostazioni di macOS
    private func group<Content: View>(_ title: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                SectionLabel(text: title).padding(.leading, 2)
            }
            VStack(alignment: .leading, spacing: 0) { content() }
                .panel()
        }
    }

    private func row<Trailing: View>(_ icon: String, _ title: String, _ detail: String = "",
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 13)).foregroundStyle(Theme.muted).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
                if !detail.isEmpty {
                    Text(detail).font(Theme.font(12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 44) }
    }

    private var loginItemBinding: Binding<Bool> {
        Binding(
            get: { SMAppService.mainApp.status == .enabled },
            set: { on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    Log.write("open at login: \(error.localizedDescription)")
                }
                model.objectWillChange.send()
            })
    }

    // MARK: controllo generale

    private var checkGroup: some View {
        group("Health check") {
            row("stethoscope", "Check every feature", check.summary) {
                Button(check.running ? "Checking…" : (check.items.isEmpty ? "Run" : "Run again")) {
                    check.run(state: state)
                }
                .buttonStyle(PillStyle(kind: .primary, compact: true))
                .disabled(check.running)
            }
            ForEach(check.items) { item in checkRow(item) }
        }
    }

    private func checkRow(_ item: CheckItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                switch item.level {
                case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.success)
                case .warn: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                case .fail: Image(systemName: "xmark.octagon.fill").foregroundStyle(Theme.error)
                case .running: ProgressView().controlSize(.small)
                }
            }
            .font(.system(size: 13))
            .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
                Text(item.detail).font(Theme.font(12)).foregroundStyle(Theme.muted)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if let pane = item.privacyPane, item.level != .ok {
                Button("Open") { engine.openPrivacy(pane) }
                    .buttonStyle(PillStyle(kind: .secondary, compact: true))
            }
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 44) }
    }

    // MARK: sezioni

    private var generale: some View {
        VStack(alignment: .leading, spacing: 20) {
            checkGroup
            group("Preferences") {
                row("eye.slash", "Hidden from screen sharing",
                    "Asks macOS to exclude the panel from recordings. Since macOS 15 this is not guaranteed with every app: always run a test.") {
                    Toggle("", isOn: $state.undetectable).labelsHidden().toggleStyle(.switch)
                }
                row("person.text.rectangle", "Your name",
                    "How Sherlock greets you and how your lines appear in saved notes.") {
                    TextField("e.g. Alex", text: $userName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 170)
                }
                row("wand.and.stars", "Sample data in the profile", "Example numbers in the profile card, to try the app. Turn them off to see your own.") {
                    Toggle("", isOn: $usageDemo).labelsHidden().toggleStyle(.switch)
                }
                row("power", "Open at login", "Sherlock starts on its own when you turn on the Mac.") {
                    Toggle("", isOn: loginItemBinding).labelsHidden().toggleStyle(.switch)
                }
                row("macwindow.on.rectangle", "Window",
                    "Always on top: stays above the call, even in full screen, with no Dock icon. Normal: behaves like any other window, with an icon in the Dock and in Cmd-Tab.") {
                    Picker("", selection: $state.windowMode) {
                        Text("Always on top").tag("sopra")
                        Text("Normal window").tag("normale")
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }
                row("circle.lefthalf.filled", "Appearance") {
                    Picker("", selection: $state.appearance) {
                        Text("Automatic").tag("auto")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }
            }
            group("Language") {
                row("character.bubble", "Transcription language", "Applies from the next time you start listening.") {
                    Picker("", selection: $language) {
                                                Text("Italiano").tag("it-IT")
                        Text("English (US)").tag("en-US")
                        Text("English (UK)").tag("en-GB")
                        Text("Español").tag("es-ES")
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }
            }
        }
    }

    private var modalita: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Mode.allCases) { m in
                        Button { model.mode = m } label: {
                            HStack(spacing: 8) {
                                Image(systemName: m.icon).font(.system(size: 12)).frame(width: 18)
                                Text(m.rawValue).font(Theme.font(13))
                                Spacer()
                                if activeMode == m.rawValue {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                                }
                            }
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(model.mode == m ? Theme.chip : Color.clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .frame(width: 210)

                VStack(alignment: .leading, spacing: 14) {
                    Text(model.mode.rawValue).font(Theme.font(20, .semibold)).tracking(-0.2).foregroundStyle(Theme.ink)
                    Text(model.mode.subtitle).font(Theme.font(14)).foregroundStyle(Theme.muted)
                    Text("Instructions").font(Theme.font(13, .semibold)).foregroundStyle(Theme.muted)
                    TextEditor(text: Binding(
                        get: { Prefs.instructions(for: model.mode) },
                        set: { Prefs.setInstructions($0, for: model.mode); model.objectWillChange.send() }))
                        .font(Theme.font(14))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 140)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.hairline))
                    Text("Example: \"Always answer with an example from the insurance sector\" or \"When they talk about prices, remind me to ask about budget\". Reference materials go in the Briefing tab of the panel.")
                        .font(Theme.font(12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Spacer()
                        if activeMode == model.mode.rawValue {
                            Label("Current mode", systemImage: "checkmark").font(Theme.font(13))
                                .foregroundStyle(Theme.muted)
                        } else {
                            Button { activeMode = model.mode.rawValue } label: {
                                Label("Use this mode", systemImage: "checkmark")
                            }
                            .buttonStyle(PillStyle(kind: .primary, compact: true))
                        }
                    }
                }
            }
        }
    }

    private var ascolto: some View {
        VStack(alignment: .leading, spacing: 20) {
            group("Audio sources") {
                row("mic", "Microphone", "Your voice.") {
                    Toggle("", isOn: $captureMic).labelsHidden().toggleStyle(.switch)
                }
                row("speaker.wave.2", "Mac audio", "Other people's voices in Zoom, Meet or Teams. Needs the Screen & System Audio Recording permission.") {
                    Toggle("", isOn: $captureSystem).labelsHidden().toggleStyle(.switch)
                }
                row("person.3", "In-person room", "Also suggest on what the microphone hears.") {
                    Toggle("", isOn: $triggerOnMic).labelsHidden().toggleStyle(.switch)
                }
            }
            group("Lines") {
                row("bolt", "Real time", "Suggests the line while the other person is still talking, as soon as it recognises a question.") {
                    Toggle("", isOn: $liveSuggestions).labelsHidden().toggleStyle(.switch)
                }
                row("sparkles", "Automatic", "If you turn them off, lines only come with ⌃⌥Space.") {
                    Toggle("", isOn: $autoAnalyze).labelsHidden().toggleStyle(.switch)
                }
                row("text.word.spacing", "Word threshold", "How many words from the others before suggesting a line even without a question.") {
                    Stepper("\(minWords)", value: $minWords, in: 10...200, step: 10).frame(width: 110)
                }
                row("timer", "Minimum interval", "Seconds between lines.") {
                    Stepper("\(minInterval) s", value: $minInterval, in: 5...120, step: 5).frame(width: 110)
                }
                row("checkmark.seal", "Check corrections on the web") {
                    Toggle("", isOn: $verifyEnabled).labelsHidden().toggleStyle(.switch)
                }
            }
            group("During the session") {
                row("figure.mind.and.body", "Live coach",
                    "Short tips while you speak: unanswered questions, monologues, who holds the floor, pace. At most one every two minutes. In a classroom it only flags questions and pace.") {
                    Toggle("", isOn: $liveCoach).labelsHidden().toggleStyle(.switch)
                }
                row("rectangle.on.rectangle", "When you share your screen",
                    "Detects sharing in Zoom, Meet and other browser calls, Teams and Slack. Needs the Screen & System Audio Recording permission.") {
                    Picker("", selection: $shareShield) {
                        Text("Warn me").tag("avviso")
                        Text("Shrink to one line").tag("riga")
                        Text("Hide Sherlock").tag("nascondi")
                        Text("Do nothing").tag("spento")
                    }
                    .labelsHidden()
                    .frame(width: 170)
                }
                row("phone.bubble", "Notice calls",
                    "If another app uses the microphone for more than 10 seconds and Sherlock is not listening, it asks whether to start.") {
                    Toggle("", isOn: $callWatch).labelsHidden().toggleStyle(.switch)
                }
                row("moon.zzz", "Stop on silence",
                    "After 5 minutes without voices it asks whether the meeting is over, and after 2 more it stops and saves. It also stops if the Mac sleeps for more than 15 minutes.") {
                    Toggle("", isOn: $autoStop).labelsHidden().toggleStyle(.switch)
                }
                row("hand.raised", "Remind me to inform participants",
                    "When listening starts it suggests a line to paste into the call chat.") {
                    Toggle("", isOn: $consentNotice).labelsHidden().toggleStyle(.switch)
                }
            }
            group("Radar") {
                row("dot.radiowaves.left.and.right", "Radar on") {
                    Toggle("", isOn: $radarEnabled).labelsHidden().toggleStyle(.switch)
                }
                row("clock", "Every how many minutes") {
                    Stepper("\(radarMinutes) min", value: $radarMinutes, in: 2...20).frame(width: 110)
                }
            }
            Button("Open macOS privacy settings") { engine.openPrivacy("Privacy_ScreenCapture") }
                .buttonStyle(PillStyle(kind: .tertiary, compact: true))
        }
    }

    private var claude: some View {
        VStack(alignment: .leading, spacing: 20) {
            group("Connection") {
                row("checkmark.circle", "Test connection", model.result.isEmpty ? "Checks that Claude Code answers with your subscription." : model.result) {
                    Button(model.running ? "Testing…" : "Test") {
                        model.running = true
                        model.result = ""
                        let m = model
                        engine.testConnection { r in
                            m.result = r
                            m.running = false
                        }
                    }
                    .buttonStyle(PillStyle(kind: .primary, compact: true))
                    .disabled(model.running)
                }
                row("terminal", "Path to claude", "Empty: the same as Terminal.") {
                    TextField("automatico", text: $claudePath).frame(width: 220)
                }
                row("hare", "Fast start", "Does not load Claude Code's MCP servers during the session.") {
                    Toggle("", isOn: $fastStart).labelsHidden().toggleStyle(.switch)
                }
            }
            group("Models") {
                row("bolt", "Fast", "For the line. Aliases: haiku, sonnet, opus.") {
                    TextField("haiku", text: $fastModel).frame(width: 140)
                }
                row("brain", "Deep", "For ideas, radar, checks and reports.") {
                    TextField("sonnet", text: $deepModel).frame(width: 140)
                }
            }
            group("Fallback token") {
                row("key", "Claude Code token", "Only if the app cannot read your normal login. Create it with claude setup-token.") {
                    SecureField("optional", text: $model.token).frame(width: 200)
                }
                row("tray.and.arrow.down", "Save in Keychain", model.tokenSaved ? "Saved." : "Leave empty and save to remove it.") {
                    Button("Save") {
                        TokenStore.save(model.token)
                        model.tokenSaved = true
                    }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
            }
        }
    }

    private var archivio: some View {
        VStack(alignment: .leading, spacing: 20) {
            group("Library") {
                row("folder", "Folder", "Empty: Documents/Sherlock/Library. Reads txt, md, csv, pdf, docx and rtf.") {
                    TextField("predefinita", text: $archivePath).frame(width: 200)
                }
                row("books.vertical", "\(state.archiveFiles) files, \(state.archiveChunks) excerpts") {
                    HStack(spacing: 6) {
                        Button("Re-read") { engine.reindexArchive() }
                            .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                        Button("Open") { engine.openArchive() }
                            .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                    }
                }
            }
            group("Module catalogue") {
                row("square.stack.3d.up", "File or link", "A csv, txt, md, pdf, docx or rtf file, or the link to a Google Sheet shared with anyone who has the link.") {
                    HStack(spacing: 6) {
                        TextField("not linked", text: $catalogSource).frame(width: 200)
                        Button("Choose") { engine.bench.pickCatalog() }
                            .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                    }
                }
                row("arrow.clockwise", state.catalogInfo.isEmpty ? "To read" : state.catalogInfo) {
                    Button("Re-read") { engine.bench.loadCatalog(force: true) { _ in } }
                        .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
            }
            group("Session context") {
                VStack(alignment: .leading, spacing: 8) {
                    TextEditor(text: $sessionNotes)
                        .font(Theme.font(14))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 90)
                    Text("Client, goal, participants, what you want to walk away with.")
                        .font(Theme.font(12)).foregroundStyle(Theme.muted)
                }
                .padding(14)
            }
            group("Briefing with Granola") {
                row("calendar", "MCP tools", "E.g. mcp__granola. Empty: the briefing uses only files and notes.") {
                    TextField("optional", text: $briefingTools).frame(width: 200)
                }
            }
        }
    }

    private var dopo: some View {
        VStack(alignment: .leading, spacing: 20) {
            group {
                row("doc.text", "Automatic report", "When you stop listening.") {
                    Toggle("", isOn: $postSession).labelsHidden().toggleStyle(.switch)
                }
                row("person.crop.square", "My profile", "The areas of your professional world the ideas come from. Fill it in first: it shapes every suggestion.") {
                    Button("Edit") { Profile.open() }.buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
                row("hand.thumbsup", "Rules learned from ratings") {
                    Button("Open") { Learning.openRules() }.buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
                row("folder", "Sessions and reports") {
                    Button("Open") { SessionLog.openFolder() }.buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
            }
            group("Automatic features while listening") {
                row("bolt", "Change of pace", "When the room's energy drops below 40. Only in Training, Workshop and Keynote modes.") {
                    Toggle("", isOn: $autoPace).labelsHidden().toggleStyle(.switch)
                }
                row("magnifyingglass", "Deep dives and connections", "Every 6 minutes, if there has been enough talk.") {
                    Toggle("", isOn: $autoTraining).labelsHidden().toggleStyle(.switch)
                }
                row("checklist", "Commitments log", "About every minute, on new sentences.") {
                    Toggle("", isOn: $autoCommitments).labelsHidden().toggleStyle(.switch)
                }
                row("number", "Number checks", "Checks quoted percentages and studies on the web.") {
                    Toggle("", isOn: $autoNumbers).labelsHidden().toggleStyle(.switch)
                }
                row("sparkles", "Insight alerts", "The profile photo animates for 5 seconds when there is an opening for your contribution. At most every 3 minutes.") {
                    Toggle("", isOn: $insightAlerts).labelsHidden().toggleStyle(.switch)
                }
                row("hand.raised", "Camera gestures", "Ear, forehead, mouth, thumbs up. Actions are chosen in the Expressions tab.") {
                    Toggle("", isOn: $gesturesOn).labelsHidden().toggleStyle(.switch)
                        .disabled(!cameraTermsAccepted)
                        .onChange(of: gesturesOn) { _, _ in engine.updateCamera() }
                }
            }
            group("Follow-up email signature") {
                TextEditor(text: $mailSignature)
                    .font(Theme.font(13))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 70)
                    .padding(Space.md)
            }
        }
    }

    private var scorciatoie: some View {
        group {
            row("waveform", "Start or stop listening") { Text("⌃⌥L").font(Theme.font(13, .semibold)).foregroundStyle(Theme.muted) }
            row("sparkles", "Line now") { Text("⌃⌥Space").font(Theme.font(13, .semibold)).foregroundStyle(Theme.muted) }
            row("rectangle.compress.vertical", "One line under the webcam") { Text("⌃⌥C").font(Theme.font(13, .semibold)).foregroundStyle(Theme.muted) }
            row("eye", "Show or hide the panel") { Text("⌃⌥H").font(Theme.font(13, .semibold)).foregroundStyle(Theme.muted) }
        }
    }

    // MARK: etica e privacy

    static let phraseAula = "To take notes I use an assistant that transcribes the session on my computer. I don't record video and I don't analyse faces. If anyone would rather I didn't, let me know and I'll turn it off."
    static let phraseCall = "Just so you know, I use an assistant that transcribes the call on my computer to take notes. I don't record video and I don't analyse faces. If you'd rather I didn't, I'll turn it off."

    private func bullets(_ items: [String], icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(0..<items.count, id: \.self) { i in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(tint).frame(width: 16).padding(.top, 2)
                    Text(items[i]).font(Theme.font(13)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func phrase(_ title: String, _ text: String, key: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Button(state.copiedKey == key ? "Copied" : "Copy") { engine.copy(text, key: key) }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
            }
            Text(text).font(Theme.font(13)).foregroundStyle(Theme.soft)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Space.md)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }

    private var etica: some View {
        VStack(alignment: .leading, spacing: 20) {
            group("What it does") {
                bullets([
                    "Transcribes your voice and the Mac's audio during the session. Transcripts and sessions stay on the Mac, in Documents/Sherlock.",
                    "Sends Claude, through your subscription, only the text each request needs.",
                    "With the camera on (Mirror and gestures) it frames only you and processes images on the Mac, without saving them.",
                    "The thermometer uses answers the room gives voluntarily, out loud, in chat or by show of hands."
                ], icon: "checkmark", tint: Theme.success)
            }
            group("What it does not do") {
                bullets([
                    "It does not analyse other participants' faces and does not infer anyone's emotions. The EU AI Act prohibits this in workplaces and educational institutions (Art. 5(1)(f)).",
                    "It does not record video and does not save audio.",
                    "It does not send email, save to outside services or share anything without your click, except automatic saving to Granola if you turn it on."
                ], icon: "xmark", tint: Theme.error)
            }
            group("How to inform participants") {
                phrase("In the room", Self.phraseAula, key: "frase-aula")
                phrase("On a call", Self.phraseCall, key: "frase-call")
            }
            group("Camera terms") {
                row("video", cameraTermsAccepted ? "Accepted" : "Not accepted yet",
                    cameraTermsAccepted ? "Mirror and gestures are available." : "You accept them in the panel's Expressions tab.") {
                    if cameraTermsAccepted {
                        Button("Revoke") {
                            cameraTermsAccepted = false
                            UserDefaults.standard.set(false, forKey: "cameraTermsChecked")
                            gesturesOn = false
                            state.mirrorOn = false
                            engine.updateCamera()
                        }
                        .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                    }
                }
            }
            Text("This page describes how the app works and is not legal advice. Laws on recording and transcribing conversations differ by country: if you use the app with clients or at work, check consent rules and your privacy notice with whoever handles privacy.")
                .font(Theme.font(11)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    MangaTitle(size: 30)
                    Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")")
                        .font(Theme.font(13)).foregroundStyle(Theme.muted)
                    Signature()
                }
            }
            group {
                row("ladybug", "Diagnostic log", "Useful if something is not working.") {
                    Button("Open") { Log.open() }.buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
                row("graduationcap", "Discover Sherlock", "The feature tour in thirteen steps, with a tip for each one.") {
                    Button("Open") { state.compact = false; state.onboardingStep = 0 }
                        .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
                row("arrow.clockwise", "Restart Sherlock", "After granting a permission.") {
                    Button("Restart") { AppDelegate.relaunch() }.buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
            }
        }
    }
}
