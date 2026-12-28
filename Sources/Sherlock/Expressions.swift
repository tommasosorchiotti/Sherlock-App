import AppKit
import SwiftUI

// Scheda Espressioni.
// Guida: un volto disegnato che scorre le sette emozioni primarie, con le frecce su cosa osservare.
// Specchio: misure descrittive del TUO volto (sorriso, sopracciglia, sguardo, movimento) dalla camera.
// Gesti: quale funzione attiva ciascun gesto.
// Non analizza il volto di altre persone: l'AI Act vieta di dedurre le emozioni
// in ambito lavorativo e formativo (art. 5, par. 1, lett. f).

struct EmotionGuide {
    let name: String
    let units: String
    let cues: [(String, String)]   // zona, cosa osservare
    // parametri del disegno
    let browHeight: CGFloat    // -1 abbassate, 1 alzate
    let browInner: CGFloat     // -1 parte interna giù, 1 su
    let eyeOpen: CGFloat       // 0.3 socchiusi, 1.6 spalancati
    let mouthCurve: CGFloat    // -1 in giù, 1 in su
    let mouthOpen: CGFloat     // 0 chiusa, 1 aperta
    let mouthWidth: CGFloat    // 0.7 stretta, 1.3 tirata
    let asym: CGFloat          // 0 simmetrica, 1 un angolo solo
    let nose: CGFloat          // 0 normale, 1 arricciato

    static let all: [EmotionGuide] = [
        EmotionGuide(name: "Joy", units: "AU6 + AU12",
                     cues: [("Eyes", "raised cheeks, small wrinkles at the corners of the eyes"),
                            ("Mouth", "corners pulled up and outwards"),
                            ("Eyebrows", "relaxed, slightly lowered by the cheeks")],
                     browHeight: -0.1, browInner: 0, eyeOpen: 0.7, mouthCurve: 1, mouthOpen: 0.25, mouthWidth: 1.25, asym: 0, nose: 0),
        EmotionGuide(name: "Sadness", units: "AU1 + AU4 + AU15",
                     cues: [("Eyebrows", "inner corners raised, forming a triangle"),
                            ("Eyes", "drooping upper eyelids, downcast gaze"),
                            ("Mouth", "corners turned down, chin pushed up")],
                     browHeight: 0, browInner: 1, eyeOpen: 0.75, mouthCurve: -0.8, mouthOpen: 0, mouthWidth: 0.95, asym: 0, nose: 0),
        EmotionGuide(name: "Surprise", units: "AU1 + AU2 + AU5 + AU26",
                     cues: [("Eyebrows", "high and curved, horizontal wrinkles on the forehead"),
                            ("Eyes", "wide open, white visible above the iris"),
                            ("Mouth", "jaw drops, mouth open and relaxed")],
                     browHeight: 1, browInner: 0.3, eyeOpen: 1.6, mouthCurve: 0, mouthOpen: 1, mouthWidth: 0.8, asym: 0, nose: 0),
        EmotionGuide(name: "Fear", units: "AU1 + AU2 + AU4 + AU5 + AU20",
                     cues: [("Eyebrows", "raised and drawn together, an almost straight line"),
                            ("Eyes", "upper eyelids raised, lower eyelids tense"),
                            ("Mouth", "lips stretched horizontally towards the ears")],
                     browHeight: 0.8, browInner: 0.6, eyeOpen: 1.45, mouthCurve: -0.2, mouthOpen: 0.45, mouthWidth: 1.3, asym: 0, nose: 0),
        EmotionGuide(name: "Anger", units: "AU4 + AU5 + AU7 + AU23",
                     cues: [("Eyebrows", "lowered and drawn together, vertical furrow between them"),
                            ("Eyes", "fixed stare, tense eyelids"),
                            ("Mouth", "lips pressed thin, or squared")],
                     browHeight: -1, browInner: -1, eyeOpen: 0.9, mouthCurve: -0.2, mouthOpen: 0, mouthWidth: 0.85, asym: 0, nose: 0.2),
        EmotionGuide(name: "Disgust", units: "AU9 + AU10 + AU15",
                     cues: [("Nose", "wrinkled, creases at the bridge of the nose"),
                            ("Mouth", "upper lip raised"),
                            ("Eyes", "raised cheeks narrowing the eyes")],
                     browHeight: -0.5, browInner: -0.3, eyeOpen: 0.6, mouthCurve: -0.5, mouthOpen: 0.15, mouthWidth: 1, asym: 0, nose: 1),
        EmotionGuide(name: "Contempt", units: "AU14 one-sided",
                     cues: [("Mouth", "only one corner raised and tightened"),
                            ("Face", "asymmetric expression, head sometimes tilted"),
                            ("Eyes", "looking down the nose, relaxed eyelids")],
                     browHeight: 0, browInner: 0, eyeOpen: 0.8, mouthCurve: 0, mouthOpen: 0, mouthWidth: 1, asym: 1, nose: 0)
    ]
}

/// Il volto disegnato. I parametri passano morbidi da un'emozione all'altra.
struct FaceDiagram: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let all = EmotionGuide.all
            let step = 4.5
            let i = Int(t / step) % all.count
            let prev = all[(i + all.count - 1) % all.count]
            let cur = all[i]
            let frac = (t.truncatingRemainder(dividingBy: step)) / 0.7
            let k = CGFloat(min(1, frac))
            let e = 1 - pow(1 - k, 3)   // uscita morbida
            VStack(alignment: .leading, spacing: Space.md) {
                Canvas { g, size in
                    FaceDiagram.draw(g, size: size, a: prev, b: cur, e: e)
                }
                .frame(height: 230)
                HStack(alignment: .firstTextBaseline) {
                    Text(cur.name).font(Theme.display(20)).tracking(Theme.tight(20)).foregroundStyle(Theme.ink)
                    Text(cur.units).font(Theme.mono(10)).foregroundStyle(Theme.muted)
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(0..<all.count, id: \.self) { j in
                            Capsule().fill(j == i ? Theme.primary : Theme.border).frame(width: j == i ? 14 : 5, height: 5)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(0..<cur.cues.count, id: \.self) { j in
                        HStack(alignment: .top, spacing: Space.sm) {
                            Text(cur.cues[j].0.uppercased()).font(Theme.mono(10)).foregroundStyle(Theme.accent)
                                .frame(width: 92, alignment: .leading)
                            Text(cur.cues[j].1).font(Theme.font(13)).foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private static func mix(_ a: CGFloat, _ b: CGFloat, _ e: CGFloat) -> CGFloat { a + (b - a) * e }

    static func draw(_ g: GraphicsContext, size: CGSize, a: EmotionGuide, b: EmotionGuide, e: CGFloat) {
        let ink = Theme.ink
        let cx = size.width / 2
        let cy = size.height / 2 + 4
        let browH = mix(a.browHeight, b.browHeight, e)
        let browIn = mix(a.browInner, b.browInner, e)
        let eyeO = mix(a.eyeOpen, b.eyeOpen, e)
        let curve = mix(a.mouthCurve, b.mouthCurve, e)
        let open = mix(a.mouthOpen, b.mouthOpen, e)
        let width = mix(a.mouthWidth, b.mouthWidth, e)
        let asym = mix(a.asym, b.asym, e)
        let nose = mix(a.nose, b.nose, e)
        let line = StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)

        // volto
        let face = Path(ellipseIn: CGRect(x: cx - 66, y: cy - 88, width: 132, height: 172))
        g.fill(face, with: .color(Theme.cardAlt))
        g.stroke(face, with: .color(ink.opacity(0.8)), style: line)

        // sopracciglia
        for side in [-1.0, 1.0] as [CGFloat] {
            var p = Path()
            let baseY = cy - 40 - browH * 9
            p.move(to: CGPoint(x: cx + side * 12, y: baseY - browIn * 8 + (browH < 0 ? -browH * 3 : 0)))
            p.addQuadCurve(to: CGPoint(x: cx + side * 46, y: baseY + 2 + browIn * 3),
                           control: CGPoint(x: cx + side * 30, y: baseY - 6 - browH * 4))
            g.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        // occhi
        for side in [-1.0, 1.0] as [CGFloat] {
            let h = max(2, 9 * eyeO)
            let r = CGRect(x: cx + side * 29 - 12, y: cy - 20 - h / 2, width: 24, height: h)
            g.stroke(Path(ellipseIn: r), with: .color(ink), style: line)
            g.fill(Path(ellipseIn: CGRect(x: cx + side * 29 - 3.5, y: cy - 23.5, width: 7, height: 7)), with: .color(ink))
        }
        // naso
        var n = Path()
        n.move(to: CGPoint(x: cx - 2, y: cy - 14))
        n.addQuadCurve(to: CGPoint(x: cx - 9, y: cy + 14), control: CGPoint(x: cx - 6, y: cy + 4))
        n.addQuadCurve(to: CGPoint(x: cx + 6, y: cy + 15), control: CGPoint(x: cx, y: cy + 19))
        g.stroke(n, with: .color(ink.opacity(0.7)), style: line)
        if nose > 0.05 {
            for k in 0..<3 {
                var w = Path()
                let y = cy - 12 + CGFloat(k) * 5
                w.move(to: CGPoint(x: cx - 7, y: y))
                w.addLine(to: CGPoint(x: cx + 3, y: y - 2))
                g.stroke(w, with: .color(ink.opacity(0.6 * nose)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }
        // bocca
        let my = cy + 44
        let half = 22 * width
        let leftY = my - curve * 8
        let rightY = my - curve * 8 - asym * 9
        let rightX = cx + half - asym * 3
        var upper = Path()
        upper.move(to: CGPoint(x: cx - half, y: leftY))
        upper.addQuadCurve(to: CGPoint(x: rightX, y: rightY), control: CGPoint(x: cx, y: my + curve * 4 - open * 4 - nose * 4))
        var lower = Path()
        lower.move(to: CGPoint(x: cx - half, y: leftY))
        lower.addQuadCurve(to: CGPoint(x: rightX, y: rightY), control: CGPoint(x: cx, y: my + curve * 10 + open * 22))
        if open > 0.05 {
            g.fill(lower, with: .color(ink.opacity(0.12 * open)))
        }
        g.stroke(upper, with: .color(ink), style: line)
        if open > 0.05 { g.stroke(lower, with: .color(ink), style: line) }

        // frecce: cosa osservare
        let watched = Set(b.cues.map { $0.0 })
        func arrow(_ label: String, from: CGPoint, to: CGPoint, leftSide: Bool) {
            let on = watched.contains(label) || (label == "Mouth" && watched.contains("Face"))
            let color: Color = on ? Theme.accent : Theme.muted.opacity(0.5)
            var p = Path()
            p.move(to: from)
            p.addLine(to: to)
            g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: on ? 1.6 : 1, lineCap: .round, dash: on ? [] : [3, 3]))
            let ang = atan2(to.y - from.y, to.x - from.x)
            var head = Path()
            head.move(to: to)
            head.addLine(to: CGPoint(x: to.x - 7 * cos(ang - 0.45), y: to.y - 7 * sin(ang - 0.45)))
            head.move(to: to)
            head.addLine(to: CGPoint(x: to.x - 7 * cos(ang + 0.45), y: to.y - 7 * sin(ang + 0.45)))
            g.stroke(head, with: .color(color), style: StrokeStyle(lineWidth: on ? 1.6 : 1, lineCap: .round))
            let text = Text(label.uppercased()).font(Theme.mono(10)).foregroundColor(on ? Theme.accent : Theme.muted)
            g.draw(text, at: CGPoint(x: from.x + (leftSide ? -4 : 4), y: from.y), anchor: leftSide ? .trailing : .leading)
        }
        arrow("Eyebrows", from: CGPoint(x: cx - 100, y: cy - 62), to: CGPoint(x: cx - 34, y: cy - 46 - browH * 9), leftSide: true)
        arrow("Eyes", from: CGPoint(x: cx + 100, y: cy - 40), to: CGPoint(x: cx + 44, y: cy - 22), leftSide: false)
        arrow("Nose", from: CGPoint(x: cx + 100, y: cy + 6), to: CGPoint(x: cx + 10, y: cy + 2), leftSide: false)
        arrow("Mouth", from: CGPoint(x: cx - 100, y: cy + 52), to: CGPoint(x: cx - half - 4, y: leftY + 2), leftSide: true)
    }
}

struct ExpressionsTab: View {
    @ObservedObject var state: AppState
    let engine: Engine
    @AppStorage("gesturesOn") private var gesturesOn = false
    @AppStorage("cameraTermsAccepted") private var termsAccepted = false
    @AppStorage("cameraTermsChecked") private var termsChecked = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            VStack(alignment: .leading, spacing: Space.xs) {
                SectionLabel(text: "Expressions")
                Text("Reading a face").font(Theme.display(24)).tracking(Theme.tight(24)).foregroundStyle(Theme.ink)
                Text("A guide to the seven basic expressions, a mirror for your own and gestures to control the app.")
                    .font(Theme.font(13)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: Space.sm) {
                SectionLabel(text: "Guide", trailing: "plays on its own")
                FaceDiagram()
                    .padding(Space.md)
                    .panel()
                Text("An expression never tells you for sure what someone feels: context, culture and personality matter. Use it to ask yourself a question, not to reach a verdict.")
                    .font(Theme.font(11)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }

            if !termsAccepted { termsCard }
            mirrorSection
            gestureSection
        }
    }

    // MARK: condizioni d'uso della camera

    static let terms = [
        "The camera frames only me. Gestures and Mirror do not analyse other people's faces.",
        "Images are processed on the Mac and are never saved or sent.",
        "The Mirror measures visible expressions (smile, eyebrows, gaze, movement). It does not infer emotions.",
        "I will not use these features to assess other people, especially at work or in training."
    ]

    private var termsCard: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            SectionLabel(text: "Before turning on the camera")
            VStack(alignment: .leading, spacing: Space.sm) {
                ForEach(0..<Self.terms.count, id: \.self) { i in
                    HStack(alignment: .top, spacing: Space.sm) {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.accent).padding(.top, 3)
                        Text(Self.terms[i]).font(Theme.font(13)).foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Toggle("I have read these terms and accept them", isOn: $termsChecked)
                    .toggleStyle(.checkbox)
                    .font(Theme.font(13, .medium))
                    .padding(.top, Space.xs)
                Button("Confirm") {
                    termsAccepted = true
                    Log.write("camera terms accepted")
                }
                .buttonStyle(PillStyle(kind: .primary, compact: true))
                .disabled(!termsChecked)
                Text("You can review or revoke them in Settings > Ethics & privacy.")
                    .font(Theme.font(11)).foregroundStyle(Theme.muted)
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(fill: Theme.accentSoft)
        }
    }

    // MARK: Specchio

    private func meter(_ label: String, _ v: Double, _ tint: Color, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(Theme.font(12, .medium)).foregroundStyle(Theme.ink)
                Spacer()
                Text(text).font(Theme.mono(10)).foregroundStyle(Theme.muted)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.chip)
                    Capsule().fill(tint).frame(width: max(3, g.size.width * CGFloat(v)))
                }
            }
            .frame(height: 5)
        }
    }

    private var mirrorSection: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            SectionLabel(text: "Mirror", trailing: state.cameraOn ? "camera on" : nil)
            VStack(alignment: .leading, spacing: Space.md) {
                if state.mirrorOn && state.cameraOn {
                    CameraPreview(session: engine.cam.session)
                        .frame(height: 190)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                        .overlay(alignment: .bottomLeading) {
                            if let gst = state.lastGesture {
                                Text(gst).font(Theme.mono(11)).foregroundStyle(.white)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Capsule().fill(Color.black.opacity(0.55)))
                                    .padding(Space.sm)
                            }
                        }
                    let m = state.mirror
                    if !m.face {
                        Text("I cannot see your face: sit in front of the camera.").font(Theme.font(12)).foregroundStyle(Theme.muted)
                    }
                    meter("Smile", m.smile, Theme.orange, "\(Int(m.smile * 100))")
                    meter("Raised eyebrows", m.brows, Theme.purple, "\(Int(m.brows * 100))")
                    meter("Looking at the camera", m.gaze, Theme.blue, "\(Int(m.gaze * 100))% last minute")
                    meter("Head movement", m.movement, Theme.teal, "\(Int(m.movement * 100))")
                    Text("Values are relative to your usual expression: they need 20-30 seconds to calibrate.")
                        .font(Theme.font(11)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Turn on the camera to see yourself as others see you in a call: smile, eyebrows, gaze at the camera and movement. You can also try the gestures.")
                        .font(Theme.font(12)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                }
                if let err = state.cameraError {
                    Label(err, systemImage: "exclamationmark.triangle").font(Theme.font(12)).foregroundStyle(Theme.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: Space.sm) {
                    Button { engine.toggleMirror() } label: {
                        Label(state.mirrorOn ? "Turn off the Mirror" : "Turn on the Mirror",
                              systemImage: state.mirrorOn ? "video.slash" : "video")
                    }
                    .buttonStyle(PillStyle(kind: state.mirrorOn ? .tertiary : .primary, compact: true))
                    .disabled(!termsAccepted)
                    Spacer()
                }
                Text("It frames only you. Images stay on the Mac and are not saved. Other participants' faces are not analysed.")
                    .font(Theme.font(11)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel()
        }
    }

    // MARK: Gesti

    private func actionBinding(_ g: HandGesture) -> Binding<GestureAction> {
        Binding(
            get: { g.action },
            set: { v in
                UserDefaults.standard.set(v.rawValue, forKey: "gesture." + g.key)
                state.objectWillChange.send()
            })
    }

    private var gestureSection: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            SectionLabel(text: "Gestures", trailing: gesturesOn ? "active while listening" : "off")
            VStack(spacing: 0) {
                HStack {
                    Text("Control the app with a gesture").font(Theme.font(13, .semibold)).foregroundStyle(Theme.ink)
                    Spacer()
                    Toggle("", isOn: $gesturesOn)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                        .disabled(!termsAccepted)
                        .onChange(of: gesturesOn) { _, _ in engine.updateCamera() }
                }
                .padding(Space.md)
                ForEach(HandGesture.allCases) { g in
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                    HStack(spacing: Space.md) {
                        IconTile(icon: g.icon, tint: Theme.accent, fill: Theme.accentSoft, size: 26)
                        Text(g.rawValue).font(Theme.font(13)).foregroundStyle(Theme.ink)
                        Spacer(minLength: Space.sm)
                        Picker("", selection: actionBinding(g)) {
                            ForEach(GestureAction.allCases) { a in Text(a.rawValue).tag(a) }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    .padding(.horizontal, Space.md)
                    .padding(.vertical, 8)
                }
            }
            .panel()
            Text("Hold the gesture still for half a second: you hear a sound and a notice appears at the top. Leave 3.5 seconds between gestures. When not listening you can try them with the Mirror on. The camera can be used alongside Zoom, Meet or Teams.")
                .font(Theme.font(11)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}
