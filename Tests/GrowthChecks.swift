import Foundation
@main @MainActor struct GrowthChecks {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1]),strings = URL(fileURLWithPath:CommandLine.arguments[2])
        var profile = Profile();profile.eligible = true;profile.days = 7
        let now = Date()
        for place in [0,1] { for dumbbells in [false,true] { for style in 0...2 {
            var p = profile;p.trainingPlace = place;p.homeDumbbells = dumbbells;p.training = style
            let base = GuidedWorkout(profile:p,day:0,logs:[],now:now)
            for minutes in [15,25,35,45,60] {
                let result = TimeBudgetPlan.make(base,minutes:minutes)!
                precondition(result.valid && result.budgetMinutes == minutes && result.completedSets == 0 && result.plannedSets <= base.plannedSets)
                precondition(TimeBudgetPlan.seconds(result) <= minutes*60 && result.moves.allSatisfy { move in base.moves.contains { $0.exerciseID == move.exerciseID } })
                for move in result.moves { let source = base.moves.first { $0.exerciseID == move.exerciseID }!;precondition(move.sets.count <= source.sets.count && move.sets.enumerated().allSatisfy { $0.element.kg == source.sets[$0.offset].kg }) }
            }
        } } }
        let base = GuidedWorkout(profile:profile,day:0,logs:[],now:now)
        precondition(TimeBudgetPlan.make(base,minutes:1) == nil)
        var completed = base
        for i in completed.moves.indices { for j in completed.moves[i].sets.indices { completed.moves[i].sets[j].complete = true;if Exercise.all.first(where:{ $0.id == completed.moves[i].exerciseID })!.weighted { completed.moves[i].sets[j].kg = 10 } } }
        completed.finished = now.addingTimeInterval(-30);completed.started = now.addingTimeInterval(-3600)
        precondition(completed.valid && completed.allComplete && TimeBudgetPlan.make(completed,minutes:25) == nil)
        print("PASS: time-budget plans across home/gym/equipment/styles, bounded estimates, preserved loads and rejected completed sessions")
        let first = LiftSession(exerciseID:"dbBench",date:now.addingTimeInterval(-86400),sets:[LiftSet(kg:20,repetitions:8)])
        let second = LiftSession(exerciseID:"dbBench",date:now,sets:[LiftSet(kg:20,repetitions:10)])
        let comparison = LiftComparison(first,second)!
        precondition(comparison.comparableRepetitionChange == 2)
        var unequalSets = second; unequalSets.sets.append(unequalSets.sets[0])
        precondition(LiftComparison(first,unequalSets)!.comparableRepetitionChange == nil)
        var unequalLoad = second; unequalLoad.sets[0].kg += 1
        precondition(LiftComparison(first,unequalLoad)!.comparableRepetitionChange == nil)
        precondition(comparison.loadChange == 0 && comparison.volumeChange == 40 && LiftComparison.volume(first) == 160)
        precondition(LiftComparison(second,first) == nil && LiftComparison(first,first) == nil)
        var painful = second;painful.pain = true;precondition(LiftComparison(first,painful) == nil)
        var future = second;future.date = now.addingTimeInterval(60);precondition(LiftComparison(first,future) == nil)
        var unknown = first;unknown.exerciseID = "unknown";precondition(LiftComparison(unknown,second) == nil)
        var badDate = first;badDate.date = Date(timeIntervalSince1970:-.infinity);precondition(LiftComparison(badDate,second) == nil)
        print("PASS: same-exercise load/repetition/volume comparisons reject reverse, duplicate, painful, unknown and future sessions")
        let badges = EarnedBadges.keys(workouts:[completed,completed],lifts:[first,second],meals:[],outside:[],products:[],routes:[],now:now)
        precondition(badges.contains("badgeFirstWorkout") && badges.contains("badgePersonalBest") && !badges.contains("badgeTenWorkouts"))
        var partial = completed;partial.moves[0].sets[0].complete = false
        precondition(!EarnedBadges.keys(workouts:[partial],lifts:[first,painful],meals:[],outside:[],products:[],routes:[],now:now).contains("badgeFirstWorkout"))
        let quick = QuickSession(started:now.addingTimeInterval(-600),finished:now,minutes:10,accumulated:600)
        precondition(EarnedBadges.keys(workouts:[],quick:[quick],lifts:[],meals:[],outside:[],products:[],routes:[],now:now).contains("badgeFirstWorkout"))
        let ten = (0..<10).map { _ -> GuidedWorkout in var w = completed;w.id = UUID();return w }
        precondition(EarnedBadges.keys(workouts:ten,lifts:[],meals:[],outside:[],products:[],routes:[],now:now).contains("badgeTenWorkouts"))
        print("PASS: achievements use unique completed records and real safe PRs, include completed quick sessions and reject partial activity")
        let report = SupportReport(area:.training,description:"Screen stopped responding",diagnostics:nil)
        let json = try JSONSerialization.jsonObject(with:Data(report.preview().utf8)) as! [String:Any]
        precondition(Set(json.keys) == ["area","description"])
        let withDiagnostics = SupportReport(area:.watch,description:"Install button returns again",diagnostics:["appVersion":"1.0","osVersion":"iOS","language":"az"])
        precondition(withDiagnostics.valid)
        let forbidden = SupportReport(area:.home,description:"Something went wrong",diagnostics:["coordinates":"1,2"])
        precondition(!forbidden.valid)
        do { _ = try forbidden.preview();preconditionFailure("private fields accepted") } catch SupportReport.Failure.invalid { }
        precondition(!SupportReport(area:.home,description:String(repeating:" ",count:2001)+"A valid long message",diagnostics:nil).valid)
        print("PASS: report preview limits, opt-in basic diagnostics and exclusion of health/location/account fields")
        let file = root.appendingPathComponent("growth/state.json")
        let state = AppState(storageURL:file,translationsURL:strings);state.finish(profile)
        var growth = state.growth;growth.guideStart = now.addingTimeInterval(-10);growth.checked = [1,5];growth.skipWalk = true
        precondition(state.saveGrowth(growth) && state.guideStepComplete(1) && !state.guideStepComplete(2) && !state.guideStepComplete(6))
        state.addWater(250);precondition(state.guideStepComplete(2))
        growth.checked.insert(2);precondition(!state.saveGrowth(growth));growth.checked.remove(2)
        precondition(state.startBudgetWorkout(day:0,minutes:25) && !state.startBudgetWorkout(day:0,minutes:25))
        var timed = state.workoutDraft!
        for i in timed.moves.indices { for j in timed.moves[i].sets.indices { timed.moves[i].sets[j].complete = true;if Exercise.all.first(where:{ $0.id == timed.moves[i].exerciseID })!.weighted { timed.moves[i].sets[j].kg = 10 } } }
        state.workoutDraft = timed;precondition(state.finishWorkout() && state.completions.isEmpty && state.guideStepComplete(4))
        let reload = AppState(storageURL:file,translationsURL:strings);precondition(reload.growth.checked == [1,5] && reload.growth.skipWalk && reload.workouts[0].budgetMinutes == 25)
        let archive = try BackupCodec.decrypt(await state.exportBackup(password:"Growth-features-backup-42"),password:"Growth-features-backup-42")
        let restored = AppState(storageURL:root.appendingPathComponent("growth-restored/state.json"),translationsURL:strings)
        try await restored.restoreBackup(restored.reviewBackup(archive));precondition(restored.growth.skipWalk && restored.workouts[0].budgetMinutes == 25)
        restored.deleteData();precondition(restored.growth.guideStart == nil && restored.growth.checked.isEmpty && !restored.growth.skipWalk)
        print("PASS: guide starts on demand, real activity/manual steps stay distinct, timed completions avoid full-plan checkmarks and new data survives backup/reload/deletion")
        precondition(!EntryReview.meal(grams:300,calories:500) && EntryReview.meal(grams:1500,calories:500))
        precondition(!EntryReview.water(amount:250,total:1000) && EntryReview.water(amount:1000,total:0) && EntryReview.water(amount:500,total:3500))
        precondition(!EntryReview.load(kg:20,previous:20) && EntryReview.load(kg:31,previous:20) && EntryReview.load(kg:100,previous:nil))
        let until = now.addingTimeInterval(86400)
        precondition(!EntryReview.notificationAllowed(at:now,pauseUntil:until) && EntryReview.notificationAllowed(at:until,pauseUntil:until) && EntryReview.notificationAllowed(at:now,pauseUntil:nil))
        let legacy = try JSONDecoder().decode(GrowthData.self,from:Data("{\"skipWalk\":false,\"checked\":[]}".utf8))
        precondition(legacy.valid && legacy.introHidden == nil && legacy.reminderPauseUntil == nil)
        var help = state.growth;help.introHidden = true;help.reminderPauseUntil = until
        precondition(state.saveGrowth(help))
        let helpReload = AppState(storageURL:file,translationsURL:strings)
        precondition(helpReload.growth.introHidden == true && helpReload.growth.reminderPauseUntil == until)
        let recipe = Recipe.all[0],baseGrams = Recipe.all[0].ingredients.reduce(0) { $0+$1.grams }
        precondition(state.logRepeatedMeal(recipe:recipe,grams:baseGrams,slot:0))
        precondition(state.logRepeatedMeal(recipe:recipe,grams:baseGrams/2,slot:0))
        let today = state.mealRecords.filter { Calendar.current.isDateInToday($0.date) && $0.slot == 0 }
        precondition(today.count == 1 && abs(today[0].calories-recipe.nutrition.calories/2) < 0.0001)
        precondition(!state.logRepeatedMeal(recipe:recipe,grams:.nan,slot:0) && !state.logRepeatedMeal(recipe:recipe,grams:100,slot:4))
        print("PASS: entry-review thresholds, pause boundary, legacy help preferences, persistence and reviewed meal replacement/scaling")
    }
}
