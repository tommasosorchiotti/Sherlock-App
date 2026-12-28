import AppKit

@main
struct SherlockMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // no Dock icon and no Cmd-Tab (see Settings > Window)
        app.run()
    }
}
