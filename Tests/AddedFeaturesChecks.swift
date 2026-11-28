import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

@main @MainActor struct AddedChecks {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1])
        let strings = URL(fileURLWithPath:CommandLine.arguments[2])
        let state = AppState(storageURL:root.appendingPathComponent("feature-state/state.json"),translationsURL:strings)
        var profile = Profile(); profile.eligible = true; profile.trainingPlace = 1
        state.finish(profile)
        let swaps = ["chickenBowl":["chicken":"turkey","rice":"quinoa"]]
        precondition(IngredientOptions.valid(swaps))
        precondition(!IngredientOptions.valid(["chickenBowl":["chicken":"oliveOil"]]))
        precondition(!IngredientOptions.valid(["unknown":["chicken":"turkey"]]))
        let recipe = Recipe.all.first { $0.id == "chickenBowl" }!
        let adapted = recipe.adapted(swaps[recipe.id]!)
        precondition(abs(recipe.nutrition.calories - adapted.nutrition.calories) < 0.000001)
        precondition(recipe.nutrition.protein != adapted.nutrition.protein)
        precondition(adapted.ingredients.contains { $0.foodID == "turkey" } && !adapted.ingredients.contains { $0.foodID == "chicken" })
        for recipe in Recipe.all {
            for portion in recipe.ingredients {
                for food in IngredientOptions.alternatives(portion.foodID) {
                    let changed = recipe.adapted([portion.foodID:food.id])
                    precondition(abs(changed.nutrition.calories - recipe.nutrition.calories) < 0.000001)
                    precondition(changed.ingredients.allSatisfy { $0.grams.isFinite && $0.grams > 0 })
                }
            }
        }
        state.ingredientSwaps = swaps
        state.mealSwaps = ["0-1":"chickenBowl"]
        let meals = NutritionTools.meals(profile:profile,day:0,swaps:state.mealSwaps,ingredients:swaps)
        precondition(meals[1].0.ingredients.contains { $0.foodID == "turkey" })
        let plan = MealPrepPlan(profile:profile,swaps:state.mealSwaps,settings:MealPrepSettings(),ingredients:swaps)
        precondition(plan.recipes.first { $0.id == "chickenBowl" }!.recipe.ingredients.contains { $0.foodID == "turkey" })
        precondition(abs(meals.reduce(0) { $0 + $1.0.nutrition.calories * $1.1 } - profile.calories) < 0.001)
        print("PASS: all compatible ingredient swaps preserve calories and update macros, plans and prep")

        let now = Date()
        let light = LiftSession(exerciseID:"benchPress",date:now.addingTimeInterval(-3600),sets:[LiftSet(kg:20,repetitions:12)])
        let heavy = LiftSession(exerciseID:"benchPress",date:now,sets:[LiftSet(kg:25,repetitions:8)])
        let pain = LiftSession(exerciseID:"benchPress",date:now,sets:[LiftSet(kg:50,repetitions:8)],pain:true)
        let uncontrolled = LiftSession(exerciseID:"benchPress",date:now,sets:[LiftSet(kg:60,repetitions:8)],goodTechnique:false)
        let future = LiftSession(exerciseID:"benchPress",date:now.addingTimeInterval(300),sets:[LiftSet(kg:70,repetitions:8)])
        let records = PersonalRecord.records([light,heavy,pain,uncontrolled,future],now:now)
        precondition(records.count == 1 && records[0].kg == 25 && records[0].repetitions == 8)
        print("PASS: personal records ignore future, painful and uncontrolled sets")

        state.widgetSharingEnabled = false
        precondition(state.watchSnapshot().active && state.watchSnapshot().valid)
        precondition(state.widgetSnapshot() == nil && state.watchSnapshot().summary != nil)
        let water = WatchAction(epoch:state.watchEpoch,date:now,kind:.water,ml:250)
        precondition(state.acceptWatch(water,now:now))
        precondition(state.acceptWatch(water,now:now) && state.waterEntries.count == 1)
        let savedWater = AppState(storageURL:root.appendingPathComponent("feature-state/state.json"),translationsURL:strings)
        precondition(savedWater.acceptWatch(water,now:now) && savedWater.waterEntries.count == 1)
        let action = WatchAction(epoch:state.watchEpoch,date:heavy.date,kind:.lift,lift:heavy)
        precondition(state.acceptWatch(action,now:now) && state.acceptWatch(action,now:now) && state.liftLogs.count == 1)
        precondition(!state.acceptWatch(WatchAction(epoch:UUID(),date:now,kind:.water,ml:250),now:now))
        precondition(!state.acceptWatch(WatchAction(epoch:state.watchEpoch,date:now.addingTimeInterval(-8*86400),kind:.water,ml:250),now:now))
        precondition(!state.acceptWatch(WatchAction(epoch:state.watchEpoch,date:now,kind:.water,ml:-5),now:now))
        let oldEpoch = state.watchEpoch
        state.watchSharingEnabled = false
        precondition(!state.watchSnapshot().active && state.watchSnapshot().summary == nil && state.watchSnapshot().valid)
        state.watchSharingEnabled = true
        precondition(state.watchEpoch != oldEpoch && !state.acceptWatch(water,now:now))
        let data = try JSONEncoder().encode(state.watchSnapshot())
        let object = try JSONSerialization.jsonObject(with:data) as! [String:Any]
        precondition(object["profile"] == nil && object["bodyRecords"] == nil && object["location"] == nil && object["password"] == nil && data.count < 60000)
        let decoded = try JSONDecoder().decode(WatchSnapshot.self,from:data); precondition(decoded.valid)
        let blocker = root.appendingPathComponent("not-a-directory")
        try Data("blocked".utf8).write(to:blocker)
        let failing = AppState(storageURL:blocker.appendingPathComponent("state.json"),translationsURL:strings)
        failing.finish(profile)
        precondition(!failing.acceptWatch(WatchAction(epoch:failing.watchEpoch,date:now,kind:.water,ml:250),now:now))
        precondition(failing.waterEntries.isEmpty && failing.watchReceipts.isEmpty)
        for i in 0..<2000 { state.watchReceipts[UUID().uuidString] = now.addingTimeInterval(Double(-i)) }
        let bounded = try JSONEncoder().encode(state.watchSnapshot())
        precondition(state.watchSnapshot().receipts.count == 512 && bounded.count < 60000)
        print("PASS: Watch payload privacy, independent sharing, durable deduplication, epoch rotation and rejected stale/invalid commands")

        // Create a tiny JPEG fixture to verify that actual progress photos survive restoration.
        let color = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data:nil,width:8,height:8,bitsPerComponent:8,bytesPerRow:32,space:color,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red:1,green:0.4,blue:0,alpha:1)); context.fill(CGRect(x:0,y:0,width:8,height:8))
        let photo = NSMutableData()
        let destination = CGImageDestinationCreateWithData(photo,UTType.jpeg.identifier as CFString,1,nil)!
        CGImageDestinationAddImage(destination,context.makeImage()!,nil); precondition(CGImageDestinationFinalize(destination))
        var body = BodyRecord(weight:75); body.photo = body.id.uuidString + ".jpg"
        state.addBody(body,photo:photo as Data)
        state.favoriteRecipes = ["chickenBowl","breakfast"]
        state.restAlerts = true; state.reminderEnabled = true
        let encrypted = try await state.exportBackup(password:"test-password-2026")
        let archive = try BackupCodec.decrypt(encrypted,password:"test-password-2026")
        precondition(archive.photos.count == 1 && archive.photos[body.photo!] == photo as Data)
        do { _ = try BackupCodec.decrypt(encrypted,password:"incorrect-password"); preconditionFailure("wrong password accepted") } catch { }
        var damaged = encrypted; damaged[damaged.count/2] ^= 1
        do { _ = try BackupCodec.decrypt(damaged,password:"test-password-2026"); preconditionFailure("corruption accepted") } catch { }
        do { _ = try BackupCodec.encrypt(archive,password:"short"); preconditionFailure("short password accepted") } catch { }
        let receiver = AppState(storageURL:root.appendingPathComponent("restored/state.json"),translationsURL:strings)
        receiver.finish(profile); receiver.favoriteRecipes = ["salmonPlate"]
        let review = try receiver.reviewBackup(archive)
        precondition(review.favorites == 2 && review.archive.photos.count == 1)
        try await receiver.restoreBackup(review)
        precondition(receiver.favoriteRecipes == state.favoriteRecipes && receiver.ingredientSwaps == swaps && receiver.bodyRecords == [body])
        precondition(!receiver.restAlerts && !receiver.reminderEnabled && receiver.watchEpoch != state.watchEpoch)
        let restoredPhoto = try Data(contentsOf:receiver.photoURL(body)!); precondition(restoredPhoto == photo as Data)
        let reloaded = AppState(storageURL:root.appendingPathComponent("restored/state.json"),translationsURL:strings)
        precondition(reloaded.favoriteRecipes == receiver.favoriteRecipes && reloaded.bodyRecords == [body] && reloaded.liftLogs == [heavy])
        let badArchive = BackupArchive(version:1,createdAt:Date(),state:archive.state,photos:["../escape.jpg":photo as Data])
        do { _ = try receiver.reviewBackup(badArchive); preconditionFailure("path traversal accepted") } catch { }
        receiver.deleteData()
        precondition(!receiver.watchSnapshot().active && receiver.watchSnapshot().records.isEmpty)
        print("PASS: encrypted backup, wrong passwords, tampering, minimum password, photo restoration, replacement, reload and queued-command invalidation")
    }
}
