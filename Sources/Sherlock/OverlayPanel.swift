import AppKit
import SwiftUI

/// Pannello sempre in primo piano, che non ruba il focus alla call
/// e chiede al sistema di essere escluso dalla condivisione schermo.
final class OverlayPanel: NSPanel {
    init<V: View>(rootView: V) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 430, height: 860),
                   styleMask: [.titled, .resizable, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar                    // sopra anche a Zoom a schermo intero
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        sharingType = .none                   // esclusione dalla cattura schermo (vedi LEGGIMI)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        minSize = NSSize(width: 380, height: 560)
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        let host = NSHostingView(rootView: rootView)
        host.sizingOptions = []   // la finestra decide la sua misura: niente minimi imposti da SwiftUI
        contentView = host
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
    }
}

/// Azioni che riguardano le finestre, gestite dall'AppDelegate.
struct UIActions {
    let openSettings: () -> Void
    let close: () -> Void          // semaforo rosso: nasconde il pannello
    let minimize: () -> Void       // semaforo giallo: riduce a una riga
    let zoom: () -> Void           // semaforo verde: massimizza o ripristina
    let toggleCompact: () -> Void
    let showReport: () -> Void
    let relaunch: () -> Void
    /// apre la pagina "Tutte le funzioni" nelle Impostazioni
    var openFeatures: () -> Void = {}
}

/// Radice del pannello: bento completo oppure striscia compatta (8).
struct OverlayRoot: View {
    @ObservedObject var state: AppState
    let engine: Engine
    let ui: UIActions

    var body: some View {
        Group {
            if state.compact {
                CompactView(state: state, engine: engine, ui: ui)
            } else {
                StageView(state: state, engine: engine, ui: ui)
            }
        }
        .tint(Theme.accent)
        .ignoresSafeArea()
    }
}
