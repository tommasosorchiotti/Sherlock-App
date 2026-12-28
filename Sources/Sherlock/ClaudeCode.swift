import Foundation
import Security

/// Motore: Claude Code in modalità non interattiva (claude -p), autenticato con il tuo abbonamento.
/// Nessuna chiave API: le variabili ANTHROPIC_API_KEY vengono rimosse dall'ambiente del processo.
enum ClaudeCodeError: LocalizedError {
    case notFound
    case failed(String)
    case timeout

    var errorDescription: String? {
        switch self {
        case .notFound:
            return "Claude Code not found. Install it (see README) or set its path in Settings."
        case .failed(let message):
            return message
        case .timeout:
            return "Claude Code did not answer in time."
        }
    }
}

struct ClaudeRequest {
    var model: String
    var system: String
    var prompt: String
    var allowedTools: [String] = []
    var maxTurns: Int = 1
    var allowMCP = false
    var timeout: TimeInterval = 90
}

final class TextAccumulator {
    private var text = ""
    private let lock = NSLock()

    @discardableResult
    func append(_ chunk: String) -> String {
        lock.lock(); defer { lock.unlock() }
        text += chunk
        return text
    }

    var value: String {
        lock.lock(); defer { lock.unlock() }
        return text
    }
}

enum ClaudeCode {
    private static var cachedPath: String?
    private static var cachedShellPATH: String?
    private static let lock = NSLock()

    /// Strumenti che il suggeritore non deve mai usare: niente file, niente comandi.
    private static let blockedTools = ["Bash", "Edit", "Write", "Read", "Glob", "Grep",
                                       "NotebookEdit", "Task", "TodoWrite", "WebFetch"]

    static func resolvePath() -> String? {
        let fm = FileManager.default
        let custom = Prefs.claudePath.trimmingCharacters(in: .whitespaces)
        if !custom.isEmpty {
            let p = (custom as NSString).expandingTildeInPath
            return fm.isExecutableFile(atPath: p) ? p : nil
        }
        lock.lock()
        let cached = cachedPath
        lock.unlock()
        if let cached, fm.isExecutableFile(atPath: cached) { return cached }

        // 1. La copia che usa il Terminale (shell interattiva: carica anche nvm e .zshrc)
        var found: String?
        if let out = shell("command -v claude", interactive: true) {
            let path = out.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .last(where: { $0.hasPrefix("/") })
            if let path, fm.isExecutableFile(atPath: path) { found = path }
        }

        // 2. In mancanza, le posizioni abituali
        let home = NSHomeDirectory()
        let candidates = [
            "\(home)/.local/bin/claude",
            "\(home)/.claude/local/claude",
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
            "\(home)/.npm-global/bin/claude",
            "\(home)/.bun/bin/claude"
        ]
        if found == nil {
            found = candidates.first { fm.isExecutableFile(atPath: $0) }
        }
        Log.write("Claude Code chosen: \(found ?? "none")")
        lock.lock()
        cachedPath = found
        lock.unlock()
        return found
    }

    static func shell(_ command: String, interactive: Bool = false) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = [interactive ? "-ilc" : "-lc", command]
        p.standardInput = FileHandle.nullDevice
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)
    }

    private static func environment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "ANTHROPIC_API_KEY")   // usa l'abbonamento, non l'API
        env.removeValue(forKey: "ANTHROPIC_AUTH_TOKEN")
        // Token a lunga durata creato con "claude setup-token" (facoltativo)
        if let token = TokenStore.load(), !token.isEmpty {
            env["CLAUDE_CODE_OAUTH_TOKEN"] = token
        }

        lock.lock()
        var shellPath = cachedShellPATH
        lock.unlock()
        if shellPath == nil {
            shellPath = shell("echo $PATH", interactive: true)?
                .split(separator: "\n").map(String.init).last(where: { $0.contains("/bin") })?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            lock.lock()
            cachedShellPATH = shellPath
            lock.unlock()
        }
        let home = NSHomeDirectory()
        var parts = (shellPath ?? env["PATH"] ?? "").split(separator: ":").map(String.init)
        for extra in ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        where !parts.contains(extra) {
            parts.append(extra)
        }
        env["PATH"] = parts.joined(separator: ":")
        return env
    }

    /// Esegue una richiesta. onText riceve il testo accumulato man mano che arriva.
    /// false se la versione installata di Claude Code non conosce --no-session-persistence
    private static var noPersistence = true

    /// Esegue una richiesta senza salvare la sessione nella cronologia di Claude Code
    /// (come fa Call.md): altrimenti ogni battuta di Sherlock diventa una conversazione salvata.
    static func run(_ r: ClaudeRequest, onText: ((String) -> Void)? = nil) async throws -> String {
        do {
            return try await runOnce(r, noPersist: noPersistence, onText: onText)
        } catch {
            guard noPersistence, error.localizedDescription.contains("session-persistence") else { throw error }
            noPersistence = false
            Log.write("Claude Code does not know --no-session-persistence: continuing without it")
            return try await runOnce(r, noPersist: false, onText: onText)
        }
    }

    private static func runOnce(_ r: ClaudeRequest, noPersist: Bool, onText: ((String) -> Void)?) async throws -> String {
        guard let path = resolvePath() else { throw ClaudeCodeError.notFound }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        var args = ["-p",
                    "--output-format", "stream-json",
                    "--verbose",
                    "--include-partial-messages",
                    "--model", r.model,
                    "--system-prompt", r.system,
                    "--max-turns", String(r.maxTurns)]
        if !r.allowedTools.isEmpty {
            args += ["--allowedTools", r.allowedTools.joined(separator: ",")]
        }
        let blocked = blockedTools.filter { !r.allowedTools.contains($0) }
        args += ["--disallowedTools", blocked.joined(separator: ",")]
        if !r.allowMCP && Prefs.fastStart {
            args.append("--strict-mcp-config") // non carica server MCP: avvio più rapido
        }
        if noPersist { args.append("--no-session-persistence") }
        process.arguments = args
        process.environment = environment()
        Profile.ensure()
        process.currentDirectoryURL = Profile.folder

        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr

        let errBox = TextAccumulator()
        stderr.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if !d.isEmpty { errBox.append(String(decoding: d, as: UTF8.self)) }
        }

        try process.run()
        stdin.fileHandleForWriting.write(Data(r.prompt.utf8))
        try? stdin.fileHandleForWriting.close()

        let timeout = r.timeout
        let timer = Task {
            try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            if process.isRunning { process.terminate() }
        }

        var full = ""
        var gotDeltas = false
        var resultText: String?
        var resultError: String?

        do {
            for try await line in stdout.fileHandleForReading.bytes.lines {
                guard let data = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let type = obj["type"] as? String else { continue }
                switch type {
                case "stream_event":
                    if let ev = obj["event"] as? [String: Any],
                       ev["type"] as? String == "content_block_delta",
                       let delta = ev["delta"] as? [String: Any],
                       delta["type"] as? String == "text_delta",
                       let t = delta["text"] as? String {
                        gotDeltas = true
                        full += t
                        onText?(full)
                    }
                case "assistant":
                    if !gotDeltas,
                       let msg = obj["message"] as? [String: Any],
                       let content = msg["content"] as? [[String: Any]] {
                        for c in content where c["type"] as? String == "text" {
                            if let t = c["text"] as? String {
                                full += t
                                onText?(full)
                            }
                        }
                    }
                case "result":
                    if (obj["is_error"] as? Bool) == true {
                        resultError = (obj["result"] as? String) ?? (obj["subtype"] as? String) ?? "error"
                    } else {
                        resultText = obj["result"] as? String
                    }
                default:
                    break
                }
            }
        } catch {
            // il flusso si è chiuso: valutiamo sotto cosa è arrivato
        }

        timer.cancel()
        process.waitUntilExit()
        stderr.fileHandleForReading.readabilityHandler = nil

        let output = (resultText?.isEmpty == false) ? resultText! : full
        if !output.isEmpty {
            // Claude Code a volte restituisce l'errore di login come se fosse una risposta.
            if looksLikeAuthError(output) { throw ClaudeCodeError.failed(friendly(output)) }
            return output
        }
        if let e = resultError { throw ClaudeCodeError.failed(friendly(e)) }
        if process.terminationReason == .uncaughtSignal { throw ClaudeCodeError.timeout }
        let err = errBox.value
        throw ClaudeCodeError.failed(friendly(err.isEmpty
            ? "No answer from Claude Code (exit code \(process.terminationStatus))."
            : err))
    }

    static func looksLikeAuthError(_ s: String) -> Bool {
        let l = s.lowercased()
        guard s.count < 400 else { return false }
        let oauthExpired = l.contains("oauth") && (l.contains("expired") || l.contains("revoked") || l.contains("401"))
        return l.contains("failed to authenticate") || oauthExpired
            || l.contains("please run /login") || l.contains("invalid api key")
            || l.contains("not logged in")
    }

    static func friendly(_ s: String) -> String {
        let l = s.lowercased()
        if l.contains("not logged") || l.contains("login") || l.contains("authenticat")
            || l.contains("oauth") || l.contains("api key") {
            return "Your Claude Code login has expired. Open Terminal, type claude, then /login and sign in with your account. Then try again."
        }
        if l.contains("usage limit") || l.contains("rate limit") || l.contains("limit reached") {
            return "You have reached your plan's usage limit. Try again when it resets."
        }
        if l.contains("unknown option") || l.contains("unknown argument") {
            return "Your Claude Code version does not recognise an option. Update it with: claude update. Details: \(s.prefix(160))"
        }
        return String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(240))
    }
}


/// Token di Claude Code (claude setup-token) conservato nel Portachiavi.
enum TokenStore {
    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.sorchiotti.sherlock",
        kSecAttrAccount as String: "claude-code-oauth-token"
    ]

    static func save(_ value: String) {
        SecItemDelete(base as CFDictionary)
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(v.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> String? {
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
