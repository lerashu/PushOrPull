import Foundation
@main struct ProgressionChecks {
    static func main() {
        let exercise = Exercise.all.first { $0.id == "dbBench" }!
        let now = Date(timeIntervalSince1970:1_790_000_000)
        var calendar = Calendar(identifier:.iso8601);calendar.timeZone = TimeZone(secondsFromGMT:0)!
        func session(days: Double,kg: Double = 20,reps: Int = 14,reserve: Int = 2,pain: Bool = false,controlled: Bool = true,increment: Double = 0.5,count: Int = 3) -> LiftSession {
            LiftSession(exerciseID:exercise.id,date:now.addingTimeInterval(-days*86400),sets:(0..<count).map { _ in LiftSet(kg:kg,repetitions:reps,reserve:reserve) },goodTechnique:controlled,pain:pain,loadIncrement:increment)
        }
        func review(_ logs: [LiftSession]) -> LoadReview { Progression.review(exercise,logs:logs,now:now,calendar:calendar) }
        precondition(review([]).action == .needLogs)
        precondition(review([session(days:1)]).action == .needLogs)
        let ready = [session(days:1),session(days:3)]
        precondition(review(ready).action == .increaseLoad && review(ready).suggestedKG == 20.5)
        precondition(review([session(days:1),session(days:1.01)]).action == .needLogs)
        precondition(review([session(days:1,kg:22),session(days:3)]).action == .holdLoad)
        precondition(review([session(days:1,reps:12),session(days:3)]).action == .holdLoad)
        precondition(review([session(days:1,reserve:1),session(days:3)]).action == .holdLoad)
        precondition(review([session(days:1,count:1),session(days:3)]).action == .holdLoad)
        precondition(review([session(days:1,pain:true),session(days:3)]).action == .stopForPain)
        precondition(review([session(days:1),session(days:1.01,pain:true),session(days:3)]).action == .stopForPain)
        let hard = review([session(days:1,reps:7),session(days:3)])
        precondition(hard.action == .reduceLoad && hard.suggestedKG == 19)
        precondition(review([session(days:1,reserve:0)]).action == .reduceLoad)
        precondition(review([session(days:1,controlled:false)]).action == .reduceLoad)
        precondition(review([session(days:1,increment:5),session(days:3)]).action == .holdLoad)
        precondition(review([session(days:22)]).action == .restartLight)
        precondition(review([session(days:-1),session(days:3)]).action == .needLogs)
        let nextWeek = Progression.review(exercise,logs:ready,now:now.addingTimeInterval(7*86400),calendar:calendar)
        precondition(nextWeek.weekStart != review(ready).weekStart)
        var invalid = session(days:1);invalid.sets[0].kg = .nan
        precondition(!invalid.valid && review([invalid,session(days:3)]).action == .needLogs)
        let bodyweight = Exercise.all.first { $0.id == "squat" }!
        precondition(Progression.review(bodyweight,logs:[],now:now).action == .bodyweightOnly)
        precondition(Exercise.all.allSatisfy { Movement.allCases.contains($0.movement) })
        precondition(Exercise.all.first { $0.id == "chestPress" }!.movement == .machinePress)
        print("PASS: increase/hold/reduce, pain, same-day duplicates, partial/mixed loads, increments, stale/future/invalid logs and weekly rollover")
    }
}
