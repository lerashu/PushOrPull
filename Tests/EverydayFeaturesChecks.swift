import Foundation

@main @MainActor struct EverydayChecks {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1]),strings = URL(fileURLWithPath:CommandLine.arguments[2])
        let state = AppState(storageURL:root.appendingPathComponent("everyday/state.json"),translationsURL:strings)
        var profile = Profile(); profile.eligible = true; profile.trainingPlace = 1; state.finish(profile)
        for valid in ["3017620422003","96385074","036000291452","03017620422003"] { precondition(PackagedProduct.validBarcode(valid)) }
        for invalid in ["3017620422004","12345678","123","٣٠١٧٦٢٠٤٢٢٠٠٣","3017620422003x"] { precondition(!PackagedProduct.validBarcode(invalid)) }
        let barcode = "3017620422003"
        let json = Data(#"{"status":1,"product":{"product_name":"Fallback","product_name_tr":"Yerel ürün","brands":"Example","nutriments":{"energy-kcal_100g":200,"proteins_100g":10,"carbohydrates_100g":20,"fat_100g":8}}}"#.utf8)
        let product = try PackagedProduct.decode(json,barcode:barcode,language:"tr")
        precondition(product.name == "Yerel ürün" && product.valid)
        precondition(product.nutrition(grams:250)!.calories == 500 && product.nutrition(grams:250)!.protein == 25)
        precondition(product.nutrition(grams:0) == nil && product.nutrition(grams:.infinity) == nil && product.nutrition(grams:5001) == nil)
        let kj = Data(String(decoding:json,as:UTF8.self).replacingOccurrences(of:"\"energy-kcal_100g\":200",with:"\"energy-kj_100g\":836.8").utf8)
        let converted = try PackagedProduct.decode(kj,barcode:barcode,language:"az"); precondition(abs(converted.calories - 200) < 0.0001)
        for value in [String(decoding:json,as:UTF8.self).replacingOccurrences(of:"\"fat_100g\":8",with:"\"other\":8"),String(decoding:json,as:UTF8.self).replacingOccurrences(of:"\"fat_100g\":8",with:"\"fat_100g\":-8"),#"{"status":0}"#] {
            do { _ = try PackagedProduct.decode(Data(value.utf8),barcode:barcode,language:"en"); preconditionFailure("incomplete or invalid data accepted") } catch {}
        }
        print("PASS: GTIN checksums, localized product data, kcal/kJ conversion, missing values and serving bounds")
        let dish = BatchDish(name:"Test meal",ingredients:[Portion(foodID:"rice",grams:200),Portion(foodID:"chicken",grams:300)],cookedGrams:800,servingGrams:200)
        precondition(dish.valid)
        let full = Nutrition(dish.ingredients)
        precondition(abs(dish.servingNutrition.calories - full.calories/4) < 0.00001)
        precondition(abs(dish.servingNutrition.protein - full.protein/4) < 0.00001)
        var invalidDish = dish; invalidDish.cookedGrams = 0; precondition(!invalidDish.valid); invalidDish = dish; invalidDish.servingGrams = 900; precondition(!invalidDish.valid)
        state.features.dishes = [dish]; state.cacheProduct(product); state.cacheProduct(product); state.recordProduct(product,grams:250,unit:"g")
        precondition(state.features.products.count == 1 && state.features.productRecords.count == 1)
        state.features.goals = FlexibleGoals(workoutDays:2,waterDays:3,mealDays:5)
        let old = state.appointments(profile)[0],free = (0..<7).first { !state.trainingDays(profile).contains($0) }!
        let oldPlan = state.trainingPlan(profile,day:old.weekday).map(\.id)
        var moved = old; moved.weekday = free; moved.hour = 19; moved.minute = 35
        precondition(state.setAppointment(moved)); precondition(state.trainingPlan(profile,day:free).map(\.id) == oldPlan)
        precondition(!state.trainingDays(profile).contains(old.weekday))
        if let other = state.appointments(profile).first(where:{ $0.sourceDay != moved.sourceDay }) { var duplicate = moved; duplicate.weekday = other.weekday; precondition(!state.setAppointment(duplicate)) }
        let next = Calendar.current.date(byAdding:.day,value:7,to:Date())!
        precondition(state.trainingDays(profile,now:next) == Exercise.trainingDays(profile))
        var dst = Calendar(identifier:.gregorian); dst.timeZone = TimeZone(identifier:"America/New_York")!; dst.firstWeekday = 2
        let week = dst.date(from:DateComponents(year:2026,month:3,day:2))!
        let appointment = WorkoutAppointment(sourceDay:0,weekday:6,hour:10,minute:15)
        let date = appointment.date(week:week,calendar:dst)!
        precondition(dst.component(.day,from:date) == 8 && dst.component(.hour,from:date) == 10 && dst.component(.minute,from:date) == 15)
        precondition(!WorkoutWeek(start:week,appointments:[appointment,appointment]).valid)
        print("PASS: workout rescheduling preserves movements, rejects occupied days, resets next week and respects DST")
        let source = state.basePlan(profile,day:free).first { exercise in !exercise.replacements(profile:profile,excluding:Set(oldPlan)).isEmpty }!
        let target = source.replacements(profile:profile,excluding:Set(oldPlan))[0]
        precondition(state.replacementExclusions(source:source.id,day:free,profile:profile) == Set(oldPlan.filter { $0 != source.id }))
        precondition(state.replaceExercise(source:source.id,target:target.id,day:free))
        let adapted = state.trainingPlan(profile,day:free)
        precondition(adapted.contains { $0.id == target.id } && !adapted.contains { $0.id == source.id })
        precondition(Set(adapted.map(\.id)).count == adapted.count && adapted.allSatisfy { $0.available(for:profile) })
        precondition(state.replaceExercise(source:source.id,target:source.id,day:free))
        var draft = state.makeWorkout(profile,day:free)
        let index = draft.moves.firstIndex { $0.exerciseID == source.id }!; draft.index = index
        draft.moves[index].sets[0].kg = 40; state.workoutDraft = draft
        precondition(state.replaceExercise(source:source.id,target:target.id,day:free))
        precondition(state.workoutDraft!.moves[index].sets.allSatisfy { $0.kg == 0 })
        state.workoutDraft!.moves[index].sets[0].complete = true
        precondition(!state.replaceExercise(source:source.id,target:source.id,day:free))
        precondition(!state.setAppointment(moved)); state.workoutDraft = nil
        print("PASS: equipment and movement-compatible replacements, no duplicated moves, no transferred loads and recorded-set lock")
        let now = Date(),today = Calendar.current.startOfDay(for:now)
        let water = [WaterEntry(date:today,ml:1000),WaterEntry(date:today,ml:1500),WaterEntry(date:now.addingTimeInterval(86400),ml:3000)]
        let meal = MealRecord(date:today,slot:0,recipeID:Recipe.all[0].id,calories:400,protein:20)
        let fullQuick = QuickSession(started:today,finished:now,minutes:10,accumulated:600)
        let partial = QuickSession(started:today,finished:now,minutes:10,accumulated:200)
        let currentWeek = Calendar.current.dateInterval(of:.weekOfYear,for:now)!.start
        let dayIndex = Calendar.current.dateComponents([.day],from:currentWeek,to:today).day!
        let completed: Set<String> = ["\(Int(currentWeek.timeIntervalSince1970))-\(dayIndex)"]
        let progress = GoalProgress.count(goals:state.features.goals,completions:completed,workouts:[],quick:[fullQuick,partial],water:water,waterGoal:2500,meals:[meal,meal],products:state.features.productRecords,now:now)
        precondition(progress.workouts == 1 && progress.water == 1 && progress.meals == 1)
        let empty = GoalProgress.count(goals:state.features.goals,completions:[],workouts:[],quick:[partial],water:[],waterGoal:2500,meals:[],products:[],now:now)
        precondition(empty.workouts == 0 && empty.water == 0 && empty.meals == 0)
        print("PASS: flexible goals count recorded days once, reject partial/future activity and never fill missing data")
        precondition(ProgressCSV.cell("=SUM(A1)") == "\"'=SUM(A1)\"")
        precondition(ProgressCSV.cell("  +1") == "\"'  +1\"")
        precondition(ProgressCSV.cell("a,\"b\"\nc") == "\"a,\"\"b\"\"\nc\"")
        let row = ProgressExportRow(date:now,type:"Water",name:"عربية Türkçe",value:"250",unit:"mL",calories:"",protein:"",carbs:"",fat:"")
        let csv = String(decoding:ProgressCSV.encode(headers:["type","date"],rows:[row]),as:UTF8.self)
        precondition(csv.hasPrefix("\u{FEFF}") && csv.contains("\r\n") && csv.contains("عربية Türkçe") && row.columns[1].hasSuffix("Z"))
        print("PASS: CSV Unicode, RFC4180 quoting, UTC dates and spreadsheet formula guards")
        let reload = AppState(storageURL:root.appendingPathComponent("everyday/state.json"),translationsURL:strings)
        precondition(reload.features.valid && reload.features.dishes.count == 1 && reload.features.productRecords.count == 1 && reload.features.goals.mealDays == 5 && reload.features.week == state.features.week && reload.features.exerciseSwaps == state.features.exerciseSwaps)
        let password = "Everyday-backup-test-42"
        let encrypted = try await state.exportBackup(password:password)
        let archive = try BackupCodec.decrypt(encrypted,password:password)
        let receiver = AppState(storageURL:root.appendingPathComponent("everyday-restored/state.json"),translationsURL:strings)
        try await receiver.restoreBackup(receiver.reviewBackup(archive))
        precondition(receiver.features.valid && receiver.features.productRecords[0].grams == 250 && receiver.features.dishes[0].cookedGrams == 800 && receiver.features.exerciseSwaps == state.features.exerciseSwaps && receiver.features.scheduleReminders == false)
        receiver.deleteData(); precondition(receiver.features.products.isEmpty && receiver.features.dishes.isEmpty && receiver.features.week == nil)
        print("PASS: new feature persistence, encrypted backup restoration, reminder opt-out and data deletion")
    }
}
