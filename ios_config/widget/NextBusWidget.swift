import WidgetKit
import SwiftUI

// Widget "Prossimo bus": legge il JSON scritto dall'app (stesso formato del widget Android)
// nell'App Group e mostra le prossime corse. Le corse sono già calcolate dall'app per 72 ore.
let appGroup = "group.app.lumelabs.bustarragona"

struct Palette {
    let bg, text, muted, accent: Color
    init(_ d: [String: Any]?) {
        func c(_ k: String, _ def: UInt32) -> Color {
            let v = (d?[k] as? NSNumber)?.uint32Value ?? def
            return Color(.sRGB, red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255,
                         blue: Double(v & 255) / 255, opacity: 1)
        }
        bg = c("bg", 0xFFFFFFFF); text = c("text", 0xFF1B1B1F)
        muted = c("muted", 0xFF5F6368); accent = c("accent", 0xFF1A73E8)
    }
}

struct Route { let title: String; let times: [(Date, Date)] }

struct Entry: TimelineEntry {
    let date: Date
    let configured: Bool
    let routes: [Route]
    let labels: [String: String]
    let follow: String
    let light: Palette
    let dark: Palette
}

func load(at now: Date) -> Entry {
    let json = UserDefaults(suiteName: appGroup)?.string(forKey: "widget_data")
    guard let data = json?.data(using: .utf8),
          let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return Entry(date: now, configured: false, routes: [], labels: [:], follow: "system",
                     light: Palette(nil), dark: Palette(nil))
    }
    let theme = o["theme"] as? [String: Any]
    let routes: [Route] = (o["routes"] as? [[String: Any]] ?? []).map { r in
        let t = (r["times"] as? [[NSNumber]] ?? []).compactMap { p -> (Date, Date)? in
            p.count == 2 ? (Date(timeIntervalSince1970: p[0].doubleValue / 1000),
                            Date(timeIntervalSince1970: p[1].doubleValue / 1000)) : nil
        }
        return Route(title: r["title"] as? String ?? "", times: t)
    }
    return Entry(date: now, configured: o["configured"] as? Bool ?? false, routes: routes,
                 labels: o["labels"] as? [String: String] ?? [:], follow: theme?["follow"] as? String ?? "system",
                 light: Palette(theme?["light"] as? [String: Any]), dark: Palette(theme?["dark"] as? [String: Any]))
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { load(at: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(load(at: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        let base = load(at: now)
        // Una voce a ogni partenza, così il widget scorre da solo anche ad app chiusa.
        var dates = Set<Date>([now])
        for r in base.routes { for t in r.times.prefix(6) where t.0 > now { dates.insert(t.0) } }
        let entries = dates.sorted().map { d in
            Entry(date: d, configured: base.configured, routes: base.routes, labels: base.labels,
                  follow: base.follow, light: base.light, dark: base.dark)
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
    }
}

struct NextBusView: View {
    let e: Entry
    @Environment(\.colorScheme) var scheme
    @Environment(\.widgetFamily) var family

    var p: Palette {
        switch e.follow {
        case "light": return e.light
        case "dark": return e.dark
        default: return scheme == .dark ? e.dark : e.light
        }
    }

    func hm(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d)
    }

    func column(_ r: Route) -> some View {
        let next = r.times.filter { $0.0 >= e.date }.prefix(2)
        return VStack(alignment: .leading, spacing: 4) {
            Text(r.title).font(.caption2).foregroundColor(p.muted).lineLimit(2)
            if next.isEmpty {
                Text(e.labels["noTrips"] ?? "").font(.footnote).foregroundColor(p.text)
            }
            ForEach(Array(next.enumerated()), id: \.offset) { i, t in
                VStack(alignment: .leading, spacing: 0) {
                    Text(hm(t.0)).font(i == 0 ? .title : .headline).bold()
                        .foregroundColor(i == 0 ? p.accent : p.text)
                    Text("\(e.labels["inPrefix"] ?? "") \(max(0, Int(t.0.timeIntervalSince(e.date) / 60))) \(e.labels["minSuffix"] ?? "") · → \(hm(t.1))")
                        .font(.caption2).foregroundColor(p.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
    }

    var body: some View {
        Group {
            if !e.configured || e.routes.isEmpty {
                Text(e.labels["setup"] ?? "ErasBus Tarragona").font(.footnote).foregroundColor(p.text)
            } else if family == .systemSmall {
                column(e.routes[0])
            } else {
                HStack(alignment: .top, spacing: 12) { ForEach(0..<e.routes.count, id: \.self) { column(e.routes[$0]) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(p.bg)
        .modifier(WidgetBackground(color: p.bg))
    }
}

struct WidgetBackground: ViewModifier {
    let color: Color
    func body(content: Content) -> some View {
        // da iOS 17 il sistema aggiunge già i margini: niente padding doppio
        if #available(iOS 17.0, *) { content.containerBackground(color, for: .widget) } else { content.padding(12) }
    }
}

struct NextBusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextBusWidget", provider: Provider()) { NextBusView(e: $0) }
            .configurationDisplayName("ErasBus Tarragona")
            .description("Next buses")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
