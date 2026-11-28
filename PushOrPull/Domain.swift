import Foundation

struct Profile: Codable, Equatable {
    var sex = 0
    var height = 175.0
    var weight = 75.0
    var age = 28
    var days = 3
    var goal = 2
    var training = 0
    var activity = 1
    // Optional persisted fields preserve profiles created before location selection existed.
    var trainingPlace: Int? = nil
    var homeDumbbells: Bool? = nil
    var location: Int { trainingPlace ?? 0 }
    var hasDumbbells: Bool { homeDumbbells ?? false }
    var dietary = 0
    var restrictions = ""
    var eligible = false
    var valid: Bool {
        weight.isFinite && height.isFinite && (0...1).contains(sex) &&
        (18...85).contains(age) && (120...230).contains(height) && (35...250).contains(weight) &&
        (0...3).contains(activity) && (0...2).contains(goal)
    }
    // Mifflin–St Jeor resting estimate. Kg, cm, years; no rounded intermediates.
    var restingCalories: Double {
        10 * weight + 6.25 * height - 5 * Double(age) + (sex == 0 ? 5 : -161)
    }
    var activityFactor: Double { [1.2, 1.375, 1.55, 1.725][min(max(activity,0),3)] }
    var maintenanceCalories: Double { restingCalories * activityFactor }
    var goalAdjustment: Double { [-300.0, 250, 0][min(max(goal,0),2)] }
    var calculatedTarget: Double { maintenanceCalories + goalAdjustment }
    // Existing product floor, not a personalized clinical prescription.
    var minimumTarget: Double { sex == 0 ? 1500 : 1200 }
    var targetIsLimited: Bool { calculatedTarget < minimumTarget }
    var calories: Double { max(minimumTarget, calculatedTarget) }
    var protein: Double { weight * 1.6 }
    var fat: Double { calories * 0.3 / 9 }
    var carbs: Double { max(0, (calories - protein * 4 - fat * 9) / 4) }
}

struct Food: Identifiable, Codable {
    let id: String
    let symbol: String
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    // Values per 100 g edible ingredient; demonstration reference data.
    static let all = [
        Food(id:"oats", symbol:"leaf", kcal:389, protein:16.9, carbs:66.3, fat:6.9),
        Food(id:"yogurt", symbol:"cup.and.saucer", kcal:73, protein:10, carbs:3.9, fat:1.9),
        Food(id:"banana", symbol:"leaf.fill", kcal:89, protein:1.1, carbs:22.8, fat:0.3),
        Food(id:"chicken", symbol:"fork.knife", kcal:165, protein:31, carbs:0, fat:3.6),
        Food(id:"rice", symbol:"takeoutbag.and.cup.and.straw", kcal:130, protein:2.7, carbs:28.2, fat:0.3),
        Food(id:"broccoli", symbol:"tree.fill", kcal:35, protein:2.4, carbs:7.2, fat:0.4),
        Food(id:"lentils", symbol:"leaf.circle", kcal:116, protein:9, carbs:20.1, fat:0.4),
        Food(id:"oliveOil", symbol:"drop.fill", kcal:884, protein:0, carbs:0, fat:100),
        Food(id:"salmon", symbol:"fish.fill", kcal:206, protein:22, carbs:0, fat:12),
        Food(id:"potato", symbol:"circle.fill", kcal:87, protein:1.9, carbs:20.1, fat:0.1),
        Food(id:"egg", symbol:"fork.knife", kcal:143, protein:12.6, carbs:0.7, fat:9.5),
        Food(id:"tomato", symbol:"fork.knife", kcal:18, protein:0.9, carbs:3.9, fat:0.2),
        Food(id:"spinach", symbol:"fork.knife", kcal:23, protein:2.9, carbs:3.6, fat:0.4),
        Food(id:"wholeBread", symbol:"fork.knife", kcal:247, protein:13, carbs:41, fat:4.2),
        Food(id:"avocado", symbol:"fork.knife", kcal:160, protein:2, carbs:8.5, fat:14.7),
        Food(id:"berries", symbol:"fork.knife", kcal:50, protein:0.7, carbs:12, fat:0.3),
        Food(id:"apple", symbol:"fork.knife", kcal:52, protein:0.3, carbs:13.8, fat:0.2),
        Food(id:"almonds", symbol:"fork.knife", kcal:579, protein:21.2, carbs:21.6, fat:49.9),
        Food(id:"chickpeas", symbol:"fork.knife", kcal:164, protein:8.9, carbs:27.4, fat:2.6),
        Food(id:"quinoa", symbol:"fork.knife", kcal:120, protein:4.4, carbs:21.3, fat:1.9),
        Food(id:"tuna", symbol:"fork.knife", kcal:116, protein:25.5, carbs:0, fat:0.8),
        Food(id:"wholePasta", symbol:"fork.knife", kcal:149, protein:6, carbs:30.1, fat:1.7),
        Food(id:"turkey", symbol:"fork.knife", kcal:147, protein:30, carbs:0, fat:2.1),
        Food(id:"pepper", symbol:"fork.knife", kcal:31, protein:1, carbs:6, fat:0.3),
        Food(id:"cucumber", symbol:"fork.knife", kcal:15, protein:0.7, carbs:3.6, fat:0.1),
        Food(id:"feta", symbol:"fork.knife", kcal:265, protein:14.2, carbs:3.9, fat:21.5),
        Food(id:"milk", symbol:"fork.knife", kcal:50, protein:3.4, carbs:5, fat:1.8),
        Food(id:"cocoa", symbol:"fork.knife", kcal:228, protein:19.6, carbs:57.9, fat:13.7),
        Food(id:"peanutButter", symbol:"fork.knife", kcal:588, protein:25, carbs:20, fat:50),
        Food(id:"lemon", symbol:"fork.knife", kcal:29, protein:1.1, carbs:9.3, fat:0.3),
        Food(id:"garlic", symbol:"fork.knife", kcal:149, protein:6.4, carbs:33.1, fat:0.5),
        Food(id:"onion", symbol:"fork.knife", kcal:40, protein:1.1, carbs:9.3, fat:0.1)
    ]
}
struct Portion: Identifiable, Codable {
    var id = UUID()
    var foodID: String
    var grams: Double
    var food: Food { Food.all.first { $0.id == foodID } ?? Food.all[0] }
}
struct Nutrition {
    var calories = 0.0, protein = 0.0, carbs = 0.0, fat = 0.0
    init(_ portions: [Portion]) {
        for p in portions {
            let ratio = p.grams / 100
            calories += p.food.kcal * ratio
            protein += p.food.protein * ratio
            carbs += p.food.carbs * ratio
            fat += p.food.fat * ratio
        }
    }
}
enum MealCategory: String, CaseIterable { case breakfastMeal, mainMeal, snackMeal }
struct Recipe: Identifiable {
    let id: String
    let symbol: String
    let ingredients: [Portion]
    let vegetarian: Bool
    let category: MealCategory
    let minutes: Int
    let methodKey: String
    var nutrition: Nutrition { Nutrition(ingredients) }
    static let all: [Recipe] = [
        Recipe(id:"breakfast",symbol:"sunrise.fill",ingredients:[Portion(foodID:"oats",grams:60),Portion(foodID:"yogurt",grams:200),Portion(foodID:"banana",grams:100)],vegetarian:true,category:.breakfastMeal,minutes:5,methodKey:"methodBowl"),
        Recipe(id:"chickenBowl",symbol:"fork.knife",ingredients:[Portion(foodID:"chicken",grams:150),Portion(foodID:"rice",grams:180),Portion(foodID:"broccoli",grams:150),Portion(foodID:"oliveOil",grams:10),Portion(foodID:"garlic",grams:3),Portion(foodID:"lemon",grams:15)],vegetarian:false,category:.mainMeal,minutes:25,methodKey:"methodChicken"),
        Recipe(id:"lentilBowl",symbol:"fork.knife",ingredients:[Portion(foodID:"lentils",grams:250),Portion(foodID:"rice",grams:150),Portion(foodID:"broccoli",grams:150),Portion(foodID:"oliveOil",grams:10),Portion(foodID:"lemon",grams:15)],vegetarian:true,category:.mainMeal,minutes:15,methodKey:"methodWarmBowl"),
        Recipe(id:"salmonPlate",symbol:"fork.knife",ingredients:[Portion(foodID:"salmon",grams:150),Portion(foodID:"potato",grams:250),Portion(foodID:"broccoli",grams:150),Portion(foodID:"oliveOil",grams:5),Portion(foodID:"lemon",grams:15)],vegetarian:false,category:.mainMeal,minutes:30,methodKey:"methodSalmon"),
        Recipe(id:"berryOats",symbol:"sunrise.fill",ingredients:[Portion(foodID:"oats",grams:60),Portion(foodID:"milk",grams:150),Portion(foodID:"yogurt",grams:100),Portion(foodID:"berries",grams:100),Portion(foodID:"almonds",grams:15)],vegetarian:true,category:.breakfastMeal,minutes:5,methodKey:"methodOvernight"),
        Recipe(id:"spinachOmelet",symbol:"sunrise.fill",ingredients:[Portion(foodID:"egg",grams:120),Portion(foodID:"spinach",grams:60),Portion(foodID:"tomato",grams:100),Portion(foodID:"wholeBread",grams:60),Portion(foodID:"oliveOil",grams:5)],vegetarian:true,category:.breakfastMeal,minutes:12,methodKey:"methodOmelet"),
        Recipe(id:"avocadoToast",symbol:"sunrise.fill",ingredients:[Portion(foodID:"wholeBread",grams:80),Portion(foodID:"avocado",grams:70),Portion(foodID:"egg",grams:60),Portion(foodID:"tomato",grams:100),Portion(foodID:"lemon",grams:10)],vegetarian:true,category:.breakfastMeal,minutes:10,methodKey:"methodToast"),
        Recipe(id:"bananaPancakes",symbol:"sunrise.fill",ingredients:[Portion(foodID:"oats",grams:50),Portion(foodID:"banana",grams:100),Portion(foodID:"egg",grams:60),Portion(foodID:"milk",grams:50),Portion(foodID:"oliveOil",grams:3),Portion(foodID:"berries",grams:50)],vegetarian:true,category:.breakfastMeal,minutes:15,methodKey:"methodPancakes"),
        Recipe(id:"cocoaPorridge",symbol:"sunrise.fill",ingredients:[Portion(foodID:"oats",grams:60),Portion(foodID:"milk",grams:200),Portion(foodID:"cocoa",grams:8),Portion(foodID:"banana",grams:80),Portion(foodID:"peanutButter",grams:15)],vegetarian:true,category:.breakfastMeal,minutes:10,methodKey:"methodPorridge"),
        Recipe(id:"medChickpea",symbol:"fork.knife",ingredients:[Portion(foodID:"chickpeas",grams:200),Portion(foodID:"cucumber",grams:100),Portion(foodID:"tomato",grams:120),Portion(foodID:"feta",grams:30),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"lemon",grams:20)],vegetarian:true,category:.mainMeal,minutes:10,methodKey:"methodSalad"),
        Recipe(id:"quinoaChicken",symbol:"fork.knife",ingredients:[Portion(foodID:"chicken",grams:150),Portion(foodID:"quinoa",grams:180),Portion(foodID:"pepper",grams:100),Portion(foodID:"spinach",grams:50),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"lemon",grams:15)],vegetarian:false,category:.mainMeal,minutes:25,methodKey:"methodChicken"),
        Recipe(id:"tunaPasta",symbol:"fork.knife",ingredients:[Portion(foodID:"tuna",grams:130),Portion(foodID:"wholePasta",grams:200),Portion(foodID:"tomato",grams:150),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"garlic",grams:3)],vegetarian:false,category:.mainMeal,minutes:20,methodKey:"methodPasta"),
        Recipe(id:"turkeySkillet",symbol:"fork.knife",ingredients:[Portion(foodID:"turkey",grams:150),Portion(foodID:"pepper",grams:150),Portion(foodID:"onion",grams:60),Portion(foodID:"rice",grams:150),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"garlic",grams:3)],vegetarian:false,category:.mainMeal,minutes:25,methodKey:"methodTurkey"),
        Recipe(id:"lentilSoup",symbol:"fork.knife",ingredients:[Portion(foodID:"lentils",grams:250),Portion(foodID:"tomato",grams:150),Portion(foodID:"onion",grams:60),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"wholeBread",grams:60),Portion(foodID:"garlic",grams:3)],vegetarian:true,category:.mainMeal,minutes:20,methodKey:"methodSoup"),
        Recipe(id:"chickpeaCurry",symbol:"fork.knife",ingredients:[Portion(foodID:"chickpeas",grams:200),Portion(foodID:"tomato",grams:150),Portion(foodID:"spinach",grams:80),Portion(foodID:"yogurt",grams:80),Portion(foodID:"rice",grams:150),Portion(foodID:"oliveOil",grams:5),Portion(foodID:"garlic",grams:3)],vegetarian:true,category:.mainMeal,minutes:20,methodKey:"methodCurry"),
        Recipe(id:"salmonQuinoa",symbol:"fork.knife",ingredients:[Portion(foodID:"salmon",grams:150),Portion(foodID:"quinoa",grams:180),Portion(foodID:"cucumber",grams:100),Portion(foodID:"lemon",grams:20),Portion(foodID:"oliveOil",grams:5)],vegetarian:false,category:.mainMeal,minutes:30,methodKey:"methodSalmon"),
        Recipe(id:"stuffedPepper",symbol:"fork.knife",ingredients:[Portion(foodID:"pepper",grams:200),Portion(foodID:"lentils",grams:180),Portion(foodID:"quinoa",grams:150),Portion(foodID:"tomato",grams:100),Portion(foodID:"feta",grams:30),Portion(foodID:"oliveOil",grams:5)],vegetarian:true,category:.mainMeal,minutes:30,methodKey:"methodPepper"),
        Recipe(id:"chickenSandwich",symbol:"fork.knife",ingredients:[Portion(foodID:"chicken",grams:120),Portion(foodID:"wholeBread",grams:100),Portion(foodID:"avocado",grams:50),Portion(foodID:"tomato",grams:100),Portion(foodID:"yogurt",grams:40)],vegetarian:false,category:.mainMeal,minutes:10,methodKey:"methodSandwich"),
        Recipe(id:"vegetablePasta",symbol:"fork.knife",ingredients:[Portion(foodID:"wholePasta",grams:220),Portion(foodID:"broccoli",grams:120),Portion(foodID:"tomato",grams:150),Portion(foodID:"feta",grams:40),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"garlic",grams:3)],vegetarian:true,category:.mainMeal,minutes:20,methodKey:"methodPasta"),
        Recipe(id:"potatoEggSalad",symbol:"fork.knife",ingredients:[Portion(foodID:"potato",grams:220),Portion(foodID:"egg",grams:120),Portion(foodID:"yogurt",grams:100),Portion(foodID:"cucumber",grams:100),Portion(foodID:"lemon",grams:15)],vegetarian:true,category:.mainMeal,minutes:20,methodKey:"methodSalad"),
        Recipe(id:"berryParfait",symbol:"carrot.fill",ingredients:[Portion(foodID:"yogurt",grams:200),Portion(foodID:"berries",grams:120),Portion(foodID:"oats",grams:25),Portion(foodID:"almonds",grams:10)],vegetarian:true,category:.snackMeal,minutes:5,methodKey:"methodBowl"),
        Recipe(id:"appleYogurt",symbol:"carrot.fill",ingredients:[Portion(foodID:"apple",grams:150),Portion(foodID:"yogurt",grams:150),Portion(foodID:"almonds",grams:15)],vegetarian:true,category:.snackMeal,minutes:5,methodKey:"methodBowl"),
        Recipe(id:"bananaSmoothie",symbol:"carrot.fill",ingredients:[Portion(foodID:"banana",grams:100),Portion(foodID:"milk",grams:200),Portion(foodID:"yogurt",grams:100),Portion(foodID:"peanutButter",grams:15),Portion(foodID:"cocoa",grams:5)],vegetarian:true,category:.snackMeal,minutes:5,methodKey:"methodSmoothie"),
        Recipe(id:"hummusToast",symbol:"carrot.fill",ingredients:[Portion(foodID:"chickpeas",grams:130),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"lemon",grams:20),Portion(foodID:"garlic",grams:2),Portion(foodID:"wholeBread",grams:60),Portion(foodID:"cucumber",grams:100)],vegetarian:true,category:.snackMeal,minutes:10,methodKey:"methodHummus"),
        Recipe(id:"turkeySandwich",symbol:"fork.knife",ingredients:[Portion(foodID:"turkey",grams:120),Portion(foodID:"wholeBread",grams:100),Portion(foodID:"tomato",grams:100),Portion(foodID:"cucumber",grams:80),Portion(foodID:"yogurt",grams:50)],vegetarian:false,category:.mainMeal,minutes:15,methodKey:"methodNewSandwich"),
        Recipe(id:"spinachEggRice",symbol:"fork.knife",ingredients:[Portion(foodID:"rice",grams:180),Portion(foodID:"egg",grams:120),Portion(foodID:"spinach",grams:80),Portion(foodID:"tomato",grams:100),Portion(foodID:"oliveOil",grams:5)],vegetarian:true,category:.mainMeal,minutes:15,methodKey:"methodEggRice"),
        Recipe(id:"tunaPotato",symbol:"fork.knife",ingredients:[Portion(foodID:"potato",grams:220),Portion(foodID:"tuna",grams:130),Portion(foodID:"cucumber",grams:100),Portion(foodID:"tomato",grams:100),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"lemon",grams:20)],vegetarian:false,category:.mainMeal,minutes:20,methodKey:"methodSalad"),
        Recipe(id:"chickpeaQuinoa",symbol:"fork.knife",ingredients:[Portion(foodID:"chickpeas",grams:180),Portion(foodID:"quinoa",grams:150),Portion(foodID:"broccoli",grams:150),Portion(foodID:"oliveOil",grams:8),Portion(foodID:"lemon",grams:20)],vegetarian:true,category:.mainMeal,minutes:15,methodKey:"methodChickpeaBowl"),
        Recipe(id:"appleOvernight",symbol:"sunrise.fill",ingredients:[Portion(foodID:"oats",grams:60),Portion(foodID:"milk",grams:150),Portion(foodID:"yogurt",grams:100),Portion(foodID:"apple",grams:150),Portion(foodID:"almonds",grams:15)],vegetarian:true,category:.breakfastMeal,minutes:5,methodKey:"methodAppleOvernight"),
        Recipe(id:"berrySmoothie",symbol:"carrot.fill",ingredients:[Portion(foodID:"berries",grams:120),Portion(foodID:"banana",grams:80),Portion(foodID:"milk",grams:200),Portion(foodID:"yogurt",grams:150)],vegetarian:true,category:.snackMeal,minutes:5,methodKey:"methodSmoothie"),
    ]
}
struct MealPlan {
    let profile: Profile
    func meals(day: Int) -> [(Recipe, Double)] {
        let available = Recipe.all.filter { profile.dietary != 1 || $0.vegetarian }
        let breakfasts = available.filter { $0.category == .breakfastMeal }
        let mains = available.filter { $0.category == .mainMeal }
        let snacks = available.filter { $0.category == .snackMeal }
        let index = max(0,day)
        let recipes = [breakfasts[index % breakfasts.count], mains[(index*2) % mains.count], mains[(index*2+1) % mains.count], snacks[index % snacks.count]]
        let fractions = [0.25, 0.30, 0.30, 0.15]
        return recipes.enumerated().map { ($0.element, profile.calories * fractions[$0.offset] / $0.element.nutrition.calories) }
    }
}
enum Equipment: String { case bodyweight, dumbbell, barbell, machine, cable, cardioMachine }
enum Muscle: String, CaseIterable { case legs, chest, back, shoulders, arms, core, cardio }
struct Exercise: Identifiable {
    let id: String
    let symbol: String
    let sets: Int
    let reps: String
    let equipment: Equipment
    let muscle: Muscle
    var weighted: Bool { [.dumbbell,.barbell,.machine,.cable].contains(equipment) }
    func available(for profile: Profile) -> Bool {
        profile.location == 1 || equipment == .bodyweight || (profile.hasDumbbells && equipment == .dumbbell)
    }
    static let all: [Exercise] = [
        Exercise(id:"squat",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–15",equipment:.bodyweight,muscle:.legs),
        Exercise(id:"pushup",symbol:"figure.strengthtraining.traditional",sets:3,reps:"8–12",equipment:.bodyweight,muscle:.chest),
        Exercise(id:"lunge",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.bodyweight,muscle:.legs),
        Exercise(id:"plank",symbol:"figure.core.training",sets:3,reps:"20–30 s",equipment:.bodyweight,muscle:.core),
        Exercise(id:"walk",symbol:"figure.walk",sets:1,reps:"20 min",equipment:.bodyweight,muscle:.cardio),
        Exercise(id:"gluteBridge",symbol:"figure.strengthtraining.traditional",sets:3,reps:"12–15",equipment:.bodyweight,muscle:.legs),
        Exercise(id:"calfRaise",symbol:"figure.strengthtraining.traditional",sets:3,reps:"12–15",equipment:.bodyweight,muscle:.legs),
        Exercise(id:"deadBug",symbol:"figure.core.training",sets:3,reps:"8–12",equipment:.bodyweight,muscle:.core),
        Exercise(id:"birdDog",symbol:"figure.core.training",sets:3,reps:"8–12",equipment:.bodyweight,muscle:.core),
        Exercise(id:"sidePlank",symbol:"figure.core.training",sets:2,reps:"20 s",equipment:.bodyweight,muscle:.core),
        Exercise(id:"wallPushup",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–15",equipment:.bodyweight,muscle:.chest),
        Exercise(id:"reverseLunge",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.bodyweight,muscle:.legs),
        Exercise(id:"march",symbol:"figure.walk",sets:1,reps:"10 min",equipment:.bodyweight,muscle:.cardio),
        Exercise(id:"gobletSquat",symbol:"dumbbell.fill",sets:3,reps:"8–12",equipment:.dumbbell,muscle:.legs),
        Exercise(id:"dbRDL",symbol:"dumbbell.fill",sets:3,reps:"8–12",equipment:.dumbbell,muscle:.legs),
        Exercise(id:"dbBench",symbol:"dumbbell.fill",sets:3,reps:"8–12",equipment:.dumbbell,muscle:.chest),
        Exercise(id:"floorPress",symbol:"dumbbell.fill",sets:3,reps:"8–12",equipment:.dumbbell,muscle:.chest),
        Exercise(id:"dbRow",symbol:"dumbbell.fill",sets:3,reps:"10–12",equipment:.dumbbell,muscle:.back),
        Exercise(id:"shoulderPress",symbol:"dumbbell.fill",sets:3,reps:"8–12",equipment:.dumbbell,muscle:.shoulders),
        Exercise(id:"lateralRaise",symbol:"dumbbell.fill",sets:3,reps:"12–15",equipment:.dumbbell,muscle:.shoulders),
        Exercise(id:"bicepsCurl",symbol:"dumbbell.fill",sets:3,reps:"10–12",equipment:.dumbbell,muscle:.arms),
        Exercise(id:"hammerCurl",symbol:"dumbbell.fill",sets:3,reps:"10–12",equipment:.dumbbell,muscle:.arms),
        Exercise(id:"tricepsExtension",symbol:"dumbbell.fill",sets:3,reps:"10–12",equipment:.dumbbell,muscle:.arms),
        Exercise(id:"dbLunge",symbol:"dumbbell.fill",sets:3,reps:"8–12",equipment:.dumbbell,muscle:.legs),
        Exercise(id:"benchPress",symbol:"dumbbell.fill",sets:3,reps:"8–10",equipment:.barbell,muscle:.chest),
        Exercise(id:"barbellSquat",symbol:"dumbbell.fill",sets:3,reps:"8–10",equipment:.barbell,muscle:.legs),
        Exercise(id:"barbellRDL",symbol:"dumbbell.fill",sets:3,reps:"8–10",equipment:.barbell,muscle:.legs),
        Exercise(id:"legPress",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.machine,muscle:.legs),
        Exercise(id:"legCurl",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.machine,muscle:.legs),
        Exercise(id:"legExtension",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.machine,muscle:.legs),
        Exercise(id:"latPulldown",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.cable,muscle:.back),
        Exercise(id:"seatedRow",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.cable,muscle:.back),
        Exercise(id:"chestPress",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.machine,muscle:.chest),
        Exercise(id:"tricepsPushdown",symbol:"figure.strengthtraining.traditional",sets:3,reps:"10–12",equipment:.cable,muscle:.arms),
        Exercise(id:"facePull",symbol:"figure.strengthtraining.traditional",sets:3,reps:"12–15",equipment:.cable,muscle:.shoulders),
        Exercise(id:"treadmill",symbol:"figure.walk",sets:1,reps:"20 min",equipment:.cardioMachine,muscle:.cardio),
        Exercise(id:"bike",symbol:"figure.walk",sets:1,reps:"20 min",equipment:.cardioMachine,muscle:.cardio),
        Exercise(id:"elliptical",symbol:"figure.walk",sets:1,reps:"15 min",equipment:.cardioMachine,muscle:.cardio),
    ]
    static func trainingDays(_ profile: Profile) -> [Int] {
        let days = min(max(profile.days,1),6)
        return (0..<days).map { $0 * 7 / days }
    }
    static func plan(_ profile: Profile, day: Int) -> [Exercise] {
        let ordinal = trainingDays(profile).firstIndex(of:day) ?? max(0,day)
        let routines: [[String]]
        if profile.training == 2 {
            routines = profile.location == 1 ? [["treadmill","bike"],["elliptical","walk"]] : [["walk","march"],["march","walk"]]
        } else if profile.location == 1 {
            if profile.training == 1 {
                routines = [["benchPress","latPulldown","shoulderPress","seatedRow","bicepsCurl","tricepsPushdown"],["legPress","barbellRDL","legCurl","calfRaise","deadBug","plank"]]
            } else {
                routines = [["legPress","chestPress","latPulldown","dbRDL","lateralRaise","plank"],["gobletSquat","dbBench","seatedRow","legCurl","bicepsCurl","deadBug"],["barbellSquat","benchPress","dbRow","gluteBridge","facePull","sidePlank"]]
            }
        } else if profile.hasDumbbells {
            if profile.training == 1 {
                routines = [["floorPress","dbRow","shoulderPress","lateralRaise","bicepsCurl","tricepsExtension"],["gobletSquat","dbRDL","dbLunge","calfRaise","deadBug","plank"]]
            } else {
                routines = [["gobletSquat","floorPress","dbRow","dbRDL","shoulderPress","plank"],["dbLunge","pushup","dbRow","gluteBridge","hammerCurl","deadBug"],["squat","floorPress","dbRDL","lateralRaise","bicepsCurl","sidePlank"]]
            }
        } else {
            if profile.training == 1 {
                routines = [["pushup","wallPushup","birdDog","deadBug","sidePlank"],["squat","reverseLunge","gluteBridge","calfRaise","plank"]]
            } else {
                routines = [["squat","pushup","gluteBridge","birdDog","plank"],["reverseLunge","wallPushup","calfRaise","deadBug","sidePlank"],["lunge","pushup","gluteBridge","birdDog","deadBug"]]
            }
        }
        return routines[ordinal % routines.count].compactMap { id in all.first { $0.id == id && $0.available(for:profile) } }
    }
}


// Shopping quantities are converted from edible recipe weights to purchase weights.
struct ShoppingItem: Identifiable {
    let id: String
    let grams: Double
}
enum NutritionTools {
    static func meals(profile: Profile, day: Int, swaps: [String:String], ingredients: [String:[String:String]] = [:]) -> [(Recipe,Double)] {
        guard profile.valid, profile.restrictions.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return [] }
        return MealPlan(profile:profile).meals(day:day).enumerated().map { slot, original in
            guard let id = swaps["\(day)-\(slot)"], let replacement = Recipe.all.first(where: { $0.id == id }), replacement.category == original.0.category, profile.dietary != 1 || replacement.vegetarian else { return original }
            return (replacement, original.0.nutrition.calories * original.1 / replacement.nutrition.calories)
        }.map { ($0.0.adapted(ingredients[$0.0.id] ?? [:]),$0.1) }
    }
    static func alternatives(to recipe: Recipe, scale: Double, profile: Profile, ingredients: [String:[String:String]] = [:]) -> [(Recipe,Double)] {
        Recipe.all.map { $0.adapted(ingredients[$0.id] ?? [:]) }.filter { $0.id != recipe.id && $0.category == recipe.category && (profile.dietary != 1 || $0.vegetarian) }.map {
            ($0,recipe.nutrition.calories * scale / $0.nutrition.calories)
        }.sorted { abs($0.0.nutrition.protein * $0.1 - recipe.nutrition.protein * scale) < abs($1.0.nutrition.protein * $1.1 - recipe.nutrition.protein * scale) }
    }
    static func purchaseFactor(_ id: String) -> Double {
        // Cooked grain/legume weights to dry; cooked meat to raw; peeled fruit to whole.
        switch id {
        case "rice", "quinoa": return 1 / 3
        case "wholePasta": return 1 / 2.5
        case "lentils", "chickpeas": return 1 / 2.5
        case "chicken", "turkey", "salmon": return 1 / 0.75
        case "banana": return 1 / 0.65
        case "avocado": return 1 / 0.70
        case "egg": return 1 / 0.88
        default: return 1
        }
    }
    static func shopping(profile: Profile, swaps: [String:String], ingredients: [String:[String:String]] = [:]) -> [ShoppingItem] {
        var totals: [String:Double] = [:]
        for day in 0..<7 {
            for (recipe,scale) in meals(profile:profile,day:day,swaps:swaps,ingredients:ingredients) {
                for ingredient in recipe.ingredients { totals[ingredient.foodID,default:0] += ingredient.grams * scale * purchaseFactor(ingredient.foodID) }
            }
        }
        return totals.keys.sorted().map { ShoppingItem(id:$0,grams:ceil(totals[$0]! / 10) * 10) }
    }
    static func pantryRecipes(profile: Profile, pantry: Set<String>, ingredients: [String:[String:String]] = [:]) -> [Recipe] {
        guard profile.valid, profile.restrictions.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, !pantry.isEmpty else { return [] }
        return Recipe.all.map { $0.adapted(ingredients[$0.id] ?? [:]) }.filter { (profile.dietary != 1 || $0.vegetarian) && $0.ingredients.contains(where:{ pantry.contains($0.foodID) }) }.sorted {
            let left = $0.ingredients.filter { !pantry.contains($0.foodID) }.count
            let right = $1.ingredients.filter { !pantry.contains($0.foodID) }.count
            return left == right ? $0.id < $1.id : left < right
        }
    }
    private static let currencies: [String:String] = {
        var result: [String:String] = [:]
        for identifier in Locale.availableIdentifiers {
            let locale = Locale(identifier:identifier)
            if let region = locale.region?.identifier, let currency = locale.currency?.identifier, result[region] == nil { result[region] = currency }
        }
        return result
    }()
    static func currency(country: String) -> String? { currencies[country] }
}

struct WaterEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var ml: Int
    var valid: Bool { (1...3000).contains(ml) && date.timeIntervalSince1970.isFinite }
}
struct RecoveryEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var sleepHours: Double
    var fatigue: Int
    var discomfort = false
    var valid: Bool { sleepHours.isFinite && (0...16).contains(sleepHours) && (1...5).contains(fatigue) && date.timeIntervalSince1970.isFinite }
    var adviceKey: String {
        if discomfort || fatigue == 5 || sleepHours < 5 { return "recoveryRest" }
        if sleepHours < 7 || fatigue >= 4 { return "recoveryLight" }
        return "recoveryNormal"
    }
}
struct MealRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var slot: Int
    var recipeID: String
    var calories: Double
    var protein: Double
    var valid: Bool { (0..<4).contains(slot) && Recipe.all.contains { $0.id == recipeID } && calories.isFinite && calories > 0 && calories <= 10000 && protein.isFinite && protein >= 0 && protein <= 1000 && date.timeIntervalSince1970.isFinite }
}
struct QuickSession: Codable, Identifiable, Equatable {
    var id = UUID()
    var started = Date()
    var finished: Date?
    var minutes: Int
    var accumulated: Double = 0
    var runningSince: Date?
    var valid: Bool { [10,15,20].contains(minutes) && accumulated.isFinite && (0...Double(minutes*60)).contains(accumulated) && started.timeIntervalSince1970.isFinite && (runningSince == nil || runningSince!.timeIntervalSince1970.isFinite) && (finished == nil || finished!.timeIntervalSince1970.isFinite) }
    func elapsed(at now: Date) -> Double {
        min(Double(minutes*60),max(0,accumulated + max(0,runningSince.map { now.timeIntervalSince($0) } ?? 0)))
    }
    mutating func pause(at now: Date) { accumulated = elapsed(at:now); runningSince = nil }
    mutating func resume(at now: Date) { if finished == nil && runningSince == nil && elapsed(at:now) < Double(minutes*60) { runningSince = now } }
    func phase(at now: Date) -> QuickPhase {
        let seconds = Int(elapsed(at:now))
        if seconds >= minutes*60 { return QuickPhase(key:"quickFinished",exerciseID:nil,remaining:0) }
        if seconds < 120 { return QuickPhase(key:"quickWarmup",exerciseID:"march",remaining:120-seconds) }
        if seconds >= minutes*60-120 { return QuickPhase(key:"quickCooldown",exerciseID:"march",remaining:minutes*60-seconds) }
        let minute = (seconds-120)/60, position = (seconds-120)%60
        let ids = ["squat","wallPushup","birdDog","gluteBridge","calfRaise","march"]
        return QuickPhase(key:position < 40 ? "quickMove":"quickRest",exerciseID:ids[minute % ids.count],remaining:position < 40 ? 40-position:60-position)
    }
}
struct QuickPhase { let key: String; let exerciseID: String?; let remaining: Int }
struct BudgetOption: Identifiable {
    var id: String { recipe.id }
    let recipe: Recipe
    let scale: Double
    let cost: Double
}
extension NutritionTools {
    static func recipeCost(_ recipe: Recipe,scale: Double,country: String,prices: [String:Double]) -> Double? {
        guard scale.isFinite, scale > 0 else { return nil }
        var total = 0.0
        for portion in recipe.ingredients {
            guard let price = prices[country + ":" + portion.foodID], price.isFinite, (0...1_000_000).contains(price) else { return nil }
            total += portion.grams * scale * purchaseFactor(portion.foodID) / 1000 * price
        }
        return total.isFinite ? total:nil
    }
    static func budgetAlternatives(to recipe: Recipe,scale: Double,profile: Profile,country: String,prices: [String:Double], ingredients: [String:[String:String]] = [:]) -> [BudgetOption] {
        guard profile.valid, profile.restrictions.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
              let originalCost = recipeCost(recipe,scale:scale,country:country,prices:prices) else { return [] }
        let targetProtein = recipe.nutrition.protein * scale
        return alternatives(to:recipe,scale:scale,profile:profile,ingredients:ingredients).compactMap { item in
            guard item.0.nutrition.protein * item.1 >= targetProtein * 0.8,
                  let cost = recipeCost(item.0,scale:item.1,country:country,prices:prices), cost < originalCost else { return nil }
            return BudgetOption(recipe:item.0,scale:item.1,cost:cost)
        }.sorted { $0.cost == $1.cost ? $0.id < $1.id : $0.cost < $1.cost }
    }
}
struct WeeklyReview {
    let interval: DateInterval
    let waterDays: Int
    let averageWater: Double?
    let recoveryDays: Int
    let averageSleep: Double?
    let mealDays: Int
    let loggedMeals: Int
    let averageCalories: Double?
    let weightChange: Double?
    let guidedCount: Int
    let quickCount: Int
    let quickMinutes: Double
    init(water: [WaterEntry],recovery: [RecoveryEntry],meals: [MealRecord],body: [BodyRecord],workouts: [GuidedWorkout],quick: [QuickSession],now: Date = Date(),calendar: Calendar = .current) {
        interval = calendar.dateInterval(of:.weekOfYear,for:now) ?? DateInterval(start:calendar.startOfDay(for:now),duration:7*86400)
        let start = interval.start, end = interval.end
        func inWeek(_ date: Date) -> Bool { date >= start && date < end && date <= now }
        let waterInWeek = water.filter { $0.valid && inWeek($0.date) }
        let waterTotals = Dictionary(grouping:waterInWeek,by:{ calendar.startOfDay(for:$0.date) }).values.map { $0.reduce(0) { $0 + $1.ml } }
        waterDays = waterTotals.count; averageWater = waterTotals.isEmpty ? nil:Double(waterTotals.reduce(0,+))/Double(waterTotals.count)
        let sleepInWeek = Dictionary(grouping:recovery.filter { $0.valid && inWeek($0.date) },by:{ calendar.startOfDay(for:$0.date) }).values.compactMap { $0.max { $0.date < $1.date } }
        recoveryDays = sleepInWeek.count; averageSleep = sleepInWeek.isEmpty ? nil:sleepInWeek.map(\.sleepHours).reduce(0,+)/Double(sleepInWeek.count)
        let mealsInWeek = meals.filter { $0.valid && inWeek($0.date) }
        mealDays = Set(mealsInWeek.map { calendar.startOfDay(for:$0.date) }).count; loggedMeals = mealsInWeek.count
        averageCalories = mealDays == 0 ? nil:mealsInWeek.map(\.calories).reduce(0,+)/Double(mealDays)
        let weights = body.filter { $0.valid && inWeek($0.date) }.sorted { $0.date < $1.date }
        weightChange = weights.count < 2 ? nil:weights.last!.weight - weights.first!.weight
        guidedCount = workouts.filter { $0.valid && $0.finished.map(inWeek) == true }.count
        let quickInWeek = quick.filter { $0.valid && $0.finished.map(inWeek) == true }
        quickCount = quickInWeek.count; quickMinutes = quickInWeek.map(\.accumulated).reduce(0,+)/60
    }
}

struct MealPrepSettings: Codable, Equatable {
    var days = 3
    var people = 1
    var startDay = 0
    var portions = 3
    var valid: Bool { (3...5).contains(days) && (1...6).contains(people) && (0...(7-days)).contains(startDay) && (1...20).contains(portions) }
}
struct PrepRecipe: Identifiable {
    var id: String { recipe.id }
    let recipe: Recipe
    let totalScale: Double
    let portions: Int
    var perPortionScale: Double { totalScale / Double(portions) }
}
struct MealPrepPlan {
    let recipes: [PrepRecipe]
    var ingredients: [Portion] {
        var totals: [String:Double] = [:]
        for batch in recipes {
            for portion in batch.recipe.ingredients { totals[portion.foodID,default:0] += portion.grams * batch.totalScale }
        }
        return totals.keys.sorted().map { Portion(foodID:$0,grams:totals[$0]!) }
    }
    var shopping: [ShoppingItem] { ingredients.map { ShoppingItem(id:$0.foodID,grams:ceil($0.grams * NutritionTools.purchaseFactor($0.foodID)/10)*10) } }
    var nutrition: Nutrition { Nutrition(ingredients) }
    var portions: Int { recipes.reduce(0) { $0 + $1.portions } }
    init(profile: Profile,swaps: [String:String],settings: MealPrepSettings, ingredients: [String:[String:String]] = [:]) {
        guard settings.valid else { recipes = []; return }
        var totals: [String:(Recipe,Double,Int)] = [:]
        for day in settings.startDay..<(settings.startDay+settings.days) {
            for (recipe,scale) in NutritionTools.meals(profile:profile,day:day,swaps:swaps,ingredients:ingredients) {
                let existing = totals[recipe.id]
                totals[recipe.id] = (recipe,(existing?.1 ?? 0)+scale*Double(settings.people),(existing?.2 ?? 0)+settings.people)
            }
        }
        recipes = totals.keys.sorted().map { let total = totals[$0]!; return PrepRecipe(recipe:total.0,totalScale:total.1,portions:total.2) }
    }
    init(recipe: Recipe,scale: Double,portions: Int) {
        guard scale.isFinite, scale > 0, scale <= 20, (1...20).contains(portions) else { recipes = []; return }
        recipes = [PrepRecipe(recipe:recipe,totalScale:scale*Double(portions),portions:portions)]
    }
}

// Substitutions preserve the ingredient's energy, using the same edible/cooked weights.
// Families constrain culinary compatibility; users must still check allergies and cooking instructions.
enum IngredientOptions {
    static let families = [["chicken","turkey","salmon","tuna"], ["rice","quinoa","wholePasta","potato"],
                           ["lentils","chickpeas"], ["broccoli","spinach","pepper"], ["tomato","cucumber"],
                           ["banana","apple","berries"], ["almonds","peanutButter"], ["yogurt","milk"]]
    static func alternatives(_ id: String) -> [Food] {
        let ids = families.first { $0.contains(id) } ?? []
        return Food.all.filter { ids.contains($0.id) && $0.id != id }
    }
    static func valid(_ overrides: [String:[String:String]]) -> Bool {
        overrides.count <= Recipe.all.count && overrides.allSatisfy { recipeID, swaps in
            guard let recipe = Recipe.all.first(where:{ $0.id == recipeID }), swaps.count <= recipe.ingredients.count else { return false }
            return swaps.allSatisfy { source,target in recipe.ingredients.contains { $0.foodID == source } && alternatives(source).contains { $0.id == target } }
        }
    }
}
extension Recipe {
    func adapted(_ replacements: [String:String]) -> Recipe {
        let portions = ingredients.map { portion -> Portion in
            guard let target = replacements[portion.foodID], let food = IngredientOptions.alternatives(portion.foodID).first(where:{ $0.id == target }) else { return portion }
            return Portion(id:portion.id,foodID:target,grams:portion.grams * portion.food.kcal / food.kcal)
        }
        return Recipe(id:id,symbol:symbol,ingredients:portions,vegetarian:vegetarian,category:category,minutes:minutes,methodKey:methodKey)
    }
}
struct PersonalRecord: Identifiable {
    let id: String
    let kg: Double
    let repetitions: Int
    let date: Date
    static func records(_ logs: [LiftSession],now: Date = Date()) -> [PersonalRecord] {
        Exercise.all.filter(\.weighted).compactMap { exercise in
            let sessions = logs.filter { $0.exerciseID == exercise.id && $0.valid && $0.date <= now && $0.goodTechnique && !$0.pain }
            let candidates = sessions.flatMap { log in log.sets.map { PersonalRecord(id:exercise.id,kg:$0.kg,repetitions:$0.repetitions,date:log.date) } }
            return candidates.max { a,b in a.kg == b.kg ? (a.repetitions == b.repetitions ? a.date < b.date : a.repetitions < b.repetitions) : a.kg < b.kg }
        }
    }
}

struct WorkoutAppointment: Codable, Identifiable, Equatable {
    var id: Int { sourceDay }
    var sourceDay: Int
    var weekday: Int
    var hour = 18
    var minute = 0
    var valid: Bool { (0..<7).contains(sourceDay) && (0..<7).contains(weekday) && (0..<24).contains(hour) && (0..<60).contains(minute) }
    func date(week: Date,calendar: Calendar = .current) -> Date? {
        guard valid,let day = calendar.date(byAdding:.day,value:weekday,to:week) else { return nil }
        return calendar.date(bySettingHour:hour,minute:minute,second:0,of:day)
    }
}
struct WorkoutWeek: Codable, Equatable {
    var start: Date
    var appointments: [WorkoutAppointment]
    var valid: Bool { start.timeIntervalSince1970.isFinite && (1...6).contains(appointments.count) && appointments.allSatisfy(\.valid) && Set(appointments.map(\.weekday)).count == appointments.count && Set(appointments.map(\.sourceDay)).count == appointments.count }
}
struct FlexibleGoals: Codable, Equatable {
    var workoutDays = 3
    var waterDays = 4
    var mealDays = 4
    var valid: Bool { (1...6).contains(workoutDays) && (1...7).contains(waterDays) && (1...7).contains(mealDays) }
}
struct BatchDish: Codable, Identifiable {
    var id = UUID()
    var name: String
    var ingredients: [Portion]
    var cookedGrams: Double
    var servingGrams: Double
    var createdAt = Date()
    var valid: Bool {
        !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && name.count <= 120 && (1...50).contains(ingredients.count) &&
        ingredients.allSatisfy { p in Food.all.contains { $0.id == p.foodID } && p.grams.isFinite && p.grams > 0 && p.grams <= 20000 } &&
        cookedGrams.isFinite && cookedGrams > 0 && cookedGrams <= 100000 && servingGrams.isFinite && servingGrams > 0 && servingGrams <= cookedGrams && createdAt.timeIntervalSince1970.isFinite
    }
    var servingNutrition: Nutrition { guard valid else { return Nutrition([]) }; return Nutrition(ingredients.map { Portion(foodID:$0.foodID,grams:$0.grams * servingGrams / cookedGrams) }) }
}
struct PackagedProduct: Codable, Identifiable {
    var id: String { barcode }
    let barcode: String
    let name: String
    let brand: String
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let fetchedAt: Date
    var valid: Bool {
        Self.validBarcode(barcode) && !name.isEmpty && name.count <= 300 && brand.count <= 300 &&
        calories.isFinite && (0...1000).contains(calories) && [protein,carbs,fat].allSatisfy { $0.isFinite && (0...100).contains($0) }
    }
    static func validBarcode(_ code: String) -> Bool {
        guard [8,12,13,14].contains(code.count),code.utf8.allSatisfy({ (48...57).contains($0) }) else { return false }
        let digits = code.utf8.map { Int($0-48) }
        let sum = digits.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset.isMultiple(of:2) ? 3:1) }
        return (10-sum%10)%10 == digits.last
    }
    func nutrition(grams: Double) -> Nutrition? {
        guard valid,grams.isFinite,grams > 0,grams <= 5000 else { return nil }
        var value = Nutrition([]); let ratio = grams/100
        value.calories = calories*ratio; value.protein = protein*ratio; value.carbs = carbs*ratio; value.fat = fat*ratio
        return value
    }
    static func decode(_ data: Data,barcode: String,language: String,now: Date = Date()) throws -> PackagedProduct {
        guard data.count <= 1_000_000,validBarcode(barcode),let root = try JSONSerialization.jsonObject(with:data) as? [String:Any],root["status"] as? Int == 1,
              let product = root["product"] as? [String:Any],let nutrients = product["nutriments"] as? [String:Any] else { throw ProductFailure.missing }
        func number(_ key: String) -> Double? { (nutrients[key] as? NSNumber)?.doubleValue }
        // No per-serving/prepared substitution: only the provider's per-100-g product values.
        guard let calories = number("energy-kcal_100g") ?? number("energy-kj_100g").map({ $0/4.184 }),let protein = number("proteins_100g"),let carbs = number("carbohydrates_100g"),let fat = number("fat_100g") else { throw ProductFailure.incomplete }
        let name = (product["product_name_" + language] as? String).flatMap { $0.isEmpty ? nil:$0 } ?? product["product_name"] as? String ?? ""
        let result = PackagedProduct(barcode:barcode,name:String(name.prefix(300)),brand:String((product["brands"] as? String ?? "").prefix(300)),calories:calories,protein:protein,carbs:carbs,fat:fat,fetchedAt:now)
        guard result.valid else { throw ProductFailure.incomplete }
        return result
    }
}
enum ProductFailure: Error { case missing, incomplete, rateLimited, unavailable }
struct ProductRecord: Codable, Identifiable {
    var unit: String? = nil
    var id = UUID()
    var date = Date()
    var product: PackagedProduct
    var grams: Double
    var valid: Bool { (unit == nil || ["g","mL"].contains(unit!)) && product.valid && product.nutrition(grams:grams) != nil && date.timeIntervalSince1970.isFinite }
}
struct FeatureData: Codable {
    var growth: GrowthData? = nil
    var dailySupport: DailySupportData? = nil
    var personalTools: PersonalToolsData? = nil
    var trainingTools: TrainingToolsData? = nil
    var scheduleReminders: Bool? = nil
    var week: WorkoutWeek? = nil
    var exerciseSwaps: [String:String] = [:]
    var goals = FlexibleGoals()
    var products: [PackagedProduct] = []
    var productRecords: [ProductRecord] = []
    var dishes: [BatchDish] = []
    var valid: Bool {
        (growth?.valid ?? true) && (dailySupport?.valid ?? true) && (personalTools?.valid ?? true) && (trainingTools?.valid ?? true) && (week?.valid ?? true) && goals.valid && exerciseSwaps.count <= Exercise.all.count &&
        exerciseSwaps.allSatisfy { source,target in Exercise.all.contains { $0.id == source } && Exercise.all.contains { $0.id == target } && source != target } &&
        products.count <= 500 && products.allSatisfy(\.valid) && productRecords.count <= 20000 && productRecords.allSatisfy(\.valid) && dishes.count <= 500 && dishes.allSatisfy(\.valid)
    }
}
struct GoalProgress {
    let workouts: Int, water: Int, meals: Int
    static func count(goals: FlexibleGoals,completions: Set<String>,workouts: [GuidedWorkout],quick: [QuickSession],water: [WaterEntry],waterGoal: Int,meals: [MealRecord],products: [ProductRecord],now: Date = Date(),calendar: Calendar = .current) -> GoalProgress {
        guard let week = calendar.dateInterval(of:.weekOfYear,for:now) else { return GoalProgress(workouts:0,water:0,meals:0) }
        func inside(_ date: Date) -> Bool { date >= week.start && date < week.end && date <= now }
        var days = Set(workouts.filter { $0.valid && $0.allComplete && $0.finished.map(inside) == true }.compactMap(\.finished).map { calendar.startOfDay(for:$0) })
        days.formUnion(quick.filter { $0.valid && $0.accumulated >= Double($0.minutes*60)-1 && $0.finished.map(inside) == true }.compactMap(\.finished).map { calendar.startOfDay(for:$0) })
        for day in 0..<7 { if let date = calendar.date(byAdding:.day,value:day,to:week.start),inside(date),completions.contains("\(Int(week.start.timeIntervalSince1970))-\(day)") { days.insert(calendar.startOfDay(for:date)) } }
        var totals: [Date:Int] = [:]
        for entry in water where entry.valid && inside(entry.date) { totals[calendar.startOfDay(for:entry.date),default:0] += entry.ml }
        let mealDays = Set(meals.filter { $0.valid && inside($0.date) }.map { calendar.startOfDay(for:$0.date) } + products.filter { $0.valid && inside($0.date) }.map { calendar.startOfDay(for:$0.date) })
        return GoalProgress(workouts:days.count,water:totals.values.filter { $0 >= waterGoal }.count,meals:mealDays.count)
    }
}

struct ProgressExportRow {
    let date: Date
    let type: String
    let name: String
    let value: String
    let unit: String
    let calories: String
    let protein: String
    let carbs: String
    let fat: String
    var columns: [String] { let formatter = ISO8601DateFormatter(); return [type,formatter.string(from:date),name,value,unit,calories,protein,carbs,fat] }
}
enum ProgressCSV {
    static func cell(_ text: String) -> String {
        let first = text.trimmingCharacters(in:.whitespacesAndNewlines).first
        let safe = first.map { "=+-@".contains($0) } == true || text.first == "\t" || text.first == "\r" ? "'" + text:text
        return "\"" + safe.replacingOccurrences(of:"\"",with:"\"\"") + "\""
    }
    static func encode(headers: [String],rows: [ProgressExportRow]) -> Data {
        let lines = [headers] + rows.map(\.columns)
        return Data(("\u{FEFF}" + lines.map { $0.map(cell).joined(separator:",") }.joined(separator:"\r\n") + "\r\n").utf8)
    }
}

struct RoutineMove: Codable, Identifiable, Equatable {
    var id: String { exerciseID }
    var exerciseID: String
    var sets = 3
    var amount = 10
    var pairNext = false
    var valid: Bool {
        guard let exercise = Exercise.all.first(where:{ $0.id == exerciseID }) else { return false }
        return (1...10).contains(sets) && (1...(exercise.timed ? 7200:(exercise.weighted ? 50:200))).contains(amount)
    }
}
struct CustomRoutine: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var moves: [RoutineMove]
    var restSeconds = 60
    var valid: Bool {
        guard !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,name.count <= 80,(1...20).contains(moves.count),Set(moves.map(\.id)).count == moves.count,moves.allSatisfy(\.valid),(15...300).contains(restSeconds),moves.reduce(0,{ $0+$1.sets }) <= 100 else { return false }
        for index in moves.indices where moves[index].pairNext {
            guard index+1 < moves.count,!(index > 0 && moves[index-1].pairNext),!moves[index+1].pairNext,moves[index].sets == moves[index+1].sets else { return false }
            guard let first = Exercise.all.first(where:{ $0.id == moves[index].id }),let second = Exercise.all.first(where:{ $0.id == moves[index+1].id }),first.muscle != .cardio,second.muscle != .cardio else { return false }
        }
        return true
    }
    func available(_ profile: Profile) -> Bool { valid && moves.allSatisfy { move in Exercise.all.contains { $0.id == move.id && $0.available(for:profile) } } }
}
struct TrainingToolsData: Codable {
    var routines: [CustomRoutine] = []
    var progressStart: Date? = nil
    var displayName = ""
    var challenges: [PartnerChallenge] = []
    var valid: Bool {
        routines.count <= 50 && Set(routines.map(\.id)).count == routines.count && routines.allSatisfy(\.valid) &&
        (progressStart == nil || progressStart!.timeIntervalSince1970.isFinite && progressStart!.timeIntervalSince1970 >= 0 && progressStart! <= Date().addingTimeInterval(300)) && displayName.count <= 40 && challenges.count <= 20 && Set(challenges.map(\.id)).count == challenges.count && challenges.allSatisfy(\.valid)
    }
}
struct PreparationStep: Identifiable {
    var id: String { key }
    let key: String
    let seconds: Int
    let symbol: String
    var exerciseID: String? = nil
}
enum Preparation {
    static func steps(exerciseIDs: [String],coolDown: Bool) -> [PreparationStep] {
        let exercises = exerciseIDs.compactMap { id in Exercise.all.first { $0.id == id } }
        let muscles = Set(exercises.map { $0.muscle.rawValue })
        if coolDown {
            var result = [PreparationStep(key:"prepSlowWalk",seconds:60,symbol:"figure.walk")]
            if muscles.contains("legs") || muscles.contains("cardio") { result.append(PreparationStep(key:"prepLegStretch",seconds:40,symbol:"figure.flexibility")) }
            if !muscles.isDisjoint(with:["chest","back","shoulders","arms"]) { result.append(PreparationStep(key:"prepUpperStretch",seconds:40,symbol:"figure.flexibility")) }
            result.append(PreparationStep(key:"prepBreathing",seconds:45,symbol:"wind")); return result
        }
        var result = [PreparationStep(key:"prepEasyMarch",seconds:90,symbol:"figure.walk",exerciseID:"march")]
        if muscles.contains("legs") || muscles.contains("cardio") { result.append(PreparationStep(key:"prepHipHinge",seconds:45,symbol:"figure.flexibility")); result.append(PreparationStep(key:"prepEasySquat",seconds:45,symbol:"figure.strengthtraining.functional",exerciseID:"squat")) }
        if !muscles.isDisjoint(with:["chest","back","shoulders","arms"]) { result.append(PreparationStep(key:"prepShoulders",seconds:45,symbol:"figure.flexibility")) }
        if let first = exercises.first { result.append(PreparationStep(key:"prepRehearsal",seconds:90,symbol:"dumbbell",exerciseID:first.id)) }
        return result
    }
}
struct EightWeekPoint: Identifiable {
    var id: Int { week }
    let week: Int
    let start: Date
    let end: Date
    let weight: Double?
    let waist: Double?
    let load: Double?
    let repetitions: Int?
    let sessions: Int
}
struct EightWeekReport {
    let weeks: [EightWeekPoint]
    let firstBody: BodyRecord?
    let lastBody: BodyRecord?
    let firstWaist: BodyRecord?
    let lastWaist: BodyRecord?
    let firstLift: LiftSession?
    let lastLift: LiftSession?
    static func build(start: Date,exerciseID: String,body: [BodyRecord],lifts: [LiftSession],workouts: [GuidedWorkout],now: Date = Date(),calendar: Calendar = .current) -> EightWeekReport {
        let start = calendar.startOfDay(for:start),end = calendar.date(byAdding:.day,value:56,to:start)!
        let body = body.filter { $0.valid && $0.date >= start && $0.date < end && $0.date <= now }.sorted { $0.date < $1.date }
        let waists = body.filter { $0.waist != nil }
        let lifts = lifts.filter { $0.valid && $0.exerciseID == exerciseID && $0.goodTechnique && !$0.pain && $0.date >= start && $0.date < end && $0.date <= now }.sorted { $0.date < $1.date }
        var weeks: [EightWeekPoint] = []
        for index in 0..<8 {
            let from = calendar.date(byAdding:.day,value:index*7,to:start)!,to = calendar.date(byAdding:.day,value:(index+1)*7,to:start)!
            let measurement = body.last { $0.date >= from && $0.date < to }
            let waist = waists.last { $0.date >= from && $0.date < to }
            let lift = lifts.last { $0.date >= from && $0.date < to }
            let set = lift?.sets.max { $0.kg == $1.kg ? $0.repetitions < $1.repetitions:$0.kg < $1.kg }
            let sessions = workouts.filter { value in value.valid && value.allComplete && value.finished.map { $0 >= from && $0 < to && $0 <= now } == true }.count
            weeks.append(EightWeekPoint(week:index+1,start:from,end:to,weight:measurement?.weight,waist:waist?.waist,load:set?.kg,repetitions:set?.repetitions,sessions:sessions))
        }
        return EightWeekReport(weeks:weeks,firstBody:body.first,lastBody:body.last,firstWaist:waists.first,lastWaist:waists.last,firstLift:lifts.first,lastLift:lifts.last)
    }
}
struct SharedGoalCounts: Codable, Equatable {
    var workouts: Int
    var water: Int
    var meals: Int
    var valid: Bool { [workouts,water,meals].allSatisfy { (0...7).contains($0) } }
}
struct GoalShareEnvelope: Codable, Identifiable {
    var id: UUID { challengeID }
    var version = 1
    let challengeID: UUID
    let participantID: UUID
    let displayName: String
    let start: Date
    let end: Date
    let timeZone: String
    let targets: FlexibleGoals
    let counts: SharedGoalCounts?
    let generatedAt: Date
    var valid: Bool {
        version == 1 && !displayName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && displayName.count <= 40 &&
        start.timeIntervalSince1970.isFinite && end.timeIntervalSince1970.isFinite && generatedAt.timeIntervalSince1970.isFinite &&
        (6*86400...8*86400).contains(end.timeIntervalSince(start)) && TimeZone(identifier:timeZone) != nil && targets.valid && (counts?.valid ?? true)
    }
    static func decode(_ data: Data,now: Date = Date()) throws -> GoalShareEnvelope {
        guard data.count <= 32768 else { throw GoalShareFailure.invalid }
        let value = try JSONDecoder().decode(Self.self,from:data)
        guard value.valid,value.start <= now.addingTimeInterval(300),value.generatedAt >= value.start,value.generatedAt <= now.addingTimeInterval(300),value.generatedAt <= value.end else { throw GoalShareFailure.invalid }
        guard value.end > now else { throw GoalShareFailure.expired }; return value
    }
}
enum GoalShareFailure: Error, Equatable { case invalid,expired,conflict,selfImport,outdated }
struct PartnerChallenge: Codable, Identifiable {
    var id = UUID()
    var ownParticipantID = UUID()
    let start: Date
    let end: Date
    let timeZone: String
    let targets: FlexibleGoals
    var partnerID: UUID? = nil
    var partnerName: String? = nil
    var partnerCounts: SharedGoalCounts? = nil
    var partnerUpdatedAt: Date? = nil
    var valid: Bool {
        start.timeIntervalSince1970.isFinite && end.timeIntervalSince1970.isFinite && (6*86400...8*86400).contains(end.timeIntervalSince(start)) && TimeZone(identifier:timeZone) != nil && targets.valid &&
        partnerID != ownParticipantID && (partnerName == nil || (!partnerName!.isEmpty && partnerName!.count <= 40)) && (partnerCounts?.valid ?? true) &&
        (partnerUpdatedAt == nil || (partnerUpdatedAt!.timeIntervalSince1970.isFinite && partnerUpdatedAt! >= start && partnerUpdatedAt! <= end)) &&
        (partnerID == nil ? partnerName == nil && partnerCounts == nil && partnerUpdatedAt == nil:partnerName != nil && partnerUpdatedAt != nil)
    }
}
extension GoalProgress {
    static func between(start: Date,end: Date,calendar: Calendar,completions: Set<String>,workouts: [GuidedWorkout],quick: [QuickSession],water: [WaterEntry],waterGoal: Int,meals: [MealRecord],products: [ProductRecord],now: Date) -> SharedGoalCounts {
        func inside(_ date: Date) -> Bool { date >= start && date < end && date <= now }
        var days: Set<Date> = []
        for workout in workouts where workout.valid && workout.allComplete { if let date = workout.finished,inside(date) { days.insert(calendar.startOfDay(for:date)) } }
        for session in quick where session.valid && session.accumulated >= Double(session.minutes*60)-1 { if let date = session.finished,inside(date) { days.insert(calendar.startOfDay(for:date)) } }
        for key in completions {
            let parts = key.split(separator:"-"); guard parts.count == 2,let timestamp = Double(parts[0]),timestamp.isFinite,timestamp >= 0,timestamp <= now.timeIntervalSince1970,let day = Int(parts[1]),(0..<7).contains(day),let date = Calendar.current.date(byAdding:.day,value:day,to:Date(timeIntervalSince1970:timestamp)),inside(date) else { continue }
            days.insert(calendar.startOfDay(for:date))
        }
        var waterTotals: [Date:Int] = [:]
        for entry in water where entry.valid && inside(entry.date) { waterTotals[calendar.startOfDay(for:entry.date),default:0] += entry.ml }
        var mealDays: Set<Date> = []
        for entry in meals where entry.valid && inside(entry.date) { mealDays.insert(calendar.startOfDay(for:entry.date)) }
        for entry in products where entry.valid && inside(entry.date) { mealDays.insert(calendar.startOfDay(for:entry.date)) }
        return SharedGoalCounts(workouts:min(7,days.count),water:min(7,waterTotals.values.filter { $0 >= waterGoal }.count),meals:min(7,mealDays.count))
    }
}

/// A replacement snapshot from HealthKit, valid only for its local calendar day.
struct DailyStepReading {
    let total: Double
    let start: Date
    let end: Date
    init?(total: Double, start: Date, end: Date, calendar: Calendar = .current) {
        guard total.isFinite, total >= 0, total < Double(Int.max),
              start == calendar.startOfDay(for:end), end >= start else { return nil }
        self.total = total.rounded(.down); self.start = start; self.end = end
    }
    func count(on now: Date, calendar: Calendar = .current) -> Double? {
        guard now >= end, calendar.startOfDay(for:now) == start else { return nil }
        return total
    }
}

enum HomeCard: String, Codable, CaseIterable, Identifiable {
    case energy, nutrition, partner, progress, goals, water, recovery, review, quick, activity, training, records, plus, routes, shortcuts
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .energy: return "energyTarget"
        case .nutrition: return "nutrition"
        case .partner: return "partnerTitle"
        case .progress: return "eightWeekTitle"
        case .goals: return "flexibleGoals"
        case .water: return "waterTitle"
        case .recovery: return "recoveryTitle"
        case .review: return "weeklyReview"
        case .quick: return "quickTitle"
        case .activity: return "steps"
        case .training: return "training"
        case .records: return "progressDashboard"
        case .plus: return "premium"
        case .routes: return "walkRoutes"
        case .shortcuts: return "siriShortcuts"
        }
    }
}
struct HomeLayout: Codable, Equatable {
    var order = HomeCard.allCases
    var hidden: Set<HomeCard> = []
    var valid: Bool { order.count == HomeCard.allCases.count && Set(order) == Set(HomeCard.allCases) && hidden.count < order.count }
    var visible: [HomeCard] { order.filter { !hidden.contains($0) } }
}
struct ExerciseSetupNote: Codable, Equatable {
    var seat = ""
    var grip = ""
    var angle = ""
    var text = ""
    var valid: Bool { [seat,grip,angle].allSatisfy { $0.count <= 80 } && text.count <= 1000 }
    var empty: Bool { [seat,grip,angle,text].allSatisfy { $0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty } }
}
struct WalkPoint: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var date: Date
    var segment: UUID
    var valid: Bool { latitude.isFinite && longitude.isFinite && abs(latitude) <= 90 && abs(longitude) <= 180 && date.timeIntervalSince1970.isFinite }
    func distance(to other: WalkPoint) -> Double {
        let radians = Double.pi / 180
        let a = sin((other.latitude-latitude)*radians/2)
        let b = sin((other.longitude-longitude)*radians/2)
        let h = a*a + cos(latitude*radians)*cos(other.latitude*radians)*b*b
        return 6371000 * 2 * asin(sqrt(min(1,max(0,h))))
    }
    func follows(_ previous: WalkPoint) -> Bool {
        let seconds = date.timeIntervalSince(previous.date)
        let meters = distance(to:previous)
        return valid && previous.valid && segment == previous.segment && seconds > 0 && seconds <= 20 && meters >= 3 && meters/seconds <= 3.5
    }
}
struct WalkRoute: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var seconds: Double
    var points: [WalkPoint] { didSet { cachedMeters = Self.distance(points) } }
    private var cachedMeters: Double
    private enum CodingKeys: String, CodingKey { case id,date,seconds,points }
    init(id: UUID = UUID(),date: Date,seconds: Double,points: [WalkPoint]) {
        self.id = id; self.date = date; self.seconds = seconds; self.points = points
        cachedMeters = Self.distance(points)
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        id = try c.decode(UUID.self,forKey:.id); date = try c.decode(Date.self,forKey:.date)
        seconds = try c.decode(Double.self,forKey:.seconds); points = try c.decode([WalkPoint].self,forKey:.points)
        cachedMeters = Self.distance(points)
    }
    private static func distance(_ points: [WalkPoint]) -> Double {
        zip(points,points.dropFirst()).reduce(0) { sum,pair in sum + (pair.1.follows(pair.0) ? pair.0.distance(to:pair.1) : 0) }
    }
    var valid: Bool { seconds.isFinite && seconds > 0 && seconds <= 86400 && points.count >= 2 && points.count <= 5000 && points.allSatisfy(\.valid) && zip(points,points.dropFirst()).allSatisfy { $0.date <= $1.date } && date.timeIntervalSince1970.isFinite && meters > 0 }
    var meters: Double { cachedMeters }
    var pace: Double? { meters > 0 ? seconds / (meters / 1000) : nil }
    var segments: [[WalkPoint]] {
        var result: [[WalkPoint]] = []
        for point in points {
            if result.last?.last?.segment != point.segment { result.append([]) }
            result[result.count-1].append(point)
        }
        return result
    }
}
struct PersonalToolsData: Codable {
    var home = HomeLayout()
    var notes: [String:ExerciseSetupNote] = [:]
    var routes: [WalkRoute] = []
    var valid: Bool { home.valid && notes.count <= Exercise.all.count && notes.allSatisfy { id,note in Exercise.all.contains { $0.id == id } && note.valid } && routes.count <= 100 && Set(routes.map(\.id)).count == routes.count && routes.allSatisfy(\.valid) }
}

enum ShortcutAction: String { case logWater = "log-water", startWorkout = "start-workout" }

struct OutsideMeal: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var name: String
    var recipeID: String
    var gramsLow: Double
    var gramsHigh: Double
    var kcalPer100: Double
    var proteinPer100: Double
    var carbsPer100: Double
    var fatPer100: Double
    var valid: Bool {
        !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && name.count <= 80 && Recipe.all.contains { $0.id == recipeID } && date.timeIntervalSince1970.isFinite &&
        gramsLow.isFinite && gramsHigh.isFinite && gramsLow >= 10 && gramsHigh >= gramsLow && gramsHigh <= 2000 &&
        [kcalPer100,proteinPer100,carbsPer100,fatPer100].allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1000 } && kcalPer100 > 0
    }
    func range(_ value: Double) -> ClosedRange<Double> { (value*gramsLow/100)...(value*gramsHigh/100) }
    init(name: String,recipe: Recipe,low: Double,high: Double,date: Date = Date()) {
        self.name = name; recipeID = recipe.id; gramsLow = low; gramsHigh = high; self.date = date
        let grams = recipe.ingredients.reduce(0) { $0+$1.grams }, n = recipe.nutrition
        kcalPer100 = n.calories/grams*100; proteinPer100 = n.protein/grams*100
        carbsPer100 = n.carbs/grams*100; fatPer100 = n.fat/grams*100
    }
}
enum ExpiryKind: String, Codable, CaseIterable { case useBy, bestBefore }
struct PantryBatch: Codable, Identifiable, Equatable {
    var id = UUID()
    var foodID: String
    var grams: Double
    var year: Int
    var month: Int
    var day: Int
    var kind: ExpiryKind
    init(foodID: String,grams: Double,expires: Date,kind: ExpiryKind,calendar: Calendar = .current) {
        self.foodID = foodID; self.grams = grams; self.kind = kind
        var civil = Calendar(identifier:.gregorian); civil.timeZone = calendar.timeZone
        let c = civil.dateComponents([.year,.month,.day],from:expires)
        year = c.year ?? 0; month = c.month ?? 0; day = c.day ?? 0
    }
    func date(calendar: Calendar = .current) -> Date? {
        var civil = Calendar(identifier:.gregorian); civil.timeZone = calendar.timeZone
        return civil.date(from:DateComponents(year:year,month:month,day:day,hour:12))
    }
    var expires: Date { date() ?? .distantPast }
    var valid: Bool {
        guard Food.all.contains(where:{ $0.id == foodID }), grams.isFinite, grams > 0, grams <= 50000,
              (2000...2200).contains(year), (1...12).contains(month), (1...31).contains(day),
              let date = date() else { return false }
        var civil = Calendar(identifier:.gregorian); civil.timeZone = .current
        let c = civil.dateComponents([.year,.month,.day],from:date)
        return c.year == year && c.month == month && c.day == day
    }
    func status(now: Date = Date(),calendar: Calendar = .current) -> String {
        guard let expiry = date(calendar:calendar) else { return "expiryPast" }
        let days = calendar.dateComponents([.day],from:calendar.startOfDay(for:now),to:calendar.startOfDay(for:expiry)).day ?? 0
        return days < 0 ? "expiryPast" : days <= 3 ? "expirySoon" : "expiryLater"
    }
    func eligible(now: Date = Date(),calendar: Calendar = .current) -> Bool { valid && date(calendar:calendar).map { calendar.startOfDay(for:$0) >= calendar.startOfDay(for:now) } == true }

}
enum WorkoutDifficulty: String, Codable, CaseIterable { case easy, suitable, hard }
struct WorkoutFeedback: Codable, Identifiable, Equatable {
    var workoutID: UUID
    var date = Date()
    var difficulty: WorkoutDifficulty
    var lighterNext = false
    var id: UUID { workoutID }
    var valid: Bool { date.timeIntervalSince1970.isFinite && (!lighterNext || difficulty == .hard) }
}
struct DailySupportData: Codable {
    var largeText = false
    var reduceMotion = false
    var outside: [OutsideMeal] = []
    var batches: [PantryBatch] = []
    var feedback: [WorkoutFeedback] = []
    var expiryAlerts = false
    var valid: Bool {
        outside.count <= 2000 && batches.count <= 200 && feedback.count <= 2000 &&
        outside.allSatisfy(\.valid) && batches.allSatisfy(\.valid) && feedback.allSatisfy(\.valid) &&
        Set(outside.map(\.id)).count == outside.count && Set(batches.map(\.id)).count == batches.count && Set(feedback.map(\.id)).count == feedback.count
    }
    func expiryRecipes(profile: Profile,ingredients: [String:[String:String]],now: Date = Date(),calendar: Calendar = .current) -> [Recipe] {
        let available = Set(batches.filter { $0.eligible(now:now,calendar:calendar) }.map(\.foodID))
        let soon = Set(batches.filter { $0.eligible(now:now,calendar:calendar) && $0.status(now:now,calendar:calendar) == "expirySoon" }.map(\.foodID))
        let expiredOnly = Set(batches.filter { !$0.eligible(now:now,calendar:calendar) }.map(\.foodID)).subtracting(available)
        return NutritionTools.pantryRecipes(profile:profile,pantry:soon,ingredients:ingredients).filter { recipe in !recipe.ingredients.contains { expiredOnly.contains($0.foodID) } }
    }
    func lighter(for workout: GuidedWorkout,history: [GuidedWorkout],now: Date = Date()) -> Bool {
        guard let previous = history.filter({ $0.valid && $0.allComplete && $0.routineID == workout.routineID && $0.budgetMinutes == workout.budgetMinutes && (workout.routineID != nil || $0.day == workout.day) && $0.finished.map { $0 <= now && now.timeIntervalSince($0) <= 7*86400 } == true }).max(by:{ $0.finished! < $1.finished! }),
              !previous.moves.contains(where:{ $0.pain }),
              let review = feedback.first(where:{ $0.workoutID == previous.id && $0.date <= now && $0.date >= previous.finished! }) else { return false }
        return review.valid && review.difficulty == .hard && review.lighterNext
    }
}
struct PersonalWeekDigest {
    var workouts = 0, meals = 0, mealDays = 0, waterDays = 0, walks = 0
    var walkingMeters = 0.0
    var suggestion: String { workouts == 0 ? "focusWorkout" : mealDays < 3 ? "focusMeal" : waterDays < 3 ? "focusWater" : "focusWalk" }
    init(workoutHistory: [GuidedWorkout],quick: [QuickSession],meals: [MealRecord],products: [ProductRecord],outside: [OutsideMeal],water: [WaterEntry],routes: [WalkRoute],now: Date = Date(),calendar: Calendar = .current) {
        let start = calendar.date(byAdding:.day,value:-6,to:calendar.startOfDay(for:now))!
        func inside(_ date: Date) -> Bool { date >= start && date <= now }
        workouts = workoutHistory.filter { $0.valid && $0.allComplete && $0.finished.map(inside) == true }.count + quick.filter { $0.valid && $0.finished.map(inside) == true && $0.elapsed(at:now) >= Double($0.minutes*60) }.count
        let dates = meals.filter { $0.valid && inside($0.date) }.map(\.date) + products.filter { $0.valid && inside($0.date) }.map(\.date) + outside.filter { $0.valid && inside($0.date) }.map(\.date)
        self.meals = dates.count; mealDays = Set(dates.map { calendar.startOfDay(for:$0) }).count
        waterDays = Set(water.filter { $0.valid && inside($0.date) }.map { calendar.startOfDay(for:$0.date) }).count
        let selected = routes.filter { $0.valid && inside($0.date) }; walks = selected.count; walkingMeters = selected.reduce(0) { $0+$1.meters }
    }
}

struct GrowthData: Codable {
    var introHidden: Bool? = nil
    var reminderPauseUntil: Date? = nil
    var skipWalk = false
    var guideStart: Date? = nil
    var checked: Set<Int> = []
    var valid: Bool { (reminderPauseUntil == nil || reminderPauseUntil!.timeIntervalSince1970.isFinite) && (guideStart == nil || guideStart!.timeIntervalSince1970.isFinite) && checked.isSubset(of:[1,5,7]) }
}
enum TimeBudgetPlan {
    static func seconds(_ workout: GuidedWorkout) -> Int {
        300 + workout.moves.reduce(0) { sum,move in
            let timed = Exercise.all.first { $0.id == move.exerciseID }?.timed == true
            return sum + 30 + move.sets.reduce(0) { $0 + (timed ? $1.amount : 45) } + move.sets.count*workout.restSeconds
        }
    }
    static func make(_ base: GuidedWorkout,minutes: Int) -> GuidedWorkout? {
        guard [15,25,35,45,60].contains(minutes), base.valid, base.completedSets == 0, base.finished == nil else { return nil }
        var result = base; result.id = UUID(); result.budgetMinutes = minutes
        result.moves = []; result.index = 0; result.restEnd = nil
        for move in base.moves {
            var selected = move; selected.supersetGroup = nil; selected.sets = Array(move.sets.prefix(1))
            if Exercise.all.first(where:{ $0.id == move.exerciseID })?.timed == true { selected.sets[0].amount = min(60,selected.sets[0].amount) }
            var candidate = result; candidate.moves.append(selected)
            if seconds(candidate) <= minutes*60 { result = candidate }
        }
        guard !result.moves.isEmpty else { return nil }
        var changed = true
        while changed {
            changed = false
            for index in result.moves.indices {
                let source = base.moves.first { $0.exerciseID == result.moves[index].exerciseID }!
                var candidate = result
                let count = candidate.moves[index].sets.count
                if count < source.sets.count {
                    var set = source.sets[count]
                    if Exercise.all.first(where:{ $0.id == source.exerciseID })?.timed == true { set.amount = min(60,set.amount) }
                    candidate.moves[index].sets.append(set)
                } else if Exercise.all.first(where:{ $0.id == source.exerciseID })?.timed == true, let slot = candidate.moves[index].sets.indices.first(where:{ candidate.moves[index].sets[$0].amount < source.sets[$0].amount }) {
                    candidate.moves[index].sets[slot].amount = min(source.sets[slot].amount,candidate.moves[index].sets[slot].amount+30)
                } else { continue }
                if seconds(candidate) <= minutes*60 { result = candidate; changed = true }
            }
        }
        return result.valid ? result : nil
    }
}
struct LiftComparison {
    let before: LiftSession
    let after: LiftSession
    init?(_ first: LiftSession,_ second: LiftSession,now: Date = Date()) {
        guard first.valid, second.valid, first.date.timeIntervalSince1970.isFinite, second.date.timeIntervalSince1970.isFinite, Exercise.all.contains(where:{ $0.id == first.exerciseID && $0.weighted }), first.exerciseID == second.exerciseID, first.id != second.id,
              first.date < second.date, second.date <= now, !first.pain, !second.pain, first.goodTechnique, second.goodTechnique else { return nil }
        before = first; after = second
    }
    static func volume(_ session: LiftSession) -> Double { session.sets.reduce(0) { $0+$1.kg*Double($1.repetitions) } }
    // Interpret repeats only when both sessions use one identical load and equal set counts.
    var comparableRepetitionChange: Int? {
        guard before.sets.count == after.sets.count, let kg = before.sets.first?.kg,
              (before.sets + after.sets).allSatisfy({ abs($0.kg-kg) < 0.001 }) else { return nil }
        return after.sets.reduce(0) { $0+$1.repetitions } - before.sets.reduce(0) { $0+$1.repetitions }
    }
    var volumeChange: Double { Self.volume(after)-Self.volume(before) }
    var loadChange: Double { (after.sets.map(\.kg).max() ?? 0)-(before.sets.map(\.kg).max() ?? 0) }
}
enum EarnedBadges {
    static func keys(workouts: [GuidedWorkout],quick: [QuickSession] = [],lifts: [LiftSession],meals: [MealRecord],outside: [OutsideMeal],products: [ProductRecord],routes: [WalkRoute],now: Date = Date()) -> Set<String> {
        let guidedIDs = Set(workouts.filter { workout in workout.valid && workout.allComplete && workout.started.timeIntervalSince1970.isFinite && workout.finished.map { $0.timeIntervalSince1970.isFinite && $0 >= workout.started && $0 <= now } == true }.map(\.id))
        let quickIDs = Set(quick.filter { session in session.valid && session.finished.map { $0 >= session.started && $0 <= now } == true && session.elapsed(at:now) >= Double(session.minutes*60) }.map(\.id))
        let completed = guidedIDs.union(quickIDs).count
        var keys = Set<String>()
        if completed >= 1 { keys.insert("badgeFirstWorkout") }
        if completed >= 10 { keys.insert("badgeTenWorkouts") }
        if completed >= 25 { keys.insert("badgeTwentyFive") }
        if meals.contains(where:{ $0.valid && $0.date <= now }) || outside.contains(where:{ $0.valid && $0.date <= now }) || products.contains(where:{ $0.valid && $0.date <= now }) { keys.insert("badgeFirstMeal") }
        if routes.contains(where:{ $0.valid && $0.date <= now }) { keys.insert("badgeFirstWalk") }
        let logs = lifts.filter { log in log.valid && log.date.timeIntervalSince1970.isFinite && !log.pain && log.goodTechnique && log.date <= now && Exercise.all.contains(where:{ $0.id == log.exerciseID && $0.weighted }) }.sorted { $0.date < $1.date }
        var previous: [String:[LiftSession]] = [:]
        for log in logs {
            let earlier = previous[log.exerciseID,default:[]].filter { $0.id != log.id && !Calendar.current.isDate($0.date,inSameDayAs:log.date) }
            if let maxKG = earlier.flatMap(\.sets).map(\.kg).max(), log.sets.contains(where:{ $0.kg > maxKG }) { keys.insert("badgePersonalBest") }
            for set in log.sets {
                if let reps = earlier.flatMap(\.sets).filter({ $0.kg == set.kg }).map(\.repetitions).max(), set.repetitions > reps { keys.insert("badgePersonalBest") }
            }
            previous[log.exerciseID,default:[]].append(log)
        }
        return keys
    }
}
enum IssueArea: String, CaseIterable, Codable { case home, training, nutrition, watch, other }
struct SupportReport: Encodable {
    let area: IssueArea
    let description: String
    let diagnostics: [String:String]?
    var valid: Bool { description.count <= 2000 && description.trimmingCharacters(in:.whitespacesAndNewlines).count >= 10 && (diagnostics == nil || (Set(diagnostics!.keys).isSubset(of:["appVersion","osVersion","language"]) && diagnostics!.values.allSatisfy { $0.count <= 200 })) }
    enum Failure: Error { case invalid }
    func preview() throws -> String {
        guard valid else { throw Failure.invalid }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return String(decoding:try encoder.encode(self),as:UTF8.self)
    }
}

// Review thresholds flag possible entry mistakes; they are not health limits or prescriptions.
enum EntryReview {
    static func meal(grams: Double,calories: Double) -> Bool { grams >= 1500 || calories >= 1500 }
    static func water(amount: Int,total: Int) -> Bool { amount >= 1000 || total + amount >= 4000 }
    static func load(kg: Double,previous: Double?) -> Bool { kg >= 100 || (previous.map { $0 > 0 && kg > $0 * 1.5 } ?? false) }
    static func notificationAllowed(at date: Date,pauseUntil: Date?) -> Bool { pauseUntil.map { date >= $0 } ?? true }
}

enum PlusPolicy {
    static let productID = "com.pushorpull.plus.monthly"
    static func threeMonthTrial(free: Bool,months: Int,count: Int) -> Bool { free && months == 3 && count == 1 }
    static func grantsAccess(verified: Bool,id: String,expiration: Date?,revoked: Bool,upgraded: Bool,now: Date = Date()) -> Bool {
        verified && id == productID && !revoked && !upgraded && expiration.map { $0.timeIntervalSince1970.isFinite && $0 > now } == true
    }
}

// Milestones celebrate recorded days, not consecutive exercise days or time spent in the app.
struct ActivityMilestones {
    static let thresholds = [7,30,100]
    let recordedDays: Int
    var earned: [Int] { Self.thresholds.filter { recordedDays >= $0 } }
    var highest: Int? { earned.last }
    init(dates: [Date],now: Date = Date(),calendar: Calendar = .current) {
        recordedDays = Set(dates.filter { $0.timeIntervalSince1970.isFinite && $0 <= now }.map { calendar.startOfDay(for:$0) }).count
    }
    init(workouts: [GuidedWorkout],quick: [QuickSession],meals: [MealRecord],products: [ProductRecord],outside: [OutsideMeal],water: [WaterEntry],routes: [WalkRoute],now: Date = Date(),calendar: Calendar = .current) {
        let guided = workouts.filter { $0.valid && $0.allComplete && $0.started.timeIntervalSince1970.isFinite }.compactMap { workout -> Date? in
            guard let finished = workout.finished, finished >= workout.started else { return nil };return finished
        }
        let short = quick.filter { $0.valid && $0.started.timeIntervalSince1970.isFinite }.compactMap { session -> Date? in
            guard let finished = session.finished, finished >= session.started,session.elapsed(at:finished) >= Double(session.minutes*60) else { return nil };return finished
        }
        let mealDates = meals.filter(\.valid).map(\.date) + products.filter(\.valid).map(\.date) + outside.filter(\.valid).map(\.date)
        self.init(dates:guided + short + mealDates + water.filter(\.valid).map(\.date) + routes.filter(\.valid).map(\.date),now:now,calendar:calendar)
    }
}
