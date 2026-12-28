import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Design system ispirato a ClickUp: azioni in nero inchiostro, viola solo per i segnali dell'AI,
// pannelli bianchi arrotondati su superficie grigio chiaro, bordi sottili e ombre minime.
// Plus Jakarta Sans per titoli e numeri, Inter per il testo, Sometype Mono per le etichette.
// Griglia degli spazi: 4, 8, 12, 20, 32. Raggi: 8, 12, 14, 20, pillola.
// Nota tecnica: niente @State (il compilatore del Mac non ha il plugin delle macro SwiftUI).

// MARK: token

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
                  green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255,
                  alpha: alpha)
    }
}

extension Color {
    /// Colore che cambia tra aspetto chiaro e scuro.
    static func token(_ light: UInt32, _ dark: UInt32, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(hex: dark, alpha: darkAlpha) : NSColor(hex: light)
        })
    }

    static func hex(_ v: UInt32) -> Color { Color(nsColor: NSColor(hex: v)) }
}

enum Space {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 20
    static let xl: CGFloat = 32
}

enum Radius {
    static let sm: CGFloat = 6
    static let md: CGFloat = 8
    static let lg: CGFloat = 12
    static let xl: CGFloat = 14
    static let xxl: CGFloat = 20
}

enum Theme {
    // Palette calda: crema, inchiostro marrone, ruggine, bordeaux, cielo.
    // superfici
    static let canvas = Color.token(0xFBF5EA, 0x1C1410)
    static let card = Color.token(0xFFFFFF, 0x2A1E18)
    static let cardAlt = Color.token(0xF4EADB, 0x33251E)
    static let chip = Color.token(0xF4EADB, 0x3A2A22)
    static let hairline = Color.token(0xEADBC6, 0x3A2A22)
    static let border = Color.token(0xD9C3A5, 0x4A372C)
    // testo
    static let ink = Color.token(0x2B1B14, 0xF5E6C8)
    static let muted = Color.token(0x7A6252, 0xC2A992)
    static let soft = Color.token(0x4A362A, 0xE8D6C0)
    // azione principale: inchiostro marrone (crema di sera)
    static let primary = Color.token(0x2B1B14, 0xF5E6C8)
    static let onPrimary = Color.token(0xFFFFFF, 0x1C1410)
    // segnale AI: ruggine
    static let accent = Color.token(0xB5432E, 0xE58A6B)
    static let accentSoft = Color.token(0xF8E1D8, 0x3E211A)
    static let onAccent = Color.white
    static let link = Color.token(0x3E78B8, 0x7FB0E6)
    // colori di categoria
    static let purple = Color.token(0x8A2A1E, 0xD9705C)    // bordeaux del berretto
    static let blue = Color.token(0x3E78B8, 0x7FB0E6)      // cielo
    static let pink = Color.token(0xC8703F, 0xE59A6A)      // arancio caldo
    static let orange = Color.token(0xD98E2B, 0xF0B45A)    // ambra
    static let teal = Color.token(0x6F8A3E, 0xA9C27A)      // oliva
    // superfici pallide
    static let palePurple = Color.token(0xF6E0DC, 0x3A1C18)
    static let palePink = Color.token(0xF9E8DA, 0x3B2618)
    static let paleBlue = Color.token(0xE3EEF9, 0x1B2A3A)
    static let paleOrange = Color.token(0xFBEBD3, 0x3A2A14)
    static let paleTeal = Color.token(0xEDF2E1, 0x26301A)
    // stati
    static let success = Color.token(0x4E8A3E, 0x8BC27A)
    static let warning = Color.token(0xB7791F, 0xF0B45A)
    static let error = Color.hex(0xD2442F)
    static let recording = Color.hex(0xD2442F)
    /// gradiente del marchio: ruggine e bordeaux
    static let brandGradient = LinearGradient(colors: [Color.hex(0xB5432E), Color.hex(0x8A2A1E)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Tutti i caratteri un po' più grandi di prima.
    static let scale: CGFloat = 1.3

    /// "Not Today, AI" (by Tommaso Sorchiotti) for all the app text.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .black, .heavy: name = "NotTodayAI-Black"
        case .bold: name = "NotTodayAI-Bold"
        case .semibold: name = "NotTodayAI-SemiBold"
        case .medium: name = "NotTodayAI-Medium"
        default: name = "NotTodayAI-Regular"
        }
        return .custom(name, size: (size * scale).rounded())
    }

    /// Titoli e numeri: lo stesso font, nei pesi più pieni.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        let name: String
        switch weight {
        case .semibold: name = "NotTodayAI-Bold"
        default: name = size >= 20 ? "NotTodayAI-Black" : "NotTodayAI-Bold"
        }
        return .custom(name, size: (size * scale).rounded())
    }

    /// Etichette di sezione e categorie (prima erano in carattere monospaziato).
    static func mono(_ size: CGFloat) -> Font {
        .custom("NotTodayAI-SemiBold", size: (size * scale).rounded())
    }

    /// tracking negativo: -0,035 em sui titoli grandi, -0,015 em sui testi di lettura
    static func tight(_ size: CGFloat) -> CGFloat { size >= 22 ? -size * 0.035 : -size * 0.015 }
}

// MARK: superfici

/// Pannello da fumetto: bordo d'inchiostro e ombra piena spostata, come la barra delle schede.
/// Con shadow false resta un riquadro piatto (campi di testo, righe dentro altri pannelli).
struct Panel: ViewModifier {
    var radius: CGFloat = Radius.xl
    var fill: Color = Theme.card
    var stroke: Color? = nil
    var shadow = true
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let offset: CGFloat = radius <= Radius.md ? 2 : 3
        content
            .background(shape.fill(fill))
            .overlay(shape.strokeBorder(stroke ?? Theme.ink, lineWidth: shadow ? 1.5 : 1))
            .background(shape.fill(Theme.ink.opacity(shadow ? 0.92 : 0)).offset(x: offset, y: offset))
    }
}

extension View {
    func panel(_ radius: CGFloat = Radius.xl, fill: Color = Theme.card, stroke: Color? = nil, shadow: Bool = true) -> some View {
        modifier(Panel(radius: radius, fill: fill, stroke: stroke, shadow: shadow))
    }
}

/// Etichetta mono maiuscola che apre ogni sezione.
struct SectionLabel: View {
    let text: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            Text(text.uppercased())
                .font(Theme.mono(11))
                .tracking(0.6)
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing).font(Theme.mono(11)).foregroundStyle(Theme.muted)
            }
        }
    }
}

/// Piccola tessera quadrata con icona, colore pieno su fondo pallido.
struct IconTile: View {
    let icon: String
    var tint: Color = Theme.accent
    var fill: Color = Theme.accentSoft
    var size: CGFloat = 28
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(fill))
    }
}

// MARK: stili dei pulsanti

/// Primario nero, secondario grigio-lavanda con testo viola, terziario bianco con bordo.
struct PillStyle: ButtonStyle {
    enum Kind { case primary, secondary, tertiary, utility }
    var kind: Kind = .primary
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(compact ? 13 : 14, .bold))
            .tracking(-0.1)
            .padding(.horizontal, compact ? 14 : 18)
            .frame(height: compact ? 32 : 40)
            .foregroundStyle(foreground)
            .background(RoundedRectangle(cornerRadius: compact ? Radius.lg : Radius.xl, style: .continuous).fill(background))
            .overlay(RoundedRectangle(cornerRadius: compact ? Radius.lg : Radius.xl, style: .continuous)
                .strokeBorder(kind == .tertiary ? Theme.border : Color.clear, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
            .contentShape(Rectangle())
    }

    private var foreground: Color {
        switch kind {
        case .primary: return Theme.onPrimary
        case .secondary: return Theme.accent
        case .tertiary, .utility: return Theme.ink
        }
    }

    private var background: Color {
        switch kind {
        case .primary: return Theme.primary
        case .secondary: return Theme.accentSoft
        case .tertiary: return Theme.card
        case .utility: return Theme.chip
        }
    }
}

/// Disposizione che va a capo: le pillole non vengono mai tagliate.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Pulsante quadrato arrotondato per le icone della barra.
struct CircleStyle: ButtonStyle {
    var size: CGFloat = 30
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.42, weight: .medium))
            .frame(width: size, height: size)
            .foregroundStyle(Theme.ink)
            .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                .fill(filled ? Theme.card : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                .strokeBorder(filled ? Theme.hairline : Color.clear, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

/// Pressione discreta per icone piccole senza sfondo.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: componenti

/// Rende trascinabile la finestra dal punto in cui è posata.
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct Card<Content: View>: View {
    var alt = false
    var padding: CGFloat = Space.md
    let content: Content

    init(alt: Bool = false, padding: CGFloat = Space.md, @ViewBuilder content: () -> Content) {
        self.alt = alt
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .panel(fill: alt ? Theme.cardAlt : Theme.card)
    }
}

/// Chip mono stile "app-chip".
struct Tag: View {
    let text: String
    var icon: String? = nil
    var tint: Color = Theme.soft
    var body: some View {
        HStack(spacing: Space.xs) {
            if let icon { Image(systemName: icon).font(.system(size: 9, weight: .semibold)) }
            Text(text).font(Theme.mono(11)).lineLimit(1)
        }
        .padding(.horizontal, Space.sm)
        .padding(.vertical, 3)
        .background(Capsule().fill(Theme.chip))
        .foregroundStyle(tint)
    }
}

struct ThinkingDots: View {
    var label: String = ""
    var body: some View {
        HStack(spacing: Space.sm) {
            TimelineView(.animation(minimumInterval: 0.05)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 5, height: 5)
                            .opacity(0.25 + 0.75 * (0.5 + 0.5 * sin(t * 5 - Double(i) * 0.8)))
                    }
                }
            }
            if !label.isEmpty {
                Text(label).font(Theme.font(13)).foregroundStyle(Theme.muted)
            }
        }
        .frame(height: 20)
    }
}

struct Waveform: View {
    let level: Double
    let active: Bool
    var bars = 5
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.06)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<bars, id: \.self) { i in
                    let wobble = 0.5 + 0.5 * sin(t * 9 + Double(i) * 1.3)
                    let h = active ? 3 + 11 * (0.2 * wobble + level * (0.55 + 0.45 * wobble)) : 3
                    Capsule()
                        .fill(active ? Theme.accent : Theme.muted.opacity(0.4))
                        .frame(width: 2.5, height: h)
                }
            }
            .frame(height: 16)
        }
    }
}

struct TrafficLights: View {
    @ObservedObject var state: AppState
    let ui: UIActions

    var body: some View {
        HStack(spacing: 8) {
            light(Color(red: 1.0, green: 0.37, blue: 0.34), glyph: "xmark",
                  help: "Hide the panel (⌃⌥H). You'll find it in the menu bar.", action: ui.close)
            light(Color(red: 1.0, green: 0.74, blue: 0.18), glyph: "minus",
                  help: "Shrink to one line under the webcam (⌃⌥C)", action: ui.minimize)
            light(Color(red: 0.16, green: 0.79, blue: 0.25),
                  glyph: state.zoomed ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                  help: state.zoomed ? "Back to the previous size" : "Maximise", action: ui.zoom)
        }
        .onHover { state.trafficHover = $0 }
    }

    private func light(_ color: Color, glyph: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(color)
                Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5)
                if state.trafficHover {
                    Image(systemName: glyph)
                        .font(.system(size: 6.5, weight: .black))
                        .foregroundStyle(Color.black.opacity(0.6))
                }
            }
            .frame(width: 12, height: 12)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct CopyButton: View {
    @ObservedObject var state: AppState
    let engine: Engine
    let text: String
    let key: String

    var body: some View {
        Button { engine.copy(text, key: key) } label: {
            Image(systemName: state.copiedKey == key ? "checkmark" : "doc.on.doc")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(state.copiedKey == key ? Theme.success : Theme.muted)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Theme.chip))
        }
        .buttonStyle(PressStyle())
        .help("Copy")
        .disabled(text.isEmpty)
    }
}

/// Fumetto con la coda in basso a sinistra, per la firma.
struct SpeechBubble: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let bh = h - 7
        let r = min(bh / 2, 10)
        var p = Path()
        p.move(to: CGPoint(x: r, y: 0))
        p.addLine(to: CGPoint(x: w - r, y: 0))
        p.addArc(tangent1End: CGPoint(x: w, y: 0), tangent2End: CGPoint(x: w, y: r), radius: r)
        p.addLine(to: CGPoint(x: w, y: bh - r))
        p.addArc(tangent1End: CGPoint(x: w, y: bh), tangent2End: CGPoint(x: w - r, y: bh), radius: r)
        p.addLine(to: CGPoint(x: 34, y: bh))
        p.addLine(to: CGPoint(x: 14, y: h))
        p.addLine(to: CGPoint(x: 22, y: bh))
        p.addLine(to: CGPoint(x: r, y: bh))
        p.addArc(tangent1End: CGPoint(x: 0, y: bh), tangent2End: CGPoint(x: 0, y: bh - r), radius: r)
        p.addLine(to: CGPoint(x: 0, y: r))
        p.addArc(tangent1End: CGPoint(x: 0, y: 0), tangent2End: CGPoint(x: r, y: 0), radius: r)
        p.closeSubpath()
        return p.offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

/// Firma dell'autore, tutta dentro una nuvoletta.
struct Signature: View {
    /// su due righe, per spazi stretti come la barra delle Impostazioni
    var stacked = false

    var body: some View {
        let link = Link("www.sorchiotti.com", destination: URL(string: "https://www.sorchiotti.com")!)
            .foregroundStyle(Theme.accent)
        Group {
            if stacked {
                VStack(spacing: 2) {
                    Text("Tommaso Sorchiotti")
                    link
                }
            } else {
                HStack(spacing: 4) {
                    Text("Tommaso Sorchiotti -")
                    link
                }
            }
        }
        .font(Theme.font(11, .semibold))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .padding(.vertical, stacked ? 9 : 7)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.ink, lineWidth: 1.5))
        .fixedSize()
    }
}

/// Il nome dell'app come titolo di un manga: inclinato, bordo d'inchiostro, ombra viola, linee di velocità.
struct MangaTitle: View {
    var text = "Sherlock"
    var size: CGFloat = 18
    var speedLines = true
    /// linee di velocità anche a destra, per un titolo centrato
    var symmetric = false

    private func lines(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: size * 0.12) {
            Capsule().fill(Theme.ink).frame(width: size * 0.9, height: max(1.5, size * 0.08))
            Capsule().fill(Theme.ink).frame(width: size * 0.55, height: max(1.5, size * 0.08))
            Capsule().fill(Theme.ink).frame(width: size * 0.75, height: max(1.5, size * 0.08))
        }
    }

    var body: some View {
        let f = Font.custom("NotTodayAI-Black", size: size)
        let o = max(1.2, size * 0.075)
        HStack(spacing: size * 0.25) {
            if speedLines { lines(.trailing) }
            ZStack {
                Text(text).font(f).foregroundStyle(Theme.blue).offset(x: o * 2.2, y: o * 2.2)
                ForEach(0..<8, id: \.self) { i in
                    let a = Double(i) * Double.pi / 4
                    Text(text).font(f).foregroundStyle(Color.hex(0x2B1B14))
                        .offset(x: CGFloat(cos(a)) * o, y: CGFloat(sin(a)) * o)
                }
                Text(text).font(f).foregroundStyle(Color.hex(0xFBF5EA))
            }
            .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.2, d: 1, tx: size * 0.2, ty: 0))
            .padding(.trailing, o * 3)
            if speedLines && symmetric { lines(.leading) }
        }
        .fixedSize()
        .accessibilityLabel(text)
    }
}

/// Riquadro da fumetto: bordo d'inchiostro e ombra piena spostata.
struct MangaPanel: ViewModifier {
    var radius: CGFloat = Radius.xl
    var fill: Color = Theme.card
    var shadow: Color = Theme.ink
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(shadow).offset(x: 3, y: 3))
    }
}

extension View {
    func mangaPanel(_ radius: CGFloat = Radius.xl, fill: Color = Theme.card, shadow: Color = Theme.ink) -> some View {
        modifier(MangaPanel(radius: radius, fill: fill, shadow: shadow))
    }
}

/// Scheda vuota che insegna: un esempio sfumato di cosa comparirà, e quando.
struct Ghost<Content: View>: View {
    let when: String
    let content: Content

    init(_ when: String, @ViewBuilder content: () -> Content) {
        self.when = when
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            content
                .allowsHitTesting(false)
                .saturation(0.5)
                .opacity(0.42)
                .mask(LinearGradient(colors: [.black, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .topTrailing) {
                    Text("EXAMPLE").font(Theme.mono(9)).tracking(0.6).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.chip))
                        .padding(6)
                }
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "clock").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.muted).padding(.top, 2)
                Text(when).font(Theme.font(11)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: modalità una riga (8)

struct CompactView: View {
    @ObservedObject var state: AppState
    let engine: Engine
    let ui: UIActions

    private var line: String {
        if let s = state.suggestions.first {
            if s.hasAnswer { return s.answer }
            if !s.spunto.isEmpty { return s.spunto }
            if !s.answerDone { return "" }
        }
        if let p = state.live[.others], !p.isEmpty { return p }
        return state.listening ? "Listening…" : "Paused"
    }

    var body: some View {
        HStack(spacing: Space.sm) {
            Circle().fill(state.listening ? Theme.recording : Theme.muted.opacity(0.4)).frame(width: 6, height: 6)
            if line.isEmpty {
                ThinkingDots()
                Spacer(minLength: 0)
            } else {
                Text(line)
                    .font(Theme.font(13, .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { engine.analyze() } label: { Image(systemName: "sparkles") }
                .buttonStyle(CircleStyle(size: 26))
                .help("Line now (⌃⌥Space)")
            Button { ui.toggleCompact() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 10, weight: .bold))
                    Text("Panel").font(Theme.font(12, .bold))
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .foregroundStyle(Theme.onPrimary)
                .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Theme.primary))
            }
            .buttonStyle(PressStyle())
            .help("Back to the full panel (⌃⌥C)")
        }
        .padding(.horizontal, Space.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.card)
        .background(WindowDragArea())
        .ignoresSafeArea()
    }
}

// MARK: report (6)

struct ReportView: View {
    @ObservedObject var state: AppState
    let engine: Engine

    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            HStack(alignment: .center, spacing: Space.md) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    SectionLabel(text: "Report")
                    Text("After the session").font(Theme.display(26)).tracking(Theme.tight(26))
                        .foregroundStyle(Theme.ink)
                    Text("Summary, follow-up, opportunities, new modules, newsletter")
                        .font(Theme.font(13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                if state.reportBusy { ThinkingDots() }
                Button(state.copiedKey == "report" ? "Copied" : "Copy all") {
                    engine.copy(state.report, key: "report")
                }
                .buttonStyle(PillStyle(kind: .primary, compact: true))
                .disabled(state.report.isEmpty)
                Button("Folder") { SessionLog.openFolder() }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
            }
            ScrollView {
                Text(state.report.isEmpty
                     ? "Writing the session report. It takes about a minute."
                     : state.report)
                    .font(Theme.font(14))
                    .foregroundStyle(state.report.isEmpty ? Theme.muted : Theme.ink)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Space.lg)
            }
            .panel(Radius.xxl)
        }
        .padding(Space.xl)
        .frame(minWidth: 600, minHeight: 560)
        .background(Theme.canvas)
    }
}

// MARK: guida rapida al primo avvio

/// Tour "Scopri Sherlock": parte al primo avvio e si riapre quando vuoi.
/// Segue una sessione dall'inizio alla fine: per ogni funzione una dimostrazione,
/// un consiglio per usarla al meglio e il pulsante per andare alla scheda.
struct OnboardingView: View {
    @ObservedObject var state: AppState
    let engine: Engine
    var openFeatures: () -> Void = {}
    @ObservedObject var check = SelfCheck.shared

    private struct Step {
        let eyebrow: String
        let title: String
        let text: String
        let tip: String
        var tab: DrawerTab? = nil
        /// quale dimostrazione mostrare
        var demo = ""
    }

    private static let steps: [Step] = [
        Step(eyebrow: "Welcome",
             title: "Your prompter for calls, classrooms and stages",
             text: "Sherlock listens, transcribes and passes you the right line while you speak. Before the session it gets ready with you, during it prompts and coaches you, afterwards it leaves you commitments, a report and an email ready to go.",
             tip: "The tour follows a session from start to finish. On every step you can jump straight to the tab and try it.", demo: "welcome"),
        Step(eyebrow: "Before · Modes",
             title: "Tell me what kind of session it is",
             text: "Eight modes, from training to sales calls. Each one changes the tone of the lines, the ideas and the coach's rules: in a classroom it is normal for you to talk, in coaching it is not.",
             tip: "In Settings > Modes write your own instructions for each one: \"on sales calls, always steer towards a next step\".",
             tab: .palco, demo: "modes"),
        Step(eyebrow: "Before · Briefing",
             title: "Give me the context",
             text: "In the Briefing write who you are meeting and what you want to achieve, and add the client's materials. Your document library feeds the ideas: they cite your cases, your models, your modules.",
             tip: "Three lines are enough: who they are, what they already know, where you want to get to. The lines become much more precise.",
             tab: .briefing, demo: "briefing"),
        Step(eyebrow: "During · Stage",
             title: "The line arrives on its own",
             text: "As soon as someone asks a question the answer appears, even while they are still talking. Below it you get an idea, an opportunity and a challenge: three different ways to go beyond the answer.",
             tip: "Rate with the thumb. After a few sessions Sherlock learns your style and suggests fewer useless lines.",
             tab: .palco, demo: "line"),
        Step(eyebrow: "During · Stage",
             title: "Ask whenever you want",
             text: "Answer, Insight and Quip run with one tap on the last thing said. With ⌃⌥Space you ask for a line from any app. In the bottom bar you type a free question about the conversation.",
             tip: "Try questions like \"summarise the last 5 minutes\" or \"what objections have they raised so far?\".",
             tab: .palco, demo: "ask"),
        Step(eyebrow: "During · Stage",
             title: "Questions, openers, sources",
             text: "Three areas work for you. Answer questions keeps the others' questions in line. Conversation openers restarts the discussion when it slows down. Check sources verifies figures and quotes on the web.",
             tip: "Before quoting a number in the room, press \"Check the last sentence\": in a few seconds you get the result and the source.",
             tab: .palco, demo: "areas"),
        Step(eyebrow: "During · Training",
             title: "Feel the room",
             text: "In the room Sherlock measures energy, suggests a change of pace when it drops, collects the topics participants keep coming back to and connects them to your modules. With the Thermometer you ask for a score and a word.",
             tip: "Use the Thermometer at the start and halfway through the day: the comparison tells you whether you are taking the room where you want.",
             tab: .formazione, demo: "training"),
        Step(eyebrow: "During · Coach",
             title: "A discreet coach",
             text: "The live coach flags a question left unanswered, a monologue that runs too long, too much talk time for you, a pace that is too fast. In the Coach tab you find the last ten minutes' measurements and a full assessment.",
             tip: "You can also assess the person in front of you: useful to prepare a speaker or train a colleague.",
             tab: .coach, demo: "coach"),
        Step(eyebrow: "During · Expressions",
             title: "Learn to read a face",
             text: "In the Expressions tab a drawn face goes through the seven basic emotions: joy, sadness, surprise, fear, anger, disgust and contempt. For each one it shows what to look for in the eyebrows, eyes and mouth, with the FACS codes.",
             tip: "Practise with the Mirror: try the expressions in front of the camera and watch how your measurements change. Spotting them in others, by eye, then becomes more natural.",
             tab: .espressioni, demo: "face"),
        Step(eyebrow: "During · Expressions",
             title: "Commands without touching the keyboard",
             text: "With the camera on I recognise three gestures: touching your ear, scratching your forehead, bringing a pen to your mouth. You assign an action to each one. The Mirror shows you how you come across while you speak.",
             tip: "Assign the ear to Answer: on a call a natural gesture is all it takes to get the line.",
             tab: .espressioni, demo: "gestures"),
        Step(eyebrow: "After · Log",
             title: "The after-call work is already done",
             text: "While you talk I collect the commitments, who does what by when, and check the quoted figures. At the end of the session you find the client card, the report and the follow-up email ready to open in Mail.",
             tip: "Check the commitments before sending the email: they are already in the text.",
             tab: .registro, demo: "registro"),
        Step(eyebrow: "After · Notes",
             title: "Nothing gets lost",
             text: "Every session is saved in Documents/Sherlock. With one tap you send it to Granola, export it as Markdown or copy it. Otter and Read.ai notes enrich the client card.",
             tip: "Turn on automatic saving to Granola: every call ends up in your notes without a second thought.",
             tab: .note, demo: "note"),
        Step(eyebrow: "Always",
             title: "Discreet when it matters",
             text: "With ⌃⌥C the panel becomes one line under the webcam: you read while looking at the camera. With ⌃⌥H it disappears. When you share your screen I warn you or hide on my own.",
             tip: "All features has the complete list. The Health check verifies permissions and connections with one click.", demo: "discreet")
    ]

    private var steps: [Step] { Self.steps }
    private var total: Int { steps.count }
    private var step: Int { min(max(0, state.onboardingStep ?? 0), steps.count - 1) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.lg) {
                    if step == 0 {
                        HStack { Spacer(); MangaTitle(size: 40, symmetric: true); Spacer() }
                            .padding(.top, Space.sm)
                    }
                    SectionLabel(text: "\(steps[step].eyebrow) · \(step + 1) of \(total)")
                    VStack(alignment: .leading, spacing: Space.sm) {
                        Text(steps[step].title)
                            .font(Theme.display(24))
                            .tracking(Theme.tight(24))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(steps[step].text)
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.muted)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    demo
                    tipBox(steps[step].tip)
                    if let tab = steps[step].tab {
                        Button { go(to: tab) } label: {
                            Label("Go to \(tab.rawValue)", systemImage: tab.icon)
                        }
                        .buttonStyle(PillStyle(kind: .secondary, compact: true))
                    }
                }
                .padding(Space.lg)
                .frame(maxWidth: 540, alignment: .leading)
                .frame(maxWidth: .infinity)
                .id(step)
                .transition(.opacity)
            }

            HStack(spacing: Space.md) {
                Button("Close") { finish() }
                    .buttonStyle(PressStyle())
                    .font(Theme.font(13, .semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                HStack(spacing: 3) {
                    ForEach(0..<total, id: \.self) { i in
                        Button { state.onboardingStep = i } label: {
                            Capsule().fill(i == step ? Theme.primary : Theme.border)
                                .frame(width: i == step ? 14 : 5, height: 5)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .help(steps[i].title)
                    }
                }
                Spacer()
                if step > 0 {
                    Button("Back") { state.onboardingStep = step - 1 }
                        .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                }
                Button(step == total - 1 ? "Start" : "Next") {
                    if step == total - 1 { finish() } else { state.onboardingStep = step + 1 }
                }
                .buttonStyle(PillStyle(kind: .primary, compact: true))
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, Space.lg)
            .padding(.vertical, Space.md)
            .background(Theme.card)
            .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
        }
        .animation(.easeOut(duration: 0.2), value: state.onboardingStep)
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "tourDone")
        UserDefaults.standard.set(true, forKey: "onboardingDone")
        state.onboardingStep = nil
    }

    private func go(to tab: DrawerTab) {
        finish()
        state.tab = tab
    }

    private func tipBox(_ text: String) -> some View {
        HStack(alignment: .top, spacing: Space.sm) {
            Image(systemName: "lightbulb.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.orange)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("TIP").font(Theme.mono(9)).tracking(0.6).foregroundStyle(Theme.orange)
                Text(text).font(Theme.font(13)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(Radius.lg, fill: Theme.paleOrange)
    }

    // MARK: dimostrazioni

    @ViewBuilder
    private var demo: some View {
        switch steps[step].demo {
        case "welcome":
            VStack(spacing: 0) {
                bullet("list.clipboard", "Before", "Modes, briefing and your materials.", Theme.teal, Theme.paleTeal)
                divider
                bullet("theatermasks", "During", "Lines, ideas, checked sources, live coach.", Theme.accent, Theme.accentSoft)
                divider
                bullet("checklist", "After", "Commitments, report, follow-up email, saved notes.", Theme.purple, Theme.palePurple)
            }
            .panel()
        case "modes":
            FlowLayout(spacing: 6) {
                ForEach(Mode.allCases) { m in modeChip(m, selected: m == Prefs.mode) }
            }
        case "briefing":
            VStack(alignment: .leading, spacing: Space.sm) {
                SectionLabel(text: "Context")
                Text("Sales director at a building materials company. Already tried Copilot without results. Goal: a 3-month pilot with the sales team.")
                    .font(Theme.font(13)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Tag(text: "proposal 2027.pdf", icon: "doc", tint: Theme.teal)
                    Tag(text: "organigramma.png", icon: "photo", tint: Theme.teal)
                    Tag(text: "library · 34 files", icon: "books.vertical", tint: Theme.soft)
                }
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
        case "line":
            VStack(alignment: .leading, spacing: Space.sm) {
                captionSample("Them", "How do I get my team to use AI?")
                VStack(alignment: .leading, spacing: Space.sm) {
                    HStack(spacing: Space.sm) {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accent)
                        SectionLabel(text: "Your line")
                    }
                    Text("Start from a task they hate: that is where AI wins hearts in an afternoon.")
                        .font(Theme.display(17)).tracking(Theme.tight(17)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Tag(text: "idea", tint: Theme.orange)
                        Tag(text: "opportunity", tint: Theme.blue)
                        Tag(text: "challenge", tint: Theme.pink)
                        Spacer()
                        Image(systemName: "hand.thumbsup.fill").foregroundStyle(Theme.accent)
                        Image(systemName: "hand.thumbsdown").foregroundStyle(Theme.muted)
                    }
                }
                .padding(Space.md)
                .panel(Radius.xxl, fill: Theme.accentSoft)
            }
        case "ask":
            VStack(alignment: .leading, spacing: Space.md) {
                HStack(spacing: Space.sm) {
                    fakePill("Answer", "arrowshape.turn.up.left")
                    fakePill("Insight", "lightbulb")
                    fakePill("Quip", "face.smiling")
                }
                HStack(spacing: Space.sm) {
                    Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                    Text("What objections have they raised so far?").font(Theme.font(13)).foregroundStyle(Theme.ink)
                    Spacer()
                    Image(systemName: "arrow.up").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.onPrimary)
                        .frame(width: 24, height: 24)
                        .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Theme.primary))
                }
                .padding(.horizontal, Space.md).frame(height: 40)
                .panel(Radius.lg, stroke: Theme.border, shadow: false)
            }
        case "areas":
            VStack(spacing: Space.sm) {
                miniArea("questionmark.bubble", "Answer questions", "“How long before we see the first results?”", Theme.blue, Theme.paleBlue)
                miniArea("bubble.left.and.bubble.right", "Conversation openers", "Which task weighs on you most each week?", Theme.orange, Theme.paleOrange)
                miniArea("checkmark.seal", "Check sources", "“40% of small businesses already use AI” · confirmed, with a link to the source", Theme.teal, Theme.paleTeal)
            }
        case "training":
            HStack(spacing: Space.sm) {
                statTile("Energy", "62", "stabile", Theme.orange, Theme.paleOrange)
                statTile("Thermometer", "7,4", "+0.8 since this morning", Theme.blue, Theme.paleBlue)
                statTile("Recurring topic", "prompt", "6 times", Theme.purple, Theme.palePurple)
            }
        case "coach":
            VStack(alignment: .leading, spacing: Space.sm) {
                HStack(spacing: Space.sm) {
                    Image(systemName: "questionmark.bubble").foregroundStyle(Theme.orange).frame(width: 22)
                    Text("They asked you: “And for a team of 5?” Go back to it.")
                        .font(Theme.font(12, .medium)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(.horizontal, Space.md).padding(.vertical, 8)
                .panel(Radius.lg, fill: Theme.paleOrange)
                HStack(spacing: Space.sm) {
                    statTile("You talk", "58%", "last 10 min", Theme.pink, Theme.palePink)
                    statTile("Pace", "152", "words per minute", Theme.blue, Theme.paleBlue)
                    statTile("Questions", "4", "asked by you", Theme.teal, Theme.paleTeal)
                }
            }
        case "gestures":
            VStack(spacing: 0) {
                gestureRow("ear", HandGesture.orecchio.rawValue, "Answer")
                divider
                gestureRow("hand.point.up.left", HandGesture.fronte.rawValue, "Insight")
                divider
                gestureRow("pencil", HandGesture.bocca.rawValue, "One line / panel")
            }
            .panel()
        case "registro":
            VStack(spacing: 0) {
                bullet("checkmark.circle", "Mark: quote by Friday", "commitment captured at 10:42", Theme.purple, Theme.palePurple)
                divider
                bullet("number", "“40% of small businesses already use AI”", "confirmed · official statistics", Theme.teal, Theme.paleTeal)
                divider
                bullet("envelope", "Follow-up email ready", "subject, recap, commitments and signature", Theme.blue, Theme.paleBlue)
            }
            .panel()
        case "face":
            FaceDiagram()
                .padding(Space.md)
                .panel()
        case "note":
            HStack(spacing: Space.sm) {
                fakePill("Save to Granola", "square.and.arrow.up")
                fakePill("Markdown", "arrow.down.doc")
                fakePill("Copy", "doc.on.doc")
            }
        default:
            VStack(alignment: .leading, spacing: Space.md) {
                HStack(spacing: Space.lg) {
                    shortcut("⌃⌥L", "listen")
                    shortcut("⌃⌥Space", "line")
                    shortcut("⌃⌥C", "one line")
                    shortcut("⌃⌥H", "hide")
                }
                HStack(spacing: Space.sm) {
                    Button { openFeatures() } label: {
                        Label("All features", systemImage: "square.grid.3x3")
                    }
                    .buttonStyle(PillStyle(kind: .secondary, compact: true))
                    Button { check.run(state: state) } label: {
                        Label(check.running ? "Checking…" : "Health check", systemImage: "stethoscope")
                    }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                    .disabled(check.running)
                }
                if !check.items.isEmpty {
                    Text(check.summary + " Details are in Settings > General.")
                        .font(Theme.font(12)).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }

    private func bullet(_ icon: String, _ title: String, _ text: String, _ tint: Color, _ fill: Color) -> some View {
        HStack(spacing: Space.md) {
            IconTile(icon: icon, tint: tint, fill: fill, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                Text(text).font(Theme.font(12)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, 10)
    }

    private func miniArea(_ icon: String, _ title: String, _ sample: String, _ tint: Color, _ fill: Color) -> some View {
        HStack(alignment: .top, spacing: Space.md) {
            IconTile(icon: icon, tint: tint, fill: fill, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                Text(sample).font(Theme.font(12)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(Radius.lg)
    }

    private func statTile(_ label: String, _ value: String, _ note: String, _ tint: Color, _ fill: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(Theme.font(11, .medium)).foregroundStyle(tint).lineLimit(1)
            Text(value).font(Theme.display(20)).tracking(Theme.tight(20)).foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(note).font(Theme.font(11)).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).fill(fill))
    }

    private func gestureRow(_ icon: String, _ gesture: String, _ action: String) -> some View {
        HStack(spacing: Space.md) {
            IconTile(icon: icon, tint: Theme.pink, fill: Theme.palePink, size: 28)
            Text(gesture).font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
            Spacer()
            Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted)
            Text(action).font(Theme.font(12, .semibold)).foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, 10)
    }

    private func fakePill(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(Theme.font(12, .semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().strokeBorder(Theme.ink, lineWidth: 1.5))
            .lineLimit(1)
    }

    private func modeChip(_ m: Mode, selected: Bool) -> some View {
        Text(m.rawValue)
            .font(Theme.mono(12))
            .padding(.horizontal, 12).frame(height: 28)
            .foregroundStyle(selected ? Theme.onPrimary : Theme.ink)
            .background(Capsule().fill(selected ? Theme.primary : Theme.card))
            .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.hairline))
    }

    private func shortcut(_ key: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            keycap(key)
            Text(label).font(Theme.font(12)).foregroundStyle(Theme.muted)
        }
    }

    private func keycap(_ text: String) -> some View {
        Text(text)
            .font(Theme.mono(12))
            .padding(.horizontal, 8).frame(height: 26)
            .foregroundStyle(Theme.ink)
            .panel(Radius.sm, stroke: Theme.border, shadow: false)
    }

    private func captionSample(_ who: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Space.sm) {
            Text(who == "You" ? "ME" : "TH")
                .font(Theme.mono(9))
                .foregroundStyle(who == "You" ? Theme.accent : Theme.blue)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                    .fill(who == "You" ? Theme.accentSoft : Theme.paleBlue))
            VStack(alignment: .leading, spacing: 1) {
                Text(who).font(Theme.font(12, .bold)).foregroundStyle(Theme.ink)
                Text(text).font(Theme.font(13)).foregroundStyle(Theme.soft).lineLimit(1)
            }
        }
    }
}

