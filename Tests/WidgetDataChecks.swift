import Foundation
@main struct WidgetDataChecks {
    static func main() throws {
        let folder = URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent("WidgetTests")
        let url = folder.appendingPathComponent("daily.json")
        var calendar = Calendar(identifier:.gregorian);calendar.timeZone = TimeZone(secondsFromGMT:0)!
        let now = Date(), start = calendar.startOfDay(for:now),tomorrow = calendar.date(byAdding:.day,value:1,to:start)!
        let today = WidgetDay(date:start,water:750,waterGoal:2000,exerciseIDs:["squat"],completed:false)
        let future = WidgetDay(date:tomorrow,water:0,waterGoal:2000,exerciseIDs:[],completed:false)
        let snapshot = WidgetSnapshot(updatedAt:now,language:"ar",theme:"dark",timeZone:calendar.timeZone.identifier,days:[today,future])
        precondition(snapshot.valid && snapshot.day(at:now,calendar:calendar) == today)
        precondition(snapshot.day(at:tomorrow,calendar:calendar) == future)
        precondition(snapshot.day(at:calendar.date(byAdding:.day,value:2,to:now)!,calendar:calendar) == nil)
        var different = calendar;different.timeZone = TimeZone(identifier:"Asia/Baku")!
        precondition(snapshot.day(at:now,calendar:different) == nil)
        precondition(SharedWidgetStore.write(snapshot,to:url))
        precondition(SharedWidgetStore.read(from:url) == snapshot)
        precondition(!SharedWidgetStore.write(snapshot,to:nil))
        let invalid = WidgetSnapshot(updatedAt:now,language:"zz",theme:"dark",timeZone:calendar.timeZone.identifier,days:[today])
        precondition(!SharedWidgetStore.write(invalid,to:url))
        precondition(SharedWidgetStore.read(from:url) == snapshot)
        let contents = String(data:try Data(contentsOf:url),encoding:.utf8)!
        for privateKey in ["weight","height","age","sex","sleepHours","fatigue","photo","calories","foodPrices"] { precondition(!contents.contains("\""+privateKey+"\"")) }
        SharedWidgetStore.clear(at:url);precondition(SharedWidgetStore.read(from:url) == nil)
        try Data("invalid".utf8).write(to:url);precondition(SharedWidgetStore.read(from:url) == nil)
        precondition(!WidgetDay(date:now,water:10001,waterGoal:2000,exerciseIDs:[],completed:false).valid)
        print("PASS: widget sharing round-trip, day rollover, timezone mismatch, invalid/absent data, minimal payload and clearing")
    }
}
