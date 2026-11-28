import Foundation
@main struct Checks {
    static func main() {
        var p = Profile()
        precondition(p.valid)
        precondition(abs(p.calories - 2349.53125) < 0.01)
        precondition(abs(p.restingCalories - 1708.75) < 0.0001)
        precondition(abs(p.maintenanceCalories - 2349.53125) < 0.0001)
        var edited = p
        edited.weight = 80
        precondition(abs(edited.maintenanceCalories - 2418.28125) < 0.0001)
        precondition(edited.protein != p.protein && edited.calories != p.calories)
        edited = p; edited.height = 180
        precondition(abs(edited.maintenanceCalories - 2392.5) < 0.0001)
        edited = p; edited.sex = 1
        precondition(abs(edited.restingCalories - 1542.75) < 0.0001)
        precondition(abs(edited.maintenanceCalories - 2121.28125) < 0.0001)
        edited = p; edited.age = 29
        precondition(abs(edited.maintenanceCalories - 2342.65625) < 0.0001)
        edited = p; edited.activity = 2
        precondition(abs(edited.maintenanceCalories - 2648.5625) < 0.0001)
        edited = p; edited.weight = 40; edited.height = 150; edited.age = 60; edited.activity = 0; edited.goal = 0
        precondition(edited.targetIsLimited && edited.calories == edited.minimumTarget)
        let lowMaintenance = edited.maintenanceCalories
        edited.weight = 45
        precondition(edited.targetIsLimited && edited.maintenanceCalories != lowMaintenance)
        precondition(!edited.calculatedTarget.isNaN)
        edited.weight = .nan; precondition(!edited.valid)
        edited = p; edited.sex = 3; precondition(!edited.valid)
        // Each edit must propagate through both macro targets and meal portions.
        for change in [0,1,2,3,4] {
            var changed = p
            switch change {
            case 0: changed.weight += 10
            case 1: changed.height += 10
            case 2: changed.sex = 1
            case 3: changed.age += 10
            default: changed.activity = 3
            }
            precondition(changed.calories != p.calories)
            precondition(abs(changed.protein*4 + changed.carbs*4 + changed.fat*9 - changed.calories) < 0.001)
            let total = MealPlan(profile:changed).meals(day:0).reduce(0.0) { $0 + $1.0.nutrition.calories*$1.1 }
            precondition(abs(total - changed.calories) < 0.001)
        }
        print("PASS: independent resting/maintenance references and edits to weight, height, sex, age, activity, macros, meals and lower-limit explanation")
        let maintenance = p.calories
        p.goal = 0; precondition(abs(p.calories - (maintenance - 300)) < 0.01)
        p.goal = 1; precondition(abs(p.calories - (maintenance + 250)) < 0.01)
        p.goal = 2
        precondition(abs(p.protein * 4 + p.carbs * 4 + p.fat * 9 - p.calories) < 0.01)
        for day in 0..<7 {
            let meals = MealPlan(profile:p).meals(day:day)
            let calories = meals.reduce(0.0) { $0 + $1.0.nutrition.calories * $1.1 }
            precondition(abs(calories - p.calories) < 0.01)
        }
        p.dietary = 1
        precondition(MealPlan(profile:p).meals(day:3).allSatisfy { $0.0.vegetarian })
        p.training = 2; precondition(Exercise.plan(p,day:0).allSatisfy { $0.muscle == .cardio })
        let totals = Nutrition([Portion(foodID:"chicken",grams:200)])
        precondition(totals.calories == 330 && totals.protein == 62)
        p.age = 17; precondition(!p.valid)
        let restored = try! JSONDecoder().decode(Profile.self,from:Data("{\"sex\":0,\"height\":175,\"weight\":75,\"age\":28,\"days\":3,\"goal\":2,\"training\":0,\"activity\":1,\"dietary\":0,\"restrictions\":\"\",\"eligible\":true}".utf8))
        precondition(restored.location == 0 && !restored.hasDumbbells)
        precondition(Exercise.all.count == 38 && Set(Exercise.all.map(\.id)).count == 38)
        precondition(Recipe.all.count == 30 && Set(Recipe.all.map(\.id)).count == 30)
        precondition(Food.all.count == 32)
        for place in 0...1 {
            for dumbbells in [false,true] {
                for training in 0...2 {
                    for days in 1...6 {
                        var profile = Profile()
                        profile.trainingPlace = place; profile.homeDumbbells = dumbbells
                        profile.training = training; profile.days = days
                        let schedule = Exercise.trainingDays(profile)
                        precondition(schedule.count == days && Set(schedule).count == days)
                        for day in schedule {
                            let exercises = Exercise.plan(profile,day:day)
                            precondition(!exercises.isEmpty)
                            precondition(exercises.allSatisfy { $0.available(for:profile) })
                            if training == 2 { precondition(exercises.allSatisfy { $0.muscle == .cardio }) }
                            if place == 0 && !dumbbells { precondition(exercises.allSatisfy { $0.equipment == .bodyweight }) }
                        }
                        if place == 1 && training != 2 { precondition(Exercise.plan(profile,day:0).contains { $0.weighted }) }
                    }
                }
            }
        }
        var varied = Profile(); varied.dietary = 1
        let ids = (0..<7).flatMap { MealPlan(profile:varied).meals(day:$0).map { $0.0.id } }
        precondition(Set(ids).count >= 12)
        precondition(Recipe.all.allSatisfy { recipe in recipe.ingredients.allSatisfy { portion in Food.all.contains { $0.id == portion.foodID } } })
        print("PASS: legacy profile migration, 38 exercises, 30 recipes, equipment-safe plans for 72 configurations and varied vegetarian week")
        print("PASS: calorie targets, macro energy, 7-day portions, vegetarian meals, cardio, gram scaling and age validation")
    }
}
