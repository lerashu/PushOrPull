import Foundation
@main struct MealPrepChecks {
    static func main() {
        var profile = Profile()
        for days in 3...5 {
            for people in 1...6 {
                for start in 0...(7-days) {
                    let settings = MealPrepSettings(days:days,people:people,startDay:start)
                    let plan = MealPrepPlan(profile:profile,swaps:["0-0":"appleOvernight"],settings:settings)
                    precondition(plan.portions == days*people*4)
                    precondition(abs(plan.nutrition.calories - profile.calories*Double(days*people)) < 0.001)
                    precondition(plan.recipes.allSatisfy { $0.totalScale > 0 && $0.perPortionScale > 0 })
                    for item in plan.shopping {
                        let expected = plan.ingredients.first { $0.foodID == item.id }!.grams*NutritionTools.purchaseFactor(item.id)
                        precondition(item.grams >= expected && item.grams-expected < 10.0001)
                    }
                }
            }
        }
        let recipe = Recipe.all[0]
        let single = MealPrepPlan(recipe:recipe,scale:1.25,portions:5)
        precondition(single.portions == 5 && abs(single.nutrition.calories - recipe.nutrition.calories*6.25) < 0.001)
        precondition(single.recipes[0].perPortionScale == 1.25)
        precondition(MealPrepPlan(recipe:recipe,scale:.nan,portions:5).recipes.isEmpty)
        precondition(MealPrepPlan(profile:profile,swaps:[:],settings:MealPrepSettings(days:5,startDay:3)).recipes.isEmpty)
        profile.dietary = 1
        precondition(MealPrepPlan(profile:profile,swaps:[:],settings:MealPrepSettings()).recipes.allSatisfy { $0.recipe.vegetarian })
        profile.restrictions = "allergy"
        precondition(MealPrepPlan(profile:profile,swaps:[:],settings:MealPrepSettings()).recipes.isEmpty)
        print("PASS: 3–5 day/1–6 person prep combinations, calorie totals, purchase weights, single-recipe scaling and restriction handling")
    }
}
