import WidgetKit
import SwiftUI

// Widget "Classifica": primi 3 della settimana (vittorie) e della sfida. Dati dell'app (App Group).
struct LbRow { let name: String; let value: Int; let me: Bool }
struct LbBoard { let rows: [LbRow]; let myRank: Int? }

struct LbEntry: TimelineEntry {
    let date: Date
    let title, winsLabel, game, empty: String
    let wins, ch: LbBoard
    let follow: String
    let light, dark: Palette
}

func lbBoard(_ o: Any?) -> LbBoard {
    let d = o as? [String: Any]
    let rows = (d?["rows"] as? [[String: Any]] ?? []).map {
        LbRow(name: $0["n"] as? String ?? "?", value: ($0["v"] as? NSNumber)?.intValue ?? 0, me: $0["me"] as? Bool ?? false)
    }
    return LbBoard(rows: rows, myRank: ((d?["me"] as? [String: Any])?["rank"] as? NSNumber)?.intValue)
}

func lbLoad() -> LbEntry {
    let json = UserDefaults(suiteName: appGroup)?.string(forKey: "lb_widget_data")
    guard let data = json?.data(using: .utf8),
          let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return LbEntry(date: Date(), title: "ErasBus Tarragona", winsLabel: "", game: "", empty: "",
                       wins: LbBoard(rows: [], myRank: nil), ch: LbBoard(rows: [], myRank: nil),
                       follow: "system", light: Palette(nil), dark: Palette(nil))
    }
    let l = o["labels"] as? [String: String] ?? [:]
    let th = o["theme"] as? [String: Any]
    return LbEntry(date: Date(), title: l["title"] ?? "", winsLabel: l["wins"] ?? "", game: l["game"] ?? "",
                   empty: l["empty"] ?? "", wins: lbBoard(o["wins"]), ch: lbBoard(o["ch"]),
                   follow: th?["follow"] as? String ?? "system",
                   light: Palette(th?["light"] as? [String: Any]), dark: Palette(th?["dark"] as? [String: Any]))
}

struct LbProvider: TimelineProvider {
    func placeholder(in context: Context) -> LbEntry { lbLoad() }
    func getSnapshot(in context: Context, completion: @escaping (LbEntry) -> Void) { completion(lbLoad()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LbEntry>) -> Void) {
        completion(Timeline(entries: [lbLoad()], policy: .after(Date().addingTimeInterval(30 * 60))))
    }
}

struct LbView: View {
    let e: LbEntry
    @Environment(\.colorScheme) var scheme
    @Environment(\.widgetFamily) var family

    var p: Palette {
        switch e.follow {
        case "light": return e.light
        case "dark": return e.dark
        default: return scheme == .dark ? e.dark : e.light
        }
    }

    func rowView(_ r: LbRow, _ i: Int, compact: Bool = false) -> some View {
        HStack(spacing: compact ? 4 : 6) {
            Text("\(i + 1)").font(.caption2.bold()).foregroundColor(i == 0 ? Color(red: 0.85, green: 0.64, blue: 0.1) : p.muted)
                .frame(width: 10)
            if !compact {
                Text(String(r.name.prefix(1)).uppercased()).font(.system(size: 10, weight: .bold)).foregroundColor(p.accent)
                    .frame(width: 20, height: 20).background(Circle().fill(p.accent.opacity(0.25)))
            }
            Text(r.name).font(.footnote).foregroundColor(p.text).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Text("\(r.value)").font(.footnote.bold()).foregroundColor(p.text)
        }
        .padding(.horizontal, 4).padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 8).fill(r.me ? p.accent.opacity(0.15) : Color.clear))
    }

    func board(_ head: String, _ b: LbBoard) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(head + (b.myRank != nil ? "  ·  #\(b.myRank!)" : "")).font(.caption2.bold()).foregroundColor(p.muted).lineLimit(1)
            ForEach(Array(b.rows.enumerated()), id: \.offset) { rowView($1, $0) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("🏆 \(e.title)").font(.caption2.bold()).foregroundColor(p.accent).lineLimit(1).minimumScaleFactor(0.7)
                if family == .systemSmall, let r = e.wins.myRank {
                    Spacer(minLength: 2)
                    Text("#\(r)").font(.headline.bold()).foregroundColor(p.accent)
                }
            }
            if e.wins.rows.isEmpty {
                Text(e.empty).font(.footnote).foregroundColor(p.text)
            } else if family == .systemSmall {
                ForEach(Array(e.wins.rows.enumerated()), id: \.offset) { rowView($1, $0, compact: true) }
            } else {
                HStack(alignment: .top, spacing: 12) { board(e.winsLabel, e.wins); board(e.game, e.ch) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(p.bg)
        .modifier(WidgetBackground(color: p.bg))
    }
}

struct LeaderboardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LeaderboardWidget", provider: LbProvider()) { LbView(e: $0) }
            .configurationDisplayName("ErasBus Tarragona · Leaderboard")
            .description("Weekly game ranking")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
