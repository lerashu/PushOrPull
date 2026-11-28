import Foundation
@main struct StepChecks {
    static func main() {
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(identifier:"Asia/Baku")!
        let end = calendar.date(from:DateComponents(year:2026,month:10,day:8,hour:14))!
        let start = calendar.startOfDay(for:end)
        var reading = DailyStepReading(total:1200,start:start,end:end,calendar:calendar)
        precondition(reading?.count(on:end,calendar:calendar) == 1200)
        // A refreshed cumulative snapshot replaces, rather than adds to, the old value.
        reading = DailyStepReading(total:1300,start:start,end:end,calendar:calendar)
        precondition(reading?.count(on:end,calendar:calendar) == 1300)
        reading = DailyStepReading(total:900,start:start,end:end,calendar:calendar)
        precondition(reading?.count(on:end,calendar:calendar) == 900) // Health corrections may reduce totals.
        precondition(reading?.count(on:calendar.date(byAdding:.day,value:1,to:end)!,calendar:calendar) == nil)
        precondition(reading?.count(on:end.addingTimeInterval(-1),calendar:calendar) == nil)
        var other = calendar; other.timeZone = TimeZone(secondsFromGMT:0)!
        precondition(reading?.count(on:end,calendar:other) == nil)
        for invalid in [-1, Double.nan, .infinity, Double(Int.max)] {
            precondition(DailyStepReading(total:invalid,start:start,end:end,calendar:calendar) == nil)
        }
        precondition(DailyStepReading(total:0,start:start,end:end,calendar:calendar)?.count(on:end,calendar:calendar) == 0)
        precondition(DailyStepReading(total:10,start:start.addingTimeInterval(-86400),end:end,calendar:calendar) == nil)
        calendar.timeZone = TimeZone(identifier:"America/New_York")!
        let next = calendar.date(from:DateComponents(year:2026,month:3,day:9))!
        let dst = calendar.date(byAdding:.day,value:-1,to:next)!
        precondition(next.timeIntervalSince(dst) == 23*3600)
        let dstReading = DailyStepReading(total:100,start:dst,end:next.addingTimeInterval(-1),calendar:calendar)!
        precondition(dstReading.count(on:next,calendar:calendar) == nil)
        print("PASS: daily step snapshots replace totals, allow corrections, reject invalid values and expire on midnight/time-zone/DST changes")
    }
}
