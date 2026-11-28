import Foundation
#if os(iOS)
import WidgetKit
#endif

@MainActor extension AppState {
    func dailySummary(now: Date = Date(),calendar: Calendar = .current) -> WidgetSnapshot? {
        guard let profile, profile.valid else { return nil }
        let start = calendar.startOfDay(for:now)
        let days = (0..<7).compactMap { offset -> WidgetDay? in
            guard let date = calendar.date(byAdding:.day,value:offset,to:start),let week = calendar.dateInterval(of:.weekOfYear,for:date)?.start else { return nil }
            let ordinal = calendar.dateComponents([.day],from:week,to:date).day ?? 0
            let scheduled = trainingDays(profile,now:date,calendar:calendar).contains(ordinal)
            return WidgetDay(date:date,water:offset == 0 ? waterTotal(on:now,calendar:calendar):0,waterGoal:waterGoal,
                             exerciseIDs:scheduled ? trainingPlan(profile,day:ordinal,now:date,calendar:calendar).map(\.id):[],
                             completed:scheduled && completions.contains("\(Int(week.timeIntervalSince1970))-\(ordinal)"))
        }
        return WidgetSnapshot(updatedAt:now,language:resolvedLanguage,theme:theme,timeZone:calendar.timeZone.identifier,days:days)
    }
    func widgetSnapshot(now: Date = Date(),calendar: Calendar = .current) -> WidgetSnapshot? {
        widgetSharingEnabled ? dailySummary(now:now,calendar:calendar):nil
    }
    func syncWidget() {
        guard widgetPublishingAllowed else { return }
        let url = SharedWidgetStore.fileURL
        if let snapshot = widgetSnapshot() {
            if let previous = SharedWidgetStore.read(from:url),previous.language == snapshot.language,previous.theme == snapshot.theme,previous.timeZone == snapshot.timeZone,previous.days == snapshot.days { return }
            guard SharedWidgetStore.write(snapshot,to:url) else { return }
        } else { SharedWidgetStore.clear(at:url) }
        #if os(iOS)
        WidgetCenter.shared.reloadTimelines(ofKind:SharedWidgetStore.kind)
        #endif
    }
}
