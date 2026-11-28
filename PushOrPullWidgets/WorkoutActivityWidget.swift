import ActivityKit
import SwiftUI
import WidgetKit

struct WorkoutActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for:WorkoutActivityAttributes.self) { context in
            WorkoutActivityCard(context:context).padding(14).activityBackgroundTint(.black).activitySystemActionForegroundColor(.orange)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName:"dumbbell.fill").foregroundStyle(.orange) }
                DynamicIslandExpandedRegion(.trailing) { Text("\(context.state.completed)/\(context.state.total)").font(.caption.monospacedDigit()) }
                DynamicIslandExpandedRegion(.center) { Text(context.state.moveName).font(.headline).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) { WorkoutActivityCard(context:context,compact:true) }
            } compactLeading: { Image(systemName:"dumbbell.fill").foregroundStyle(.orange) }
                compactTrailing: { Text("\(context.state.completed)/\(context.state.total)").font(.caption2.monospacedDigit()) }
                minimal: { Image(systemName:"dumbbell.fill").foregroundStyle(.orange) }
                .widgetURL(URL(string:"pushorpull://workout"))
                .keylineTint(.orange)
        }
    }
}
private struct WorkoutActivityCard: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>
    var compact = false
    private func t(_ key: String) -> String { WidgetStrings.t(key,language:context.state.language) }
    var body: some View {
        VStack(alignment:.leading,spacing:7) {
            if !compact { HStack { Text("PushOrPull").font(.caption.bold()).foregroundStyle(.orange); Spacer(); Text("\(context.state.completed)/\(context.state.total)").font(.caption.monospacedDigit()) }.environment(\.layoutDirection,.leftToRight); Text(context.state.moveName).font(.headline).lineLimit(2) }
            if context.isStale { Text(t("lockWorkoutStale")).font(.caption).foregroundStyle(.orange) }
            else {
                Text(context.state.currentSet > 0 ? t("set") + " \(context.state.currentSet)/\(context.state.setCount)":t("completed")).font(.subheadline)
                if context.state.superset { Text(t("toolsSuperset")).font(.caption).foregroundStyle(.orange) }
                if let end = context.state.restEnd {
                    HStack { Text(t("restTimer")).font(.caption); Spacer(); Text(timerInterval:Date()...max(Date(),end),countsDown:true,showsHours:false).monospacedDigit().frame(maxWidth:90) }
                }
                if !context.state.nextName.isEmpty { Text(t("upNext") + ": " + context.state.nextName).font(.caption).lineLimit(2) }
            }
        }.foregroundStyle(.white).privacySensitive()
            .environment(\.locale,Locale(identifier:context.state.language))
            .environment(\.layoutDirection,context.state.language == "ar" ? .rightToLeft:.leftToRight)
            .widgetURL(URL(string:"pushorpull://workout"))
    }
}
