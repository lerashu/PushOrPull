import Foundation
@main struct NutritionToolsChecks {
    static func main() {
        var profile = Profile()
        let original = NutritionTools.meals(profile:profile,day:0,swaps:[:])
        let replacements = NutritionTools.alternatives(to:original[0].0,scale:original[0].1,profile:profile)
        precondition(!replacements.isEmpty)
        let replacement = replacements[0]
        let swaps = ["0-0":replacement.0.id]
        let swapped = NutritionTools.meals(profile:profile,day:0,swaps:swaps)
        precondition(swapped[0].0.id == replacement.0.id)
        precondition(abs(swapped[0].0.nutrition.calories * swapped[0].1 - original[0].0.nutrition.calories * original[0].1) < 0.001)
        let list = NutritionTools.shopping(profile:profile,swaps:swaps)
        precondition(!list.isEmpty && list.allSatisfy { $0.grams > 0 && $0.grams.isFinite })
        for item in list {
            var expected = 0.0
            for day in 0..<7 {
                for (recipe,scale) in NutritionTools.meals(profile:profile,day:day,swaps:swaps) {
                    for ingredient in recipe.ingredients where ingredient.foodID == item.id { expected += ingredient.grams * scale * NutritionTools.purchaseFactor(item.id) }
                }
            }
            precondition(item.grams >= expected && item.grams - expected < 10.0001)
        }
        precondition(NutritionTools.meals(profile:profile,day:0,swaps:["0-0":"salmonPlate"])[0].0.id == original[0].0.id)
        profile.dietary = 1
        precondition(NutritionTools.meals(profile:profile,day:0,swaps:["0-1":"salmonPlate"]).allSatisfy { $0.0.vegetarian })
        let pantry = Set(Recipe.all[0].ingredients.map(\.foodID))
        let recipes = NutritionTools.pantryRecipes(profile:profile,pantry:pantry)
        precondition(recipes.first!.ingredients.allSatisfy { pantry.contains($0.foodID) })
        precondition(NutritionTools.pantryRecipes(profile:profile,pantry:[]).isEmpty)
        profile.restrictions = "allergy"
        precondition(NutritionTools.shopping(profile:profile,swaps:[:]).isEmpty)
        precondition(NutritionTools.pantryRecipes(profile:profile,pantry:pantry).isEmpty)
        precondition(NutritionTools.currency(country:"AZ") == "AZN")
        precondition(NutritionTools.currency(country:"TR") == "TRY")
        precondition(NutritionTools.currency(country:"IT") == "EUR")
        precondition(NutritionTools.currency(country:"ZZ") == nil)
        print("PASS: meal swaps, purchase quantities, restrictions, pantry ranking and regional currencies")
    }
}
