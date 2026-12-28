import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Foto profilo e copertina del pannello.
/// Le immagini restano sul Mac, in ~/Library/Application Support/Sherlock.
final class ProfileArt: ObservableObject {
    enum Kind: String { case avatar, cover }

    static let shared = ProfileArt()

    @Published var avatar: NSImage?
    @Published var cover: NSImage?

    private init() { reload() }

    private func url(_ kind: Kind) -> URL {
        Profile.folder.appendingPathComponent(kind == .avatar ? "foto-profilo.png" : "copertina.png")
    }

    func reload() {
        avatar = NSImage(contentsOf: url(.avatar))
        cover = NSImage(contentsOf: url(.cover))
    }

    /// Apre la finestra di scelta e salva una copia ridimensionata.
    func pick(_ kind: Kind) {
        let panel = NSOpenPanel()
        panel.title = kind == .avatar ? "Choose a profile photo" : "Choose a cover image"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let src = panel.url, let img = NSImage(contentsOf: src) else { return }
        save(img, kind)
    }

    func remove(_ kind: Kind) {
        try? FileManager.default.removeItem(at: url(kind))
        reload()
    }

    private func save(_ img: NSImage, _ kind: Kind) {
        // la foto profilo basta a 400 px, la copertina a 1600 px di larghezza
        let maxSide: CGFloat = kind == .avatar ? 400 : 1600
        let size = img.size
        guard size.width > 0, size.height > 0 else { return }
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = NSSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(target.width), pixelsHigh: Int(target.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        img.draw(in: NSRect(origin: .zero, size: target), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? FileManager.default.createDirectory(at: Profile.folder, withIntermediateDirectories: true)
        try? data.write(to: url(kind))
        reload()
    }
}

/// Come stai usando l'app: contatori salvati sul Mac, in UserDefaults.
final class UsageStats: ObservableObject {
    static let shared = UsageStats()

    @Published private(set) var sessionDates: [Date]
    @Published private(set) var sessionSeconds: [Double]
    @Published private(set) var suggestions: Int
    @Published private(set) var useful: Int
    @Published private(set) var notUseful: Int
    @Published private(set) var commitments: Int
    @Published private(set) var checks: Int

    private let d = UserDefaults.standard

    private init() {
        sessionDates = (d.array(forKey: "usage.dates") as? [Double] ?? []).map { Date(timeIntervalSince1970: $0) }
        sessionSeconds = d.array(forKey: "usage.seconds") as? [Double] ?? []
        suggestions = d.integer(forKey: "usage.suggestions")
        useful = d.integer(forKey: "usage.useful")
        notUseful = d.integer(forKey: "usage.notUseful")
        commitments = d.integer(forKey: "usage.commitments")
        checks = d.integer(forKey: "usage.checks")
    }

    private func save() {
        d.set(sessionDates.map { $0.timeIntervalSince1970 }, forKey: "usage.dates")
        d.set(sessionSeconds, forKey: "usage.seconds")
        d.set(suggestions, forKey: "usage.suggestions")
        d.set(useful, forKey: "usage.useful")
        d.set(notUseful, forKey: "usage.notUseful")
        d.set(commitments, forKey: "usage.commitments")
        d.set(checks, forKey: "usage.checks")
    }

    func recordSession(start: Date, end: Date, commitments c: Int) {
        let secs = end.timeIntervalSince(start)
        guard secs >= 30 else { return }
        sessionDates.append(start)
        sessionSeconds.append(secs)
        if sessionDates.count > 500 { sessionDates.removeFirst(); sessionSeconds.removeFirst() }
        commitments += c
        save()
    }

    func recordSuggestion() { suggestions += 1; save() }
    func recordCheck() { checks += 1; save() }

    /// Il voto si può cambiare o togliere: aggiorno i conti di conseguenza.
    func recordVote(old: Vote, new: Vote) {
        if old == .up { useful = max(0, useful - 1) }
        if old == .down { notUseful = max(0, notUseful - 1) }
        if new == .up { useful += 1 }
        if new == .down { notUseful += 1 }
        save()
    }

    var sessions: Int { sessionDates.count }
    var totalSeconds: Double { sessionSeconds.reduce(0, +) }

    var weekSessions: Int {
        let cal = Calendar(identifier: .iso8601)
        return sessionDates.filter { cal.isDate($0, equalTo: Date(), toGranularity: .weekOfYear) }.count
    }

    var usefulRate: Int? {
        let votes = useful + notUseful
        return votes == 0 ? nil : Int((Double(useful) / Double(votes) * 100).rounded())
    }

    var lastSession: (Date, Double)? {
        guard let dt = sessionDates.last, let s = sessionSeconds.last else { return nil }
        return (dt, s)
    }

    /// I numeri mostrati nella carta: veri, oppure simulati per provare l'app.
    struct Snapshot {
        var sessions: Int
        var weekSessions: Int
        var totalSeconds: Double
        var suggestions: Int
        var usefulRate: Int?
        var checks: Int
        var commitments: Int
        var lastSession: (Date, Double)?
        var archiveFiles: Int?
    }

    static let demo = Snapshot(
        sessions: 18, weekSessions: 3, totalSeconds: 14 * 3600 + 20 * 60,
        suggestions: 236, usefulRate: 81, checks: 27, commitments: 42,
        lastSession: (Date().addingTimeInterval(-26 * 3600), 52 * 60), archiveFiles: 34)

    func snapshot(demo: Bool) -> Snapshot {
        if demo { return Self.demo }
        return Snapshot(sessions: sessions, weekSessions: weekSessions, totalSeconds: totalSeconds,
                        suggestions: suggestions, usefulRate: usefulRate, checks: checks,
                        commitments: commitments, lastSession: lastSession, archiveFiles: nil)
    }

    static func hours(_ secs: Double) -> String {
        let m = Int(secs / 60)
        if m < 60 { return "\(m) min" }
        return m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60)"
    }
}

/// Carta profilo in stile area riservata: copertina, foto, saluto, numeri d'uso.
/// Sta in cima a ogni scheda. Si chiude in una riga con la freccia.
struct ProfileCard: View {
    @ObservedObject var state: AppState
    @ObservedObject var art = ProfileArt.shared
    @ObservedObject var usage = UsageStats.shared
    let mode: Mode
    /// riga sola forzata (per esempio durante l'ascolto in finestra stretta)
    var forceCompact = false
    var wide = false
    /// finestra bassa: la carta intera tiene saluto, microfono e una riga di numeri,
    /// così resta spazio per il contenuto della scheda
    var lean = false
    /// clic sulla foto mentre lampeggia: sviluppa l'intuizione
    var onInsight: (() -> Void)? = nil
    /// il microfono vive nella carta: avvia e ferma l'ascolto
    var onMic: (() -> Void)? = nil
    @AppStorage("profileExpanded") var expanded = true
    @AppStorage("insightAlerts") var insightAlerts = true
    /// dati simulati nella carta: si spengono nelle Impostazioni > Generale
    @AppStorage("usage.demo") var demo = false

    private var u: UsageStats.Snapshot { usage.snapshot(demo: demo) }
    private static let lines: [CGFloat] = [180, 120, 210, 90, 160, 130]

    private var compact: Bool { forceCompact || !expanded }

    private var todayLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "EEEE, MMMM d"
        return f.string(from: Date())
    }

    private var statusText: String {
        state.listening ? "On stage" : "Ready"
    }

    var body: some View {
        Group {
            if compact { compactBody } else { fullBody }
        }
        .animation(.easeOut(duration: 0.2), value: compact)
    }

    // MARK: riga sola

    private var compactBody: some View {
        HStack(spacing: Space.md) {
            Button { if !state.insight.isEmpty { onInsight?() } } label: {
                avatar(size: 36, stroke: 0).overlay(insightGlow(size: 36))
            }
            .buttonStyle(PressStyle())
            VStack(alignment: .leading, spacing: 2) {
                Text(Prefs.userName.isEmpty ? "Hello!" : "Hi, \(Prefs.userName)!").font(Theme.display(15)).tracking(Theme.tight(15)).foregroundStyle(Theme.ink)
                if state.insightActive || (!state.insight.isEmpty && state.listening) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.accent)
                        Text(state.insight).font(Theme.font(11, .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                    }
                } else {
                    HStack(spacing: 5) {
                        Circle().fill(state.listening ? Theme.recording : Theme.success).frame(width: 6, height: 6)
                        Text("\(statusText) · \(u.weekSessions) sessions this week · \(UsageStats.hours(u.totalSeconds)) listened")
                            .font(Theme.mono(10)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            if onMic != nil { micSquare(size: 44) }
            bellButton
            if !forceCompact { toggleButton }
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, 10)
        .panel(Radius.xxl)
    }

    // MARK: carta intera

    private var fullBody: some View {
        VStack(spacing: 0) {
            banner
            VStack(spacing: Space.xs) {
                Text(Prefs.userName.isEmpty ? "Hello!" : "Hi, \(Prefs.userName)!")
                    .font(Theme.display(22)).tracking(Theme.tight(22))
                    .foregroundStyle(Theme.ink)
                HStack(spacing: 6) {
                    Circle().fill(state.listening ? Theme.recording : Theme.success).frame(width: 6, height: 6)
                    Text("\(statusText) · \(todayLabel)")
                        .font(Theme.mono(11)).tracking(0.4)
                        .foregroundStyle(Theme.muted)
                        .textCase(.uppercase)
                        .lineLimit(1)
                }
            }
            .padding(.top, 38)
            .padding(.bottom, Space.md)
            .padding(.horizontal, Space.md)

            if onMic != nil {
                micBig
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.md)
            }

            if !state.insight.isEmpty {
                insightLine
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.sm)
            }

            if lean {
                leanStats
                    .padding(.horizontal, Space.md)
                    .padding(.bottom, Space.md)
            } else {
            if demo {
                HStack {
                    Tag(text: "sample data", icon: "wand.and.stars", tint: Theme.accent)
                    Spacer()
                }
                .padding(.horizontal, Space.md)
                .padding(.bottom, 6)
            }
            statsGrid
                .padding(.horizontal, Space.md)

            VStack(alignment: .leading, spacing: 8) {
                infoRow(mode.icon, "Session: \(mode.rawValue)" + (state.clientName.isEmpty ? "" : " · \(state.clientName)"))
                if let last = u.lastSession {
                    infoRow("clock.arrow.circlepath", "Last session: \(last.0.formatted(.relative(presentation: .named))), \(UsageStats.hours(last.1))")
                }
                infoRow("books.vertical", "\(u.archiveFiles ?? state.archiveFiles) files in your library · \(u.commitments) commitments logged")
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: Radius.xxl, style: .continuous))
        .panel(Radius.xxl)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 6) { bellButton; toggleButton }.padding(Space.sm)
        }
    }

    /// I quattro numeri in una riga, per la carta snella.
    private var leanStats: some View {
        let u = self.u
        let rate = u.usefulRate.map { " · \($0)% useful" } ?? ""
        return HStack(spacing: 6) {
            if demo {
                Image(systemName: "wand.and.stars").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.accent)
                    .help("Sample data: turn it off in Settings > General")
            }
            Text("\(u.sessions) sessions · \(UsageStats.hours(u.totalSeconds)) · \(u.suggestions) lines\(rate)")
                .font(Theme.mono(11)).foregroundStyle(Theme.muted)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: microfono

    private func elapsedText(_ now: Date) -> String {
        guard let since = state.listeningSince else { return "00:00" }
        let s = max(0, Int(now.timeIntervalSince(since)))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%02d:%02d", s / 60, s % 60)
    }

    /// Il tasto grande della carta intera: tutta la riga è il pulsante.
    private var micBig: some View {
        let on = state.listening
        return Button { onMic?() } label: {
            HStack(spacing: Space.md) {
                Image(systemName: on ? "stop.fill" : "mic.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(on ? Theme.recording : Theme.primary)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(on ? Color.white : Theme.onPrimary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(on ? "Stop listening" : "Start listening")
                        .font(Theme.display(18)).tracking(Theme.tight(18))
                    if on {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            Text("Listening for \(elapsedText(ctx.date))")
                                .font(Theme.mono(11)).opacity(0.85)
                        }
                    } else {
                        Text("Live transcription starts")
                            .font(Theme.font(11)).opacity(0.8)
                    }
                }
                .foregroundStyle(on ? Color.white : Theme.onPrimary)
                Spacer(minLength: 0)
                Text("⌃⌥L")
                    .font(Theme.mono(12))
                    .foregroundStyle((on ? Color.white : Theme.onPrimary).opacity(0.85))
                    .padding(.horizontal, 8).frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                        .fill((on ? Color.white : Theme.onPrimary).opacity(0.15)))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: Radius.xxl, style: .continuous)
                .fill(on ? Theme.recording : Theme.primary))
            .background(RoundedRectangle(cornerRadius: Radius.xxl, style: .continuous)
                .fill(Theme.blue).offset(x: 3, y: 3))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(on ? "Stop listening (⌃⌥L)" : "Start listening (⌃⌥L)")
    }

    /// Nella riga sola: un quadrato più grosso degli altri tasti.
    private func micSquare(size: CGFloat) -> some View {
        let on = state.listening
        return Button { onMic?() } label: {
            Image(systemName: on ? "stop.fill" : "mic.fill")
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(on ? Color.white : Theme.onPrimary)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(on ? Theme.recording : Theme.primary))
                .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(Theme.blue).offset(x: 3, y: 3))
        }
        .buttonStyle(PressStyle())
        .help(on ? "Stop listening (⌃⌥L)" : "Start listening (⌃⌥L)")
    }

    private var insightLine: some View {
        HStack(spacing: Space.sm) {
            Image(systemName: "sparkles").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accent)
            Text(state.insight).font(Theme.font(12, .medium)).foregroundStyle(Theme.ink)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if onInsight != nil {
                Button("Expand") { onInsight?() }
                    .buttonStyle(PillStyle(kind: .secondary, compact: true))
            }
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.sm)
        .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).fill(Theme.accentSoft))
    }

    private var bellButton: some View {
        Button { insightAlerts.toggle() } label: {
            Image(systemName: insightAlerts ? "sparkles" : "bell.slash")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(insightAlerts ? Theme.accent : Theme.muted)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.card.opacity(0.9)))
                .overlay(Circle().strokeBorder(Theme.hairline))
        }
        .buttonStyle(PressStyle())
        .help(insightAlerts ? "Insight alerts on: click to turn them off" : "Insight alerts off: click to turn them on")
    }

    /// Effetto di 5 secondi sulla foto quando c'è un'apertura per un tuo contributo.
    @ViewBuilder
    private func insightGlow(size: CGFloat) -> some View {
        if state.insightActive {
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let wave = t.truncatingRemainder(dividingBy: 1.2) / 1.2
                ZStack {
                    Circle()
                        .stroke(Theme.accent.opacity(0.4 * (1 - wave)), lineWidth: 2)
                        .frame(width: size + 8 + 34 * wave, height: size + 8 + 34 * wave)
                    Circle()
                        .strokeBorder(AngularGradient(colors: [Theme.accent, Theme.pink, Theme.orange, Theme.blue, Theme.accent],
                                                      center: .center, angle: .degrees(t * 220)), lineWidth: 3)
                        .frame(width: size + 8, height: size + 8)
                        .scaleEffect(1 + 0.05 * sin(t * 7))
                    Image(systemName: "sparkles")
                        .font(.system(size: max(10, size * 0.24), weight: .bold))
                        .foregroundStyle(Theme.accent)
                        .offset(x: size * 0.46, y: -size * 0.46)
                        .scaleEffect(1 + 0.15 * sin(t * 9))
                }
            }
            .allowsHitTesting(false)
        }
    }

    private var toggleButton: some View {
        Button { expanded.toggle() } label: {
            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.card.opacity(0.9)))
                .overlay(Circle().strokeBorder(Theme.hairline))
        }
        .buttonStyle(PressStyle())
        .help(expanded ? "Collapse the card to one line" : "Show the full card")
    }

    // quattro numeri: come nell'area riservata, icona, etichetta, valore
    private var statsGrid: some View {
        let u = self.u
        let rate = u.usefulRate.map { "\($0)% useful" } ?? "no ratings"
        let avg = u.sessions > 0 ? UsageStats.hours(u.totalSeconds / Double(u.sessions)) + " on average" : "-"
        let tiles: [(String, String, String, String, Color, Color)] = [
            ("calendar", "Sessions", "\(u.sessions)", "\(u.weekSessions) this week", Theme.blue, Theme.paleBlue),
            ("waveform", "Listening", UsageStats.hours(u.totalSeconds), avg, Theme.purple, Theme.palePurple),
            ("text.bubble", "Lines", "\(u.suggestions)", rate, Theme.orange, Theme.paleOrange),
            ("number", "Facts checked", "\(u.checks)", demo ? "4 lines today" : "\(state.suggestions.count) lines today", Theme.teal, Theme.paleTeal)
        ]
        let columns = Array(repeating: GridItem(.flexible(), spacing: Space.sm), count: wide ? 4 : 2)
        return LazyVGrid(columns: columns, spacing: Space.sm) {
            ForEach(0..<tiles.count, id: \.self) { i in
                let t = tiles[i]
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        IconTile(icon: t.0, tint: t.4, fill: t.5, size: 22)
                        Text(t.1).font(Theme.font(11, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                    Text(t.2).font(Theme.display(20)).tracking(Theme.tight(20)).foregroundStyle(Theme.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(t.3).font(Theme.font(11)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).fill(Theme.cardAlt))
            }
        }
    }

    // copertina bassa con la foto che la scavalca
    private var banner: some View {
        ZStack(alignment: .bottom) {
            Button { art.pick(.cover) } label: {
                ZStack {
                    Theme.cardAlt
                    if let img = art.cover {
                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(0..<6, id: \.self) { i in
                                Capsule().fill(Theme.border.opacity(0.6))
                                    .frame(width: Self.lines[i], height: 4)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, Space.lg)
                    }
                }
                .frame(height: lean ? 56 : (wide ? 96 : 84))
                .frame(maxWidth: .infinity)
                .clipped()
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .help("Change the cover")
            .contextMenu {
                Button { art.pick(.cover) } label: { Label("Change cover…", systemImage: "photo") }
                if art.cover != nil {
                    Button { art.remove(.cover) } label: { Label("Remove cover", systemImage: "trash") }
                }
            }

            Button {
                if state.insightActive, let onInsight { onInsight() } else { art.pick(.avatar) }
            } label: { avatar(size: 64, stroke: 3).overlay(insightGlow(size: 64)) }
                .buttonStyle(PressStyle())
                .help(state.insightActive ? "Develop the insight" : "Change the profile photo")
                .contextMenu {
                    Button { art.pick(.avatar) } label: { Label("Change profile photo…", systemImage: "person.crop.circle") }
                    if art.avatar != nil {
                        Button { art.remove(.avatar) } label: { Label("Remove photo", systemImage: "trash") }
                    }
                }
                .offset(y: 32)
        }
        .zIndex(1)
    }

    private func avatar(size: CGFloat, stroke: CGFloat) -> some View {
        ZStack {
            Circle().fill(Theme.chip)
            if let img = art.avatar {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                Text("TS").font(Theme.display(size * 0.31)).foregroundStyle(Theme.ink)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.card, lineWidth: stroke))
        .shadow(color: Color.black.opacity(stroke > 0 ? 0.12 : 0), radius: 4, y: 2)
    }

    private func infoRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Theme.muted)
                .frame(width: 16)
            Text(text).font(Theme.font(13)).foregroundStyle(Theme.soft).lineLimit(1)
        }
    }
}
