import AppKit
import SwiftUI
import Carbon
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = AppState()
    private lazy var engine = Engine(state: state)
    private var panel: OverlayPanel?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private let settingsModel = SettingsModel()
    private var reportWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()
    private var fullFrame: NSRect?
    // scudo condivisione: cosa ho cambiato io, per rimetterlo com'era
    private var shieldHid = false
    private var shieldCompacted = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        Log.write("Sherlock starting, macOS \(ProcessInfo.processInfo.operatingSystemVersionString), Claude Code: \(ClaudeCode.resolvePath() ?? "not found")")
        Profile.ensure()
        setupMainMenu()

        let ui = UIActions(
            openSettings: { [weak self] in self?.openSettings() },
            close: { [weak self] in self?.panel?.orderOut(nil) },
            minimize: { [weak self] in self?.state.compact = true },
            zoom: { [weak self] in self?.toggleZoom() },
            toggleCompact: { [weak self] in self?.state.compact.toggle() },
            showReport: { [weak self] in self?.showReport() },
            relaunch: { AppDelegate.relaunch() },
            openFeatures: { [weak self] in self?.menuFeatures() }
        )
        engine.onReportStarted = { [weak self] in self?.showReport() }
        engine.onShield = { [weak self] sharing, mode in self?.applyShield(sharing: sharing, mode: mode) }

        let p = OverlayPanel(rootView: OverlayRoot(state: state, engine: engine, ui: ui))
        if UserDefaults.standard.integer(forKey: "layoutVersion") < 8 {
            UserDefaults.standard.removeObject(forKey: "panelFrame")
            UserDefaults.standard.set(8, forKey: "layoutVersion")
        }
        if let saved = UserDefaults.standard.string(forKey: "panelFrame") {
            p.setFrame(NSRectFromString(saved), display: false)
        } else if let screen = NSScreen.main {
            let f = screen.visibleFrame
            let h = min(880, f.height - 40)
            p.setFrame(NSRect(x: f.maxX - 450, y: f.maxY - h - 10, width: 430, height: h), display: false)
        }
        panel = p
        if state.compact { applyCompact(true) }
        p.orderFrontRegardless()

        NotificationCenter.default.publisher(for: NSWindow.didEndLiveResizeNotification, object: p)
            .merge(with: NotificationCenter.default.publisher(for: NSWindow.didMoveNotification, object: p))
            .sink { [weak self] _ in self?.rememberFrame() }
            .store(in: &cancellables)

        applyAppearance(state.appearance)
        applyWindowMode(state.windowMode)
        state.$windowMode
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] value in self?.applyWindowMode(value) }
            .store(in: &cancellables)
        applyUndetectable(state.undetectable)
        state.$undetectable
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] value in self?.applyUndetectable(value) }
            .store(in: &cancellables)
        state.$appearance
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] value in self?.applyAppearance(value) }
            .store(in: &cancellables)

        state.$compact
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] compact in self?.applyCompact(compact) }
            .store(in: &cancellables)

        setupStatusItem()
        setupHotKeys()

        if ClaudeCode.resolvePath() == nil {
            state.status = "Claude Code not found. Install it and log in (see README), then reopen the app."
            openSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        rememberFrame()
        if state.listening { engine.stop() }
    }

    // MARK: modalità una riga (8)

    private func rememberFrame() {
        guard let panel, !state.compact, !state.zoomed else { return }
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: "panelFrame")
    }

    private func applyCompact(_ compact: Bool) {
        guard let panel else { return }
        if compact {
            if state.zoomed, let before = frameBeforeZoom {
                fullFrame = before
                state.zoomed = false
            } else {
                fullFrame = panel.frame
            }
            panel.minSize = NSSize(width: 360, height: 36)
            let screen = panel.screen ?? NSScreen.main
            if let f = screen?.visibleFrame {
                let w: CGFloat = min(640, f.width - 40), h: CGFloat = 40
                // Subito sotto la webcam: leggi e intanto guardi in camera.
                let target = NSRect(x: f.midX - w / 2, y: f.maxY - h - 6, width: w, height: h)
                // un giro di ciclo dopo: SwiftUI ha già cambiato vista
                DispatchQueue.main.async { panel.setFrame(target, display: true, animate: false) }
            }
        } else {
            panel.minSize = NSSize(width: 380, height: 560)
            let saved = UserDefaults.standard.string(forKey: "panelFrame").map(NSRectFromString)
            var target = fullFrame ?? saved
            if target == nil || (target?.height ?? 0) < 560, let f = (panel.screen ?? NSScreen.main)?.visibleFrame {
                let h = min(880, f.height - 40)
                target = NSRect(x: f.maxX - 450, y: f.maxY - h - 10, width: 430, height: h)
            }
            if let target {
                DispatchQueue.main.async { panel.setFrame(target, display: true, animate: true) }
            }
        }
    }

    // MARK: invisibilità nella condivisione schermo

    private func applyUndetectable(_ on: Bool) {
        let mode: NSWindow.SharingType = on ? .none : .readOnly
        panel?.sharingType = mode
        settingsWindow?.sharingType = mode
        reportWindow?.sharingType = mode
        Log.write("hidden from screen sharing: \(on)")
    }

    static func relaunch() {
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open \"\(path)\""]
        try? p.run()
        NSApp.terminate(nil)
    }

    // MARK: scudo condivisione (idea da Call.md)

    /// Mentre condividi lo schermo: nasconde il pannello o lo riduce a una riga, e a fine condivisione lo rimette com'era.
    private func applyShield(sharing: Bool, mode: String) {
        guard let panel else { return }
        if sharing {
            if mode == "nascondi", panel.isVisible {
                panel.orderOut(nil)
                shieldHid = true
            } else if mode == "riga", !state.compact {
                state.compact = true
                shieldCompacted = true
            }
        } else {
            if shieldHid {
                panel.orderFrontRegardless()
                shieldHid = false
            }
            if shieldCompacted {
                state.compact = false
                shieldCompacted = false
            }
        }
    }

    // MARK: tipo di finestra

    /// "sopra": pannello sopra a tutto, anche alla call a schermo intero, senza icona nel Dock.
    /// "normale": finestra come le altre, con icona nel Dock e nel Cmd-Tab.
    private func applyWindowMode(_ mode: String) {
        guard let panel else { return }
        if mode == "normale" {
            panel.level = .normal
            panel.isFloatingPanel = false
            panel.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.level = .statusBar
            panel.isFloatingPanel = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            NSApp.setActivationPolicy(.accessory)
            panel.orderFrontRegardless()
        }
        Log.write("window: \(mode == "normale" ? "normal" : "always on top")")
    }

    /// Clic sull'icona nel Dock (finestra normale): riapre il pannello.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        state.compact = false
        panel?.makeKeyAndOrderFront(nil)
        return true
    }

    // MARK: aspetto chiaro o scuro

    private func applyAppearance(_ value: String) {
        switch value {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }

    // MARK: massimizza (semaforo verde)

    private var frameBeforeZoom: NSRect?

    private func toggleZoom() {
        guard let panel else { return }
        if state.compact { state.compact = false }
        if state.zoomed, let before = frameBeforeZoom {
            panel.setFrame(before, display: true, animate: true)
            state.zoomed = false
        } else if let f = (panel.screen ?? NSScreen.main)?.visibleFrame {
            frameBeforeZoom = panel.frame
            panel.setFrame(f.insetBy(dx: 8, dy: 8), display: true, animate: true)
            state.zoomed = true
        }
    }

    // MARK: scorciatoie

    private func setupHotKeys() {
        let mods = controlKey | optionKey
        HotKeyCenter.shared.register(keyCode: kVK_ANSI_L, modifiers: mods, id: 1) { [weak self] in
            self?.engine.toggleListening()
        }
        HotKeyCenter.shared.register(keyCode: kVK_Space, modifiers: mods, id: 2) { [weak self] in
            self?.engine.analyze()
        }
        HotKeyCenter.shared.register(keyCode: kVK_ANSI_H, modifiers: mods, id: 3) { [weak self] in
            self?.togglePanel()
        }
        HotKeyCenter.shared.register(keyCode: kVK_ANSI_C, modifiers: mods, id: 4) { [weak self] in
            self?.state.compact.toggle()
        }
    }

    // MARK: barra dei menu

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let img = Bundle.main.image(forResource: "MenuBarIcon") {
            img.size = NSSize(width: 18, height: 18)
            img.isTemplate = true
            item.button?.image = img
        } else {
            item.button?.image = NSImage(systemSymbolName: "theatermasks", accessibilityDescription: "Sherlock")
        }
        let menu = NSMenu()
        // in ordine d'uso: apri, lavora in sessione, dopo, sistema
        let open = makeItem("Open Sherlock", #selector(menuOpen), "macwindow")
        open.keyEquivalent = "o"
        menu.addItem(open)
        menu.addItem(makeItem("Hide the panel", #selector(menuHide), "eye.slash"))
        menu.addItem(.separator())
        menu.addItem(makeItem("Start or stop listening", #selector(menuToggleListening), "mic"))
        menu.addItem(makeItem("Suggest now", #selector(menuAnalyze), "sparkles"))
        menu.addItem(makeItem("One-line mode", #selector(menuCompact), "rectangle.compress.vertical"))
        menu.addItem(.separator())
        menu.addItem(makeItem("End-of-session report", #selector(menuReport), "doc.text"))
        menu.addItem(makeItem("Open the sessions folder", #selector(menuSessions), "folder"))
        menu.addItem(.separator())
        menu.addItem(makeItem("Discover Sherlock", #selector(menuGuide), "graduationcap"))
        menu.addItem(makeItem("All features…", #selector(menuFeatures), "square.grid.3x3"))
        menu.addItem(makeItem("Health check…", #selector(menuCheck), "stethoscope"))
        menu.addItem(makeItem("Settings…", #selector(menuSettings), "gearshape"))
        menu.addItem(makeItem("Diagnostic log", #selector(menuLog), "list.bullet.rectangle"))
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
    }

    private func makeItem(_ title: String, _ action: Selector, _ symbol: String? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        // icone minimali a contorno, monocromatiche come le voci di sistema
        if let symbol, let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            i.image = img.withSymbolConfiguration(cfg) ?? img
        }
        return i
    }

    @objc private func menuToggleListening() { engine.toggleListening() }
    @objc private func menuAnalyze() { engine.analyze() }
    @objc private func menuTogglePanel() { togglePanel() }

    /// Riapre il pannello intero, in primo piano, anche se era nascosto o ridotto a una riga.
    @objc private func menuOpen() {
        state.compact = false
        NSApp.activate(ignoringOtherApps: true)
        panel?.orderFrontRegardless()
        panel?.makeKey()
    }

    @objc private func menuHide() { panel?.orderOut(nil) }
    @objc private func menuCompact() { state.compact.toggle() }
    @objc private func menuReport() { engine.makeReport(); showReport() }
    @objc private func menuSettings() { openSettings() }

    @objc private func menuFeatures() {
        settingsModel.section = .funzioni
        openSettings()
    }

    /// Apre le Impostazioni su Generale e lancia il controllo di tutte le funzioni.
    @objc private func menuCheck() {
        settingsModel.section = .generale
        openSettings()
        SelfCheck.shared.run(state: state)
    }
    @objc private func menuSessions() { SessionLog.openFolder() }
    @objc private func menuLog() { Log.open() }
    @objc private func menuGuide() {
        if state.compact { state.compact = false }
        state.onboardingStep = 0
        panel?.orderFrontRegardless()
    }

    private func togglePanel() {
        guard let panel else { return }
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    // MARK: finestre

    private func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 640),
                             styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Settings"
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.minSize = NSSize(width: 720, height: 520)
            w.contentView = NSHostingView(rootView: SettingsView(engine: engine, state: state, model: settingsModel))
            w.isReleasedWhenClosed = false
            w.sharingType = state.undetectable ? .none : .readOnly
            w.center()
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showReport() {
        if reportWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 640),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            w.title = "After the show"
            w.titlebarAppearsTransparent = true
            w.contentView = NSHostingView(rootView: ReportView(state: state, engine: engine))
            w.isReleasedWhenClosed = false
            w.sharingType = state.undetectable ? .none : .readOnly
            w.center()
            reportWindow = w
        }
        reportWindow?.orderFrontRegardless()
    }

    // Menu Modifica: senza, Cmd+V non incolla nei campi di testo di un'app senza Dock.
    private func setupMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "Quit Sherlock",
                                   action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        edit.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        NSApp.mainMenu = main
    }
}
