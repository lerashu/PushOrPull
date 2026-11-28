import Foundation
import Combine
@main @MainActor struct StateChecks {
    static func main() throws {
        let directory = URL(fileURLWithPath:CommandLine.arguments[1])
        let file = directory.appendingPathComponent("storage/state.json")
        let strings = URL(fileURLWithPath:CommandLine.arguments[2])
        let state = AppState(storageURL:file,translationsURL:strings)
        precondition(!state.reminderEnabled && !state.checkInEnabled)
        var original = Profile(); original.eligible = true
        state.finish(original)
        precondition(FileManager.default.fileExists(atPath:file.path))
        var received: [Double] = []
        let subscription = state.$profile.compactMap { $0?.calories }.sink { received.append($0) }
        var edit = original; edit.weight = 80
        state.finish(edit)
        precondition(state.profile?.weight == 80)
        precondition(received.last == edit.calories && received.last != original.calories)
        var reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.profile == edit)
        // Published nested mutations also persist, protecting future editor implementations.
        state.profile?.height = 180
        edit.height = 180
        precondition(received.last == edit.calories)
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.profile == edit)
        edit.sex = 1; state.finish(edit)
        precondition(received.last == edit.calories)
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.profile == edit)
        edit.age = 35; state.finish(edit)
        edit.activity = 3; state.finish(edit)
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.profile == edit && received.last == edit.calories)
        var invalid = edit; invalid.weight = .nan
        state.finish(invalid)
        precondition(state.profile == edit)
        let log = LiftSession(exerciseID:"dbBench",sets:[LiftSet(kg:20,repetitions:12)])
        state.logLift(log)
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.liftLogs == [log])
        state.removeLift(log.id)
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.liftLogs.isEmpty)
        state.logLift(log)
        state.reminderEnabled = true; state.checkInEnabled = true
        state.reminderHour = 17; state.checkInHour = 21
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.reminderEnabled && reloaded.checkInEnabled && reloaded.reminderHour == 17 && reloaded.checkInHour == 21)
        state.mealSwaps = ["0-0":"appleOvernight"]
        state.purchasedFoods = ["oats"]
        state.pantryFoods = ["oats", "milk"]
        state.shoppingCountry = "AZ"
        state.foodPrices = ["AZ:oats":4.5]
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.mealSwaps == state.mealSwaps && reloaded.purchasedFoods == ["oats"])
        precondition(reloaded.pantryFoods == ["oats","milk"] && reloaded.shoppingCountry == "AZ" && reloaded.foodPrices["AZ:oats"] == 4.5)
        state.mealSwaps["0-1"] = "tunaPotato"
        precondition(state.purchasedFoods.isEmpty)
        var body = BodyRecord(weight:78,waist:83)
        body.photo = body.id.uuidString + ".jpg"
        state.addBody(body,photo:Data([1,2,3]))
        let photoURL = state.photoURL(body)!
        precondition(FileManager.default.fileExists(atPath:photoURL.path))
        var guided = GuidedWorkout(profile:edit,day:0,logs:[])
        guided.moves[0].sets[0].kg = 10
        guided.moves[0].sets[0].complete = true
        state.workoutDraft = guided
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.bodyRecords == [body] && reloaded.workoutDraft == guided)
        state.finishWorkout()
        precondition(state.workoutDraft == nil && state.workouts.count == 1)
        precondition(!state.completions.contains(state.completionKey(0)))
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.workouts == state.workouts)
        state.removeBody(body.id)
        precondition(!FileManager.default.fileExists(atPath:photoURL.path))
        state.addBody(body,photo:Data([1,2,3]))
        state.addWater(250); state.addWater(500)
        precondition(state.waterTotal() == 750)
        state.addWater(-1); precondition(state.waterTotal() == 750)
        state.waterGoal = 2300; state.waterReminderEnabled = true; state.waterReminderHour = 16
        let recovery = RecoveryEntry(sleepHours:6.5,fatigue:3)
        state.logRecovery(recovery)
        state.logRecovery(RecoveryEntry(sleepHours:8,fatigue:2))
        precondition(state.recoveryEntries.count == 1 && state.recovery()?.sleepHours == 8)
        let todaySlot = (0..<7).first { day in state.mealDate(day:day).map { Calendar.current.isDateInToday($0) } == true }!
        let meal = NutritionTools.meals(profile:edit,day:todaySlot,swaps:[:])[0]
        state.toggleMeal(day:todaySlot,slot:0,recipe:meal.0,scale:meal.1)
        let snapshot = state.recordedMeal(day:todaySlot,slot:0)!
        state.mealSwaps["\(todaySlot)-0"] = "berryOats"
        precondition(state.recordedMeal(day:todaySlot,slot:0) == snapshot)
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.waterTotal() == 750 && reloaded.waterGoal == 2300)
        precondition(reloaded.waterReminderEnabled && reloaded.waterReminderHour == 16)
        precondition(reloaded.recovery()?.sleepHours == 8 && reloaded.mealRecords == [snapshot])
        state.quickDraft = QuickSession(minutes:10,accumulated:125)
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.quickDraft == state.quickDraft)
        state.finishQuick()
        precondition(state.quickDraft == nil && state.quickSessions.count == 1 && state.quickSessions[0].accumulated == 125)
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.quickSessions == state.quickSessions)
        state.toggleMeal(day:todaySlot,slot:0,recipe:meal.0,scale:meal.1)
        precondition(state.mealRecords.isEmpty)
        state.toggleFavorite("appleOvernight"); state.toggleFavorite("missing-recipe")
        precondition(state.favoriteRecipes == ["appleOvernight"])
        state.mealPrepSettings = MealPrepSettings(days:5,people:2,startDay:1,portions:4)
        state.widgetSharingEnabled = true
        reloaded = AppState(storageURL:file,translationsURL:strings)
        precondition(reloaded.favoriteRecipes == ["appleOvernight"] && reloaded.mealPrepSettings == state.mealPrepSettings && reloaded.widgetSharingEnabled)
        let widgetSnapshot = state.widgetSnapshot()!
        precondition(widgetSnapshot.valid && widgetSnapshot.days.count == 7 && widgetSnapshot.days[0].water == 750)
        precondition(widgetSnapshot.days.dropFirst().allSatisfy { $0.water == 0 })
        precondition(widgetSnapshot.language == state.resolvedLanguage)
        state.widgetSharingEnabled = false
        precondition(state.widgetSnapshot() == nil)
        state.toggleFavorite("appleOvernight"); precondition(state.favoriteRecipes.isEmpty)
        state.deleteData()
        precondition(state.favoriteRecipes.isEmpty && state.mealPrepSettings == MealPrepSettings() && !state.widgetSharingEnabled && state.widgetSnapshot() == nil)
        print("PASS: favorites/prep preferences persist, widget summary generation/opt-out and data deletion")
        precondition(state.waterEntries.isEmpty && state.waterGoal == 2000 && !state.waterReminderEnabled)
        precondition(state.recoveryEntries.isEmpty && state.mealRecords.isEmpty && state.quickSessions.isEmpty && state.quickDraft == nil)
        print("PASS: wellness persistence, one recovery per day, meal snapshots/undo, quick partial sessions and full deletion")
        precondition(state.bodyRecords.isEmpty && state.workouts.isEmpty && state.workoutDraft == nil)
        precondition(!FileManager.default.fileExists(atPath:photoURL.path))
        print("PASS: body/photos/drafts persist; partial workouts stay partial; removing records and deleting data remove photos")
        precondition(!state.reminderEnabled && !state.checkInEnabled)
        print("PASS: reminder choices and hours persist and reset with data deletion")
        precondition(state.liftLogs.isEmpty && !FileManager.default.fileExists(atPath:file.path))
        print("PASS: lift records persist, can be deleted, and are removed with local data deletion")
        subscription.cancel()
        print("PASS: profile updates publish new calories immediately; weight, height, sex, age and activity survive reload; invalid edits rejected")
    }
}
