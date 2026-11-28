import Foundation
@main @MainActor struct DailySupportChecks {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1]), strings = URL(fileURLWithPath:CommandLine.arguments[2])
        let now = Date(), recipe = Recipe.all[0]
        let meal = OutsideMeal(name:"Lunch",recipe:recipe,low:100,high:200,date:now)
        precondition(meal.valid && meal.range(meal.kcalPer100).upperBound == meal.kcalPer100*2)
        var invalid = meal; invalid.gramsHigh = 50; precondition(!invalid.valid)
        invalid = meal; invalid.kcalPer100 = .nan; precondition(!invalid.valid)
        invalid = meal; invalid.name = " "; precondition(!invalid.valid)
        invalid = meal; invalid.recipeID = "unknown"; precondition(!invalid.valid)
        let decoded = try JSONDecoder().decode(OutsideMeal.self,from:JSONEncoder().encode(meal)); precondition(decoded == meal)
        print("PASS: restaurant portion ranges, snapshot macros, invalid bounds and estimate persistence")
        var calendar = Calendar(identifier:.gregorian); calendar.timeZone = TimeZone(identifier:"Asia/Baku")!
        let today = calendar.date(from:DateComponents(year:2026,month:10,day:9,hour:15))!
        let past = calendar.date(byAdding:.day,value:-1,to:today)!, soon = calendar.date(byAdding:.day,value:2,to:today)!
        let fresh = PantryBatch(foodID:"oats",grams:300,expires:soon,kind:.useBy,calendar:calendar)
        let expired = PantryBatch(foodID:"banana",grams:100,expires:past,kind:.bestBefore,calendar:calendar)
        precondition(fresh.valid && fresh.eligible(now:today,calendar:calendar) && fresh.status(now:today,calendar:calendar) == "expirySoon")
        precondition(!expired.eligible(now:today,calendar:calendar) && expired.status(now:today,calendar:calendar) == "expiryPast")
        var usa = calendar; usa.timeZone = TimeZone(identifier:"America/Los_Angeles")!
        let parts = usa.dateComponents([.year,.month,.day],from:fresh.date(calendar:usa)!)
        precondition(parts.year == 2026 && parts.month == 10 && parts.day == 11)
        var badBatch = fresh; badBatch.month = 2; badBatch.day = 31; precondition(!badBatch.valid)
        var support = DailySupportData(); support.batches = [fresh,expired]
        var profile = Profile(); profile.eligible = true
        let suggestions = support.expiryRecipes(profile:profile,ingredients:[:],now:today,calendar:calendar)
        precondition(!suggestions.contains { $0.ingredients.contains { $0.foodID == "banana" } })
        profile.restrictions = "allergy"; precondition(support.expiryRecipes(profile:profile,ingredients:[:],now:today,calendar:calendar).isEmpty)
        profile.restrictions = ""
        print("PASS: civil food dates across time zones, past-date exclusion, invalid dates and dietary-aware recipe suggestions")
        var workout = GuidedWorkout(profile:profile,day:0,logs:[],now:now.addingTimeInterval(-3600))
        for i in workout.moves.indices { for j in workout.moves[i].sets.indices { workout.moves[i].sets[j].complete = true; if Exercise.all.first(where:{ $0.id == workout.moves[i].exerciseID })!.weighted { workout.moves[i].sets[j].kg = 10 } } }
        workout.finished = now.addingTimeInterval(-1800)
        precondition(workout.valid && workout.allComplete)
        support.feedback = [WorkoutFeedback(workoutID:workout.id,date:now,difficulty:.hard,lighterNext:true)]
        let next = GuidedWorkout(profile:profile,day:0,logs:[],now:now)
        precondition(support.lighter(for:next,history:[workout],now:now))
        var painful = workout; painful.moves[0].pain = true; precondition(!support.lighter(for:next,history:[painful],now:now))
        var partial = workout; partial.moves[0].sets[0].complete = false; precondition(!support.lighter(for:next,history:[partial],now:now))
        precondition(!support.lighter(for:next,history:[workout],now:now.addingTimeInterval(8*86400)))
        support.feedback[0].difficulty = .easy; support.feedback[0].lighterNext = false
        precondition(!support.lighter(for:next,history:[workout],now:now))
        precondition(next.lighter().plannedSets < next.plannedSets && next.lighter().moves[0].sets[0].kg == next.moves[0].sets[0].kg)
        print("PASS: opt-in lighter next session, no automatic load increases, pain/partial/stale exclusions")
        let empty = PersonalWeekDigest(workoutHistory:[],quick:[],meals:[],products:[],outside:[],water:[],routes:[],now:now)
        precondition(empty.workouts == 0 && empty.suggestion == "focusWorkout")
        var future = meal; future.date = now.addingTimeInterval(60)
        let digest = PersonalWeekDigest(workoutHistory:[workout,partial],quick:[],meals:[],products:[],outside:[meal,future],water:[WaterEntry(date:now,ml:250)],routes:[],now:now)
        precondition(digest.workouts == 1 && digest.meals == 1 && digest.mealDays == 1 && digest.waterDays == 1 && digest.suggestion == "focusMeal")
        print("PASS: weekly digest includes recorded estimates and excludes future/partial activity without filling missing days")
        let file = root.appendingPathComponent("support/state.json")
        let state = AppState(storageURL:file,translationsURL:strings);state.finish(profile);state.workouts = [workout]
        support.outside = [meal]; support.largeText = true; support.reduceMotion = true; support.expiryAlerts = true
        precondition(state.saveDailySupport(support))
        let reload = AppState(storageURL:file,translationsURL:strings)
        precondition(reload.dailySupport.outside == [meal] && reload.dailySupport.batches == support.batches && reload.dailySupport.largeText && reload.dailySupport.reduceMotion && reload.dailySupport.expiryAlerts)
        var invalidData = support; invalidData.feedback.append(WorkoutFeedback(workoutID:UUID(),difficulty:.suitable)); precondition(!state.saveDailySupport(invalidData))
        invalidData = support; invalidData.outside.append(meal); precondition(!state.saveDailySupport(invalidData))
        let archived = try BackupCodec.decrypt(await state.exportBackup(password:"Daily-support-backup-42"),password:"Daily-support-backup-42")
        let restored = AppState(storageURL:root.appendingPathComponent("support-restored/state.json"),translationsURL:strings)
        try await restored.restoreBackup(restored.reviewBackup(archived))
        precondition(restored.dailySupport.outside == [meal] && restored.dailySupport.largeText)
        restored.deleteData(); precondition(restored.dailySupport.outside.isEmpty && restored.dailySupport.batches.isEmpty && restored.dailySupport.feedback.isEmpty && !restored.dailySupport.expiryAlerts && !restored.dailySupport.largeText)
        print("PASS: support records/settings persist, validate references, restore via encrypted backup and erase on deletion")
    }
}
