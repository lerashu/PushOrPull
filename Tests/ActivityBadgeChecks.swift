import Foundation
@main struct ActivityBadgeChecks {
    static func main() {
        var calendar = Calendar(identifier:.gregorian);calendar.timeZone = TimeZone(identifier:"America/New_York")!
        let now = ISO8601DateFormatter().date(from:"2026-11-10T12:00:00Z")!
        let dates = (0..<100).map { calendar.date(byAdding:.day,value:-$0,to:now)! }
        precondition(ActivityMilestones(dates:[],now:now,calendar:calendar).highest == nil)
        for count in [6,7,29,30,99,100] {
            let value = ActivityMilestones(dates:Array(dates.prefix(count)),now:now,calendar:calendar)
            precondition(value.recordedDays == count)
            precondition(value.earned == [7,30,100].filter { count >= $0 })
        }
        let duplicated = ActivityMilestones(dates:dates + dates + [now.addingTimeInterval(1),Date(timeIntervalSince1970:.infinity)],now:now,calendar:calendar)
        precondition(duplicated.recordedDays == 100 && duplicated.highest == 100)
        // Both repeated-clock-hour instants belong to one civil day during DST fallback.
        let dst = ["2026-11-01T05:30:00Z","2026-11-01T06:30:00Z"].map { ISO8601DateFormatter().date(from:$0)! }
        precondition(ActivityMilestones(dates:dst,now:now,calendar:calendar).recordedDays == 1)
        var profile = Profile();profile.eligible = true
        let unfinished = GuidedWorkout(profile:profile,day:0,logs:[],now:now.addingTimeInterval(-600))
        let quick = QuickSession(started:now.addingTimeInterval(-600),finished:now,minutes:10,accumulated:600)
        let partial = QuickSession(started:now.addingTimeInterval(-600),finished:now,minutes:10,accumulated:30)
        let recipe = Recipe.all[0]
        let meal = MealRecord(date:now,slot:0,recipeID:recipe.id,calories:100,protein:10)
        let water = WaterEntry(date:now,ml:250)
        let mixed = ActivityMilestones(workouts:[unfinished],quick:[quick,partial],meals:[meal],products:[],outside:[],water:[water],routes:[],now:now,calendar:calendar)
        precondition(mixed.recordedDays == 1)
        let empty = ActivityMilestones(workouts:[unfinished],quick:[partial],meals:[],products:[],outside:[],water:[WaterEntry(date:now,ml:0)],routes:[],now:now,calendar:calendar)
        precondition(empty.recordedDays == 0)
        print("PASS: activity milestones at 7/30/100 unique days, duplicates/future/invalid/DST filtering, mixed records and partial-workout rejection")
    }
}
