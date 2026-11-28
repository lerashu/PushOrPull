import Foundation
@main struct WellnessChecks {
    static func main() throws {
        let now = Date(timeIntervalSince1970:1_786_054_500)
        var calendar = Calendar(identifier:.gregorian); calendar.timeZone = TimeZone(secondsFromGMT:0)!; calendar.firstWeekday = 2
        let start = calendar.dateInterval(of:.weekOfYear,for:now)!.start
        let yesterday = calendar.date(byAdding:.day,value:-1,to:now)!
        precondition(WaterEntry(ml:250).valid && !WaterEntry(ml:0).valid && !WaterEntry(ml:3001).valid)
        precondition(RecoveryEntry(sleepHours:4,fatigue:2).adviceKey == "recoveryRest")
        precondition(RecoveryEntry(sleepHours:6,fatigue:2).adviceKey == "recoveryLight")
        precondition(RecoveryEntry(sleepHours:8,fatigue:2).adviceKey == "recoveryNormal")
        precondition(RecoveryEntry(sleepHours:8,fatigue:1,discomfort:true).adviceKey == "recoveryRest")
        precondition(!RecoveryEntry(sleepHours:.nan,fatigue:2).valid)
        for minutes in [10,15,20] {
            var quick = QuickSession(started:now,minutes:minutes)
            quick.resume(at:now); quick.resume(at:now.addingTimeInterval(5))
            precondition(quick.elapsed(at:now.addingTimeInterval(20)) == 20)
            precondition(quick.phase(at:now.addingTimeInterval(119)).key == "quickWarmup")
            precondition(quick.phase(at:now.addingTimeInterval(120)).exerciseID == "squat")
            precondition(quick.phase(at:now.addingTimeInterval(160)).key == "quickRest")
            precondition(quick.phase(at:now.addingTimeInterval(Double(minutes*60-120))).key == "quickCooldown")
            quick.pause(at:now.addingTimeInterval(170))
            precondition(quick.elapsed(at:now.addingTimeInterval(999)) == 170)
            let decoded = try JSONDecoder().decode(QuickSession.self,from:JSONEncoder().encode(quick))
            precondition(decoded == quick && quick.valid)
            quick.resume(at:now.addingTimeInterval(1000))
            precondition(quick.elapsed(at:now.addingTimeInterval(1020)) == 190)
            precondition(quick.phase(at:now.addingTimeInterval(9999)).key == "quickFinished")
            quick.pause(at:now.addingTimeInterval(9999))
            precondition(quick.accumulated == Double(minutes*60))
        }
        precondition(!QuickSession(minutes:11).valid)
        var profile = Profile()
        let main = MealPlan(profile:profile).meals(day:0)[1]
        let prices = Dictionary(uniqueKeysWithValues:Food.all.map { ("AZ:"+$0.id,$0.id == "chicken" ? 100.0:1.0) })
        precondition(NutritionTools.recipeCost(main.0,scale:main.1,country:"AZ",prices:prices) != nil)
        precondition(NutritionTools.recipeCost(main.0,scale:main.1,country:"TR",prices:prices) == nil)
        precondition(NutritionTools.recipeCost(main.0,scale:.nan,country:"AZ",prices:prices) == nil)
        let options = NutritionTools.budgetAlternatives(to:main.0,scale:main.1,profile:profile,country:"AZ",prices:prices)
        precondition(!options.isEmpty)
        for option in options {
            precondition(option.cost < NutritionTools.recipeCost(main.0,scale:main.1,country:"AZ",prices:prices)!)
            precondition(abs(option.recipe.nutrition.calories*option.scale - main.0.nutrition.calories*main.1) < 0.001)
            precondition(option.recipe.nutrition.protein*option.scale >= main.0.nutrition.protein*main.1*0.8)
        }
        precondition(NutritionTools.budgetAlternatives(to:main.0,scale:main.1,profile:profile,country:"AZ",prices:[:]).isEmpty)
        profile.dietary = 1
        precondition(NutritionTools.budgetAlternatives(to:main.0,scale:main.1,profile:profile,country:"AZ",prices:prices).allSatisfy { $0.recipe.vegetarian })
        profile.restrictions = "allergy"
        precondition(NutritionTools.budgetAlternatives(to:main.0,scale:main.1,profile:profile,country:"AZ",prices:prices).isEmpty)
        profile.restrictions = ""
        let full = GuidedWorkout(profile:profile,day:0,logs:[])
        let light = full.lighter()
        precondition(light.valid && light.plannedSets < full.plannedSets)
        precondition(full.moves[0].sets.count == Exercise.plan(profile,day:0)[0].sets)
        let water = [WaterEntry(date:now,ml:250),WaterEntry(date:now,ml:500),WaterEntry(date:yesterday,ml:1000),WaterEntry(date:start.addingTimeInterval(-1),ml:2000),WaterEntry(date:now.addingTimeInterval(3600),ml:2000)]
        let recovery = [RecoveryEntry(date:now,sleepHours:8,fatigue:2),RecoveryEntry(date:yesterday,sleepHours:6,fatigue:2)]
        let meals = [MealRecord(date:now,slot:0,recipeID:"breakfast",calories:500,protein:25)]
        let body = [BodyRecord(date:yesterday,weight:75),BodyRecord(date:now,weight:74.5)]
        var quick = QuickSession(started:yesterday,finished:now,minutes:10,accumulated:300)
        quick.runningSince = nil
        let review = WeeklyReview(water:water,recovery:recovery,meals:meals,body:body,workouts:[],quick:[quick],now:now,calendar:calendar)
        precondition(review.waterDays == 2 && review.averageWater == 875)
        precondition(review.recoveryDays == 2 && review.averageSleep == 7)
        precondition(review.mealDays == 1 && review.averageCalories == 500)
        precondition(review.weightChange == -0.5 && review.quickCount == 1 && review.quickMinutes == 5)
        let empty = WeeklyReview(water:[],recovery:[],meals:[],body:[],workouts:[],quick:[],now:now,calendar:calendar)
        precondition(empty.averageWater == nil && empty.averageSleep == nil && empty.averageCalories == nil && empty.weightChange == nil)
        print("PASS: water/recovery validation, quick phases and pause/resume, country-specific full-price budget comparisons, lighter plans and weekly missing-data handling")
    }
}
