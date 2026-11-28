import SwiftUI
import WidgetKit

enum WidgetStrings {
    static let values: [String:[String:String]] = {
        guard let url = Bundle.main.url(forResource:"Translations",withExtension:"json"),let data = try? Data(contentsOf:url) else { return [:] }
        return (try? JSONDecoder().decode([String:[String:String]].self,from:data)) ?? [:]
    }()
    static var automaticLanguage: String {
        for preferred in Locale.preferredLanguages { let code = String(preferred.prefix(2)); if values[code] != nil { return code } }
        let region = Locale.current.region?.identifier ?? ""
        if region == "AZ" { return "az" }; if region == "TR" { return "tr" }; if region == "RU" { return "ru" }; if region == "IT" { return "it" }
        if ["ES","MX","AR","CO","CL","PE"].contains(region) { return "es" }
        if ["SA","AE","EG","IQ","JO","QA","KW","MA","DZ","TN"].contains(region) { return "ar" }
        return "en"
    }
    static func t(_ key: String,language: String) -> String { values[language]?[key] ?? values["en"]?[key] ?? key }
}
private struct DailyEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    static var preview: DailyEntry {
        let now = Date()
        return DailyEntry(date:now,snapshot:WidgetSnapshot(updatedAt:now,language:WidgetStrings.automaticLanguage,theme:"system",timeZone:TimeZone.current.identifier,days:[WidgetDay(date:now,water:750,waterGoal:2000,exerciseIDs:["squat","wallPushup","birdDog"],completed:false)]))
    }
}
private struct DailyProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyEntry { .preview }
    func getSnapshot(in context: Context,completion: @escaping (DailyEntry)->Void) {
        completion(context.isPreview ? .preview:DailyEntry(date:Date(),snapshot:SharedWidgetStore.read(from:SharedWidgetStore.fileURL)))
    }
    func getTimeline(in context: Context,completion: @escaping (Timeline<DailyEntry>)->Void) {
        let now = Date(), snapshot = SharedWidgetStore.read(from:SharedWidgetStore.fileURL)
        var entries = [DailyEntry(date:now,snapshot:snapshot)]
        for day in snapshot?.days ?? [] where day.date > now { entries.append(DailyEntry(date:day.date,snapshot:snapshot)) }
        entries.sort { $0.date < $1.date }
        // WidgetKit controls refresh timing; future entries handle day rollover offline.
        completion(Timeline(entries:entries,policy:.after(now.addingTimeInterval(1800))))
    }
}
private struct DailyWidgetView: View {
    let entry: DailyEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme
    private var language: String { entry.snapshot?.language ?? WidgetStrings.automaticLanguage }
    private var day: WidgetDay? { entry.snapshot?.day(at:entry.date) }
    private var dark: Bool { entry.snapshot?.theme == "dark" || (entry.snapshot?.theme != "light" && systemScheme == .dark) }
    private var foreground: Color { dark ? .white:Color(red:0.10,green:0.11,blue:0.12) }
    private var secondary: Color { dark ? .white.opacity(0.7):.black.opacity(0.6) }
    private func t(_ key: String) -> String { WidgetStrings.t(key,language:language) }
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:6) {
                Image("PPBrand").resizable().scaledToFit().frame(width:22,height:22).clipShape(RoundedRectangle(cornerRadius:6)).accessibilityHidden(true)
                Text("PushOrPull").font(.caption.weight(.bold)).foregroundStyle(.orange)
                Spacer(minLength:0)
            }.environment(\.layoutDirection,.leftToRight)
            if let day {
                if family == .systemSmall {
                    water(day)
                    Text(trainingTitle(day)).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(foreground)
                } else {
                    HStack(alignment:.top,spacing:14) {
                        Link(destination:URL(string:"pushorpull://water")!) { water(day).frame(maxWidth:.infinity,alignment:.leading) }
                        Rectangle().fill(secondary.opacity(0.2)).frame(width:1,height:62)
                        Link(destination:URL(string:"pushorpull://training")!) {
                            VStack(alignment:.leading,spacing:3) {
                                Label(t("widgetWorkout"),systemImage:"dumbbell.fill").font(.caption2).foregroundStyle(secondary)
                                Text(trainingTitle(day)).font(.subheadline.weight(.semibold)).foregroundStyle(foreground).lineLimit(1).minimumScaleFactor(0.8)
                                if !day.exerciseIDs.isEmpty && !day.completed {
                                    Text(day.exerciseIDs.prefix(2).map(t).joined(separator:" · ")).font(.caption).foregroundStyle(secondary).lineLimit(2)
                                }
                            }.frame(maxWidth:.infinity,alignment:.leading)
                        }
                    }
                    if let updatedAt = entry.snapshot?.updatedAt {
                        Text(t("widgetUpdated") + " " + updatedAt.formatted(Date.FormatStyle(date:.abbreviated,time:.shortened).locale(Locale(identifier:language)))).font(.caption2).foregroundStyle(secondary).lineLimit(1)
                    }
                }
            } else {
                Text(t("widgetOpenApp")).font(.subheadline.weight(.semibold)).foregroundStyle(foreground)
                Text(t("widgetNoData")).font(.caption).foregroundStyle(secondary)
            }
            Spacer(minLength:0)
        }.privacySensitive()
            .environment(\.locale,Locale(identifier:language))
            .environment(\.layoutDirection,language == "ar" ? .rightToLeft:.leftToRight)
            .widgetURL(URL(string:"pushorpull://water"))
            .containerBackground(for:.widget) {
                LinearGradient(colors:dark ? [Color(red:0.08,green:0.09,blue:0.10),Color(red:0.14,green:0.10,blue:0.07)]:[Color.white,Color.orange.opacity(0.08)],startPoint:.topLeading,endPoint:.bottomTrailing)
            }
    }
    private func water(_ day: WidgetDay) -> some View {
        VStack(alignment:.leading,spacing:3) {
            Label(t("waterTitle"),systemImage:"drop.fill").font(.caption2).foregroundStyle(secondary)
            Text(day.water.formatted(.number.locale(Locale(identifier:language))) + " mL").font(family == .systemSmall ? .title3.bold():.title2.bold()).foregroundStyle(foreground).minimumScaleFactor(0.7).lineLimit(1)
            GeometryReader { geometry in
                ZStack(alignment:.leading) {
                    Capsule().fill(secondary.opacity(0.2))
                    Capsule().fill(.orange).frame(width:geometry.size.width * Double(min(day.water,day.waterGoal))/Double(day.waterGoal))
                }
            }.frame(height:5)
                .accessibilityLabel(t("waterGoal"))
                .accessibilityValue("\(day.water) / \(day.waterGoal) mL")
            Text(t("widgetTarget") + ": " + day.waterGoal.formatted(.number.locale(Locale(identifier:language))) + " mL").font(.caption2).foregroundStyle(secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
    private func trainingTitle(_ day: WidgetDay) -> String { t(day.exerciseIDs.isEmpty ? "rest":day.completed ? "completed":"widgetWorkoutToday") }
}
struct PushOrPullDailyWidget: Widget {
    let kind = SharedWidgetStore.kind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:kind,provider:DailyProvider()) { entry in DailyWidgetView(entry:entry) }
            .configurationDisplayName("widgetName")
            .description("widgetDescription")
            .supportedFamilies([.systemSmall,.systemMedium])
    }
}

@main struct PushOrPullWidgetBundle: WidgetBundle { var body: some Widget { PushOrPullDailyWidget(); WorkoutActivityWidget() } }
