import AppKit
import SwiftUI

/// Termometro dichiarato: sta nell'area fissa in alto, sotto la carta profilo.
/// Al posto di leggere i volti, propone una domanda breve all'aula e raccoglie le risposte date volontariamente.
struct ThermoBar: View {
    @ObservedObject var state: AppState
    let engine: Engine

    private var trend: String {
        guard let last = state.thermoLast, let prev = state.thermoPrev else { return "" }
        if last > prev + 0.2 { return "arrow.up.right" }
        if last < prev - 0.2 { return "arrow.down.right" }
        return "arrow.right"
    }

    private static func fmt(_ v: Double) -> String {
        String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }

    private var topWords: [String] {
        var counts: [String: Int] = [:]
        for w in state.thermoWords { counts[w, default: 0] += 1 }
        return counts.sorted { $0.value > $1.value }.prefix(3).map { $0.key }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.sm) {
                IconTile(icon: "thermometer.medium", tint: Theme.orange, fill: Theme.paleOrange, size: 24)
                Text("THERMOMETER").font(Theme.mono(10)).tracking(0.6).foregroundStyle(Theme.muted)
                if let t = state.thermoLast {
                    Text("\(Self.fmt(t))/5").font(Theme.display(15)).tracking(Theme.tight(15)).foregroundStyle(Theme.ink)
                    if !trend.isEmpty {
                        Image(systemName: trend).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.muted)
                    }
                    Text("\(state.thermoCount) answers").font(Theme.font(11)).foregroundStyle(Theme.muted).lineLimit(1)
                } else if state.thermoWords.isEmpty {
                    Text("no reading yet").font(Theme.font(11)).foregroundStyle(Theme.muted)
                }
                ForEach(topWords, id: \.self) { w in Tag(text: w) }
                Spacer(minLength: 0)
                if state.thermoQuestion == nil && !state.thermoCollecting {
                    Button("Ask the room") { engine.bench.suggestThermo() }
                        .buttonStyle(PillStyle(kind: .tertiary, compact: true))
                        .help("A quick question to check how the room is doing")
                }
            }

            if let q = state.thermoQuestion {
                if state.thermoCollecting {
                    collecting(q)
                } else {
                    HStack(alignment: .center, spacing: Space.sm) {
                        Text(q.text).font(Theme.font(13, .medium)).foregroundStyle(Theme.ink)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Space.xs)
                        CopyButton(state: state, engine: engine, text: q.text, key: "thermo")
                        Button("I asked it") { engine.bench.thermoAsked() }
                            .buttonStyle(PillStyle(kind: .primary, compact: true))
                        Button { engine.bench.dismissThermo() } label: { Image(systemName: "xmark") }
                            .buttonStyle(PressStyle())
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.muted)
                            .help("Not now")
                    }
                }
            }
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
    }

    private func collecting(_ q: ThermoQuestion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: Space.sm) {
                ThinkingDots()
                if let until = state.thermoUntil {
                    TimelineView(.periodic(from: Date(), by: 1)) { ctx in
                        let left = max(0, Int(until.timeIntervalSince(ctx.date)))
                        Text("Listening for answers · \(left) s").font(Theme.font(12, .medium)).foregroundStyle(Theme.ink)
                    }
                }
                Spacer()
                Text(q.scale ? "\(state.thermoVotes.count) votes" : "\(state.thermoWords.count) words")
                    .font(Theme.mono(10)).foregroundStyle(Theme.muted)
                Button("Close") { engine.bench.closeThermo() }
                    .buttonStyle(PillStyle(kind: .tertiary, compact: true))
            }
            if q.scale {
                HStack(spacing: 6) {
                    Text("From chat or a show of hands:").font(Theme.font(11)).foregroundStyle(Theme.muted)
                    ForEach(1...5, id: \.self) { n in
                        Button { engine.bench.thermoVote(n) } label: {
                            Text("\(n)").font(Theme.font(12, .bold))
                                .frame(width: 26, height: 24)
                                .foregroundStyle(Theme.ink)
                                .background(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous).fill(Theme.chip))
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
        }
    }
}
