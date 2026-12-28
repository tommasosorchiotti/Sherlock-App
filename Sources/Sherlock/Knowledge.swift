import Foundation
import AppKit
import PDFKit

/// Archivio personale: i tuoi materiali (catalogo moduli, casi, proposte, libri) indicizzati in locale.
/// Ricerca per parole chiave, senza servizi esterni: durante la sessione si pescano gli estratti più vicini a quanto si sta dicendo.
struct Snippet {
    let source: String
    let text: String
}

private struct Chunk {
    let source: String
    let text: String
    let tf: [String: Int]
}

final class KnowledgeBase {
    private var chunks: [Chunk] = []
    private var df: [String: Int] = [:]
    private let lock = NSLock()

    func reindex(folder: URL, completion: @escaping (Int, Int) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let fm = FileManager.default
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            var newChunks: [Chunk] = []
            var files = 0
            if let en = fm.enumerator(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for case let url as URL in en {
                    guard let text = TextExtractor.text(from: url), !text.isEmpty else { continue }
                    files += 1
                    for c in Self.split(text) {
                        newChunks.append(Chunk(source: url.lastPathComponent, text: c, tf: Terms.frequencies(c)))
                    }
                    if newChunks.count > 30_000 { break }
                }
            }
            var newDF: [String: Int] = [:]
            for c in newChunks {
                for t in c.tf.keys { newDF[t, default: 0] += 1 }
            }
            self.lock.lock()
            self.chunks = newChunks
            self.df = newDF
            self.lock.unlock()
            let count = newChunks.count
            DispatchQueue.main.async { completion(files, count) }
        }
    }

    func search(_ query: String, k: Int = 4) -> [Snippet] {
        let q = Set(Terms.frequencies(query).keys)
        lock.lock()
        let cs = chunks
        let d = df
        lock.unlock()
        guard !q.isEmpty, !cs.isEmpty else { return [] }

        let n = Double(cs.count)
        var scored: [(Double, Int, Chunk)] = []
        for c in cs {
            var score = 0.0
            var hits = 0
            for t in q {
                if let f = c.tf[t] {
                    hits += 1
                    score += (1 + log(Double(f))) * log(1 + n / Double(d[t] ?? 1))
                }
            }
            if hits >= 2 { scored.append((score, hits, c)) }
        }
        scored.sort { $0.0 > $1.0 }
        var seen = Set<String>()
        var out: [Snippet] = []
        for s in scored {
            let key = s.2.source + String(s.2.text.prefix(40))
            if seen.contains(key) { continue }
            seen.insert(key)
            out.append(Snippet(source: s.2.source, text: s.2.text))
            if out.count == k { break }
        }
        return out
    }

    private static func split(_ text: String, size: Int = 700) -> [String] {
        let paras = text.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var out: [String] = []
        var cur = ""
        for p in paras {
            if p.count > size * 2 {
                if !cur.isEmpty { out.append(cur); cur = "" }
                var rest = Substring(p)
                while rest.count > size {
                    out.append(String(rest.prefix(size)))
                    rest = rest.dropFirst(size)
                }
                cur = String(rest)
                continue
            }
            if cur.count + p.count > size, !cur.isEmpty {
                out.append(cur)
                cur = ""
            }
            cur += (cur.isEmpty ? "" : "\n") + p
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}

enum TextExtractor {
    static let supported: Set<String> = ["txt", "md", "csv", "pdf", "docx", "rtf"]

    static func text(from url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        guard supported.contains(ext) else { return nil }
        switch ext {
        case "txt", "md", "csv":
            if let s = try? String(contentsOf: url, encoding: .utf8) { return s }
            return try? String(contentsOf: url, encoding: .isoLatin1)
        case "pdf":
            return PDFDocument(url: url)?.string
        case "docx":
            return try? NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.officeOpenXML],
                documentAttributes: nil).string
        case "rtf":
            return try? NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil).string
        default:
            return nil
        }
    }
}

enum Terms {
    static let stop: Set<String> = [
        "anche", "come", "cosa", "così", "dalla", "dalle", "dagli", "dallo", "della", "delle", "degli",
        "dello", "nella", "nelle", "negli", "nello", "sulla", "sulle", "sugli", "sullo", "alla", "alle",
        "agli", "allo", "questo", "questa", "questi", "queste", "quello", "quella", "quelli", "quelle",
        "sono", "siamo", "siete", "hanno", "abbiamo", "avete", "essere", "avere", "fare", "faccio",
        "fatto", "fanno", "perché", "perche", "quando", "quindi", "però", "pero", "molto", "molti",
        "tutto", "tutti", "tutta", "tutte", "allora", "ancora", "sempre", "dove", "mentre", "oppure",
        "ogni", "altro", "altri", "altra", "altre", "stato", "stata", "stati", "sarà", "sarebbe",
        "viene", "vuol", "dire", "detto", "dice", "cioè", "cioe", "tipo", "proprio", "magari", "niente",
        "nulla", "qualche", "qualcosa", "senza", "sopra", "sotto", "dopo", "prima", "fino", "verso",
        "circa", "pure", "solo", "invece", "infatti", "comunque", "insomma", "diciamo", "volta",
        "volte", "punto", "parte", "modo", "cose", "bene", "grazie", "okay", "vero", "certo", "adesso",
        "oggi", "domani", "ieri", "anni", "anno", "poco", "posso", "puoi", "può", "devo", "deve",
        "abbia", "fosse", "ecco", "sì", "sapere", "vedere", "andare", "stesso", "stessa",
        "with", "that", "this", "have", "from", "they", "will", "what", "your", "about", "there",
        "their", "would", "which", "just", "like", "were", "been", "when", "then", "than", "them",
        "these", "those", "some", "could", "should", "into", "over", "also", "very", "much", "more",
        "most", "other", "only", "really", "think", "know", "going", "want", "need", "make", "made",
        "said", "says", "thing", "things", "yeah", "okay", "right", "well", "because", "where", "while",
        "here", "does", "doing", "done", "being", "after", "before", "again", "still", "every", "maybe",
        "something", "anything", "nothing", "actually", "basically", "kind", "sort", "thanks", "today"
    ]

    static func tokens(_ s: String) -> [String] {
        s.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count >= 4 && !stop.contains($0) }
    }

    static func frequencies(_ s: String) -> [String: Int] {
        var f: [String: Int] = [:]
        for t in tokens(s) { f[t, default: 0] += 1 }
        return f
    }

    static func top(_ texts: [String], k: Int, minCount: Int = 3) -> [String] {
        var f: [String: Int] = [:]
        for t in texts { for w in tokens(t) { f[w, default: 0] += 1 } }
        return f.filter { $0.value >= minCount }
            .sorted { $0.value > $1.value }
            .prefix(k)
            .map { $0.key }
    }
}
