import Foundation
import AppKit

/// Registro diagnostico: ~/Library/Logs/Sherlock/sherlock.log
/// Serve a capire dove si ferma la catena audio > trascrizione > Claude.
enum Log {
    private static let queue = DispatchQueue(label: "sherlock.log")
    static var folder: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Sherlock", isDirectory: true)
    }
    static var file: URL { folder.appendingPathComponent("sherlock.log") }

    static func write(_ message: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let line = "\(stamp)  \(message)\n"
        queue.async {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let h = try? FileHandle(forWritingTo: file) {
                h.seekToEndOfFile()
                h.write(Data(line.utf8))
                try? h.close()
            } else {
                try? line.write(to: file, atomically: true, encoding: .utf8)
            }
        }
    }

    static func open() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: file.path) { write("log created") }
        queue.async {
            DispatchQueue.main.async {
                NSWorkspace.shared.open([file],
                                        withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Console.app"),
                                        configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
            }
        }
    }
}
