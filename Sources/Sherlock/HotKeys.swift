import Carbon
import Foundation

/// Scorciatoie globali: funzionano anche quando in primo piano c'è Zoom, Meet o Teams.
final class HotKeyCenter {
    static let shared = HotKeyCenter()
    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef?] = []
    private var installed = false
    /// id delle scorciatoie che macOS ha rifiutato (combinazione già usata da un'altra app)
    private(set) var failed: [UInt32] = []

    func register(keyCode: Int, modifiers: Int, id: UInt32, handler: @escaping () -> Void) {
        if !installed { install() }
        handlers[id] = handler
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x5355_4747), id: id) // 'SUGG'
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        if status != 0 {
            failed.append(id)
            Log.write("shortcut \(id) not registered: \(status)")
        }
        refs.append(ref)
    }

    fileprivate func fire(_ id: UInt32) {
        handlers[id]?()
    }

    private func install() {
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            let id = hotKeyID.id
            DispatchQueue.main.async { HotKeyCenter.shared.fire(id) }
            return OSStatus(0)
        }, 1, &spec, nil, nil)
    }
}
