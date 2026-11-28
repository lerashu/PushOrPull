import SwiftUI
import UserNotifications

struct DailySupportHub: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            NavigationLink(state.t("outsideTitle")) { OutsideMealsView() }
            NavigationLink(state.t("expiryTitle")) { PantryExpiryView() }
            NavigationLink(state.t("feedbackTitle")) { FeedbackHistoryView() }
            NavigationLink(state.t("digestTitle")) { PersonalDigestView() }
            NavigationLink(state.t("offlineTitle")) { OfflineHubView() }
            NavigationLink(state.t("accessTitle")) { AccessibleSettingsView() }
        }.navigationTitle(state.t("dailySupportTitle"))
    }
}
struct OutsideMealsView: View {
    @EnvironmentObject var state: AppState
    @State private var name = ""
    @State private var recipeID = Recipe.all[0].id
    @State private var low = 250.0
    @State private var high = 350.0
    private var recipe: Recipe { state.adapted(Recipe.all.first { $0.id == recipeID }!) }
    private var entry: OutsideMeal { OutsideMeal(name:name.isEmpty ? state.t(recipeID) : name,recipe:recipe,low:low,high:high) }
    var body: some View {
        Form {
            Section {
                Text(state.t("outsideHint")).font(.footnote)
                TextField(state.t("outsideName"),text:$name)
                Picker(state.t("outsideSimilar"),selection:$recipeID) { ForEach(Recipe.all) { Text(state.t($0.id)).tag($0.id) } }
                TextField(state.t("outsideLow"),value:$low,format:.number).keyboardType(.decimalPad)
                TextField(state.t("outsideHigh"),value:$high,format:.number).keyboardType(.decimalPad)
                if entry.valid {
                    OutsideRangeView(entry:entry)
                    Button(state.t("save")) { var data = state.dailySupport; data.outside.append(entry); if !state.saveDailySupport(data) { state.message = state.t("saveFailed") } }.buttonStyle(.borderedProminent)
                } else { Text(state.t("outsideInvalid")).foregroundStyle(.secondary) }
            }
            Section(state.t("outsideHistory")) {
                ForEach(state.dailySupport.outside.sorted { $0.date > $1.date }) { record in
                    VStack(alignment:.leading,spacing:8) {
                        Text(record.name).font(.headline)
                        Text(record.date,format:.dateTime.day().month().hour().minute()).font(.caption)
                        OutsideRangeView(entry:record)
                        Button(state.t("removeItem"),role:.destructive) { var data = state.dailySupport; data.outside.removeAll { $0.id == record.id }; if !state.saveDailySupport(data) { state.message = state.t("saveFailed") } }
                    }
                }
            }
        }.navigationTitle(state.t("outsideTitle"))
    }
}
struct OutsideRangeView: View {
    @EnvironmentObject var state: AppState
    let entry: OutsideMeal
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            Text(state.t("outsideEstimate")).font(.caption).foregroundStyle(.secondary)
            line("outsideCalories",entry.kcalPer100,"kcal")
            line("protein",entry.proteinPer100,"g")
            line("carbs",entry.carbsPer100,"g")
            line("fat",entry.fatPer100,"g")
        }.accessibilityElement(children:.combine)
    }
    func line(_ key: String,_ value: Double,_ unit: String) -> some View {
        let range = entry.range(value)
        return Text(state.t(key)+": "+range.lowerBound.formatted(.number.precision(.fractionLength(0)))+"–"+range.upperBound.formatted(.number.precision(.fractionLength(0)))+" "+unit)
    }
}
struct PantryExpiryView: View {
    @EnvironmentObject var state: AppState
    @State private var foodID = Food.all[0].id
    @State private var grams = 500.0
    @State private var expires = Date()
    @State private var kind = ExpiryKind.useBy
    @State private var now = Date()
    private var batch: PantryBatch { PantryBatch(foodID:foodID,grams:grams,expires:expires,kind:kind) }
    var body: some View {
        Form {
            Section {
                Text(state.t("expiryHint")).font(.footnote)
                Picker(state.t("expiryFood"),selection:$foodID) { ForEach(Food.all) { Text(state.t($0.id)).tag($0.id) } }
                TextField(state.t("expiryGrams"),value:$grams,format:.number).keyboardType(.decimalPad)
                Picker(state.t("expiryKind"),selection:$kind) { ForEach(ExpiryKind.allCases,id:\.self) { Text(state.t($0 == .useBy ? "expiryUseBy" : "expiryBestBefore")).tag($0) } }
                DatePicker(state.t("expiryDate"),selection:$expires,displayedComponents:.date).environment(\.calendar,Calendar(identifier:.gregorian))
                Button(state.t("save")) { var data = state.dailySupport; data.batches.append(batch); if !state.saveDailySupport(data) { state.message = state.t("saveFailed") } }.disabled(!batch.valid)
                Toggle(state.t("expiryAlerts"),isOn:Binding(get:{ state.dailySupport.expiryAlerts },set:{ value in
                    Task {
                        if value {
                            let allowed = await ExpiryNotifier.shared.authorize()
                            if !allowed { state.message = state.t("expiryDenied"); return }
                        }
                        var data = state.dailySupport; data.expiryAlerts = value
                        if state.saveDailySupport(data) { await ExpiryNotifier.shared.update(state) }
                    }
                }))
            }
            Section(state.t("expiryInventory")) {
                ForEach(state.dailySupport.batches.sorted { $0.expires < $1.expires }) { item in
                    VStack(alignment:.leading,spacing:6) {
                        Text(state.t(item.foodID)).font(.headline)
                        Text(item.grams.formatted()+" g · "+item.expires.formatted(date:.abbreviated,time:.omitted))
                        Text(state.t(item.kind == .useBy ? "expiryUseBy" : "expiryBestBefore"))
                        Text(state.t(item.status(now:now))).foregroundStyle(item.status(now:now) == "expiryPast" ? .red : .secondary)
                        Button(state.t("expiryRemove")) { var data = state.dailySupport; data.batches.removeAll { $0.id == item.id }; if !state.saveDailySupport(data) { state.message = state.t("saveFailed") } }
                    }.accessibilityElement(children:.contain)
                }
            }
            Section(state.t("expiryRecipes")) {
                if let profile = state.profile {
                    let recipes = state.dailySupport.expiryRecipes(profile:profile,ingredients:state.ingredientSwaps,now:now)
                    if recipes.isEmpty { Text(state.t("expiryNoRecipes")) }
                    ForEach(recipes) { recipe in
                        NavigationLink { RecipeDetail(recipe:recipe) } label: { HStack { RecipePhoto(recipeID:recipe.id).frame(width:64,height:64);Text(state.t(recipe.id)).fixedSize(horizontal:false,vertical:true) } }
                    }
                }
            }
        }.navigationTitle(state.t("expiryTitle"))
            .onAppear { now = Date() }
            .onReceive(Timer.publish(every:60,on:.main,in:.common).autoconnect()) { now = $0 }
    }
}
@MainActor final class ExpiryNotifier {
    static let shared = ExpiryNotifier()
    private let center = UNUserNotificationCenter.current()
    private var updating = false
    private var again = false
    private let ids = (0..<5).map { "pop.expiry.\($0)" }
    func authorize() async -> Bool { (try? await center.requestAuthorization(options:[.alert,.sound])) ?? false }
    func update(_ state: AppState) async {
        if updating { again = true; return }
        updating = true
        repeat { again = false; await makePlan(state) } while again
        updating = false
    }
    private func makePlan(_ state: AppState) async {
        center.removePendingNotificationRequests(withIdentifiers:ids)
        guard state.dailySupport.expiryAlerts else { center.removeDeliveredNotifications(withIdentifiers:ids); return }
        let calendar = Calendar.current,now = Date()
        let items = state.dailySupport.batches.filter { $0.eligible(now:now) }.sorted { $0.expires < $1.expires }.prefix(5)
        for (index,item) in items.enumerated() {
            let date = max(now.addingTimeInterval(60),calendar.date(bySettingHour:9,minute:0,second:0,of:item.expires)!)
            guard EntryReview.notificationAllowed(at:date,pauseUntil:state.growth.reminderPauseUntil), calendar.isDate(date,inSameDayAs:item.expires) else { continue }
            let content = UNMutableNotificationContent(); content.title = state.t("expiryTitle");content.body = state.t(item.foodID)+" · "+state.t("expiryAlertBody");content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching:calendar.dateComponents([.year,.month,.day,.hour,.minute,.second],from:date),repeats:false)
            try? await center.add(UNNotificationRequest(identifier:ids[index],content:content,trigger:trigger))
        }
    }
}
struct WorkoutFeedbackView: View {
    @EnvironmentObject var state: AppState
    let workoutID: UUID
    @State private var difficulty = WorkoutDifficulty.suitable
    @State private var lighter = false
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Text(state.t("feedbackQuestion")).font(.headline)
            Picker(state.t("feedbackTitle"),selection:$difficulty) { ForEach(WorkoutDifficulty.allCases,id:\.self) { Text(state.t("difficulty_"+$0.rawValue)).tag($0) } }.pickerStyle(.menu)
            if let workout = state.workouts.first(where:{ $0.id == workoutID }) {
                if workout.moves.contains(where:{ $0.pain }) { Text(state.t("reasonPain")).foregroundStyle(.red) }
                else if difficulty == .hard && workout.allComplete { Toggle(state.t("feedbackLighter"),isOn:$lighter) }
                Text(state.t("feedbackHint")).font(.footnote).foregroundStyle(.secondary)
                Button(state.t("save")) {
                    var data = state.dailySupport; data.feedback.removeAll { $0.workoutID == workoutID }
                    data.feedback.append(WorkoutFeedback(workoutID:workoutID,difficulty:difficulty,lighterNext:lighter && difficulty == .hard && workout.allComplete && !workout.moves.contains { $0.pain }))
                    if !state.saveDailySupport(data) { state.message = state.t("saveFailed") }
                }.buttonStyle(.bordered)
            }
        }.onAppear { if let value = state.dailySupport.feedback.first(where:{ $0.workoutID == workoutID }) { difficulty = value.difficulty; lighter = value.lighterNext } }
    }
}
struct FeedbackHistoryView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            if state.workouts.isEmpty { Text(state.t("noRecords")) }
            ForEach(state.workouts.filter { $0.finished != nil }.sorted { $0.finished! > $1.finished! }.prefix(30)) { workout in
                Section(workout.finished!.formatted(date:.abbreviated,time:.shortened)) { WorkoutFeedbackView(workoutID:workout.id) }
            }
        }.navigationTitle(state.t("feedbackTitle"))
    }
}
struct PersonalDigestView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        TimelineView(.periodic(from:.now,by:60)) { context in
            let digest = PersonalWeekDigest(workoutHistory:state.workouts,quick:state.quickSessions,meals:state.mealRecords,products:state.features.productRecords,outside:state.dailySupport.outside,water:state.waterEntries,routes:state.personalTools.routes,now:context.date)
            List {
                Section { Text(state.t("digestHint")) }
                Section(state.t("digestTitle")) {
                    LabeledContent(state.t("digestWorkouts"),value:digest.workouts.formatted())
                    LabeledContent(state.t("digestMeals"),value:digest.meals.formatted())
                    LabeledContent(state.t("digestMealDays"),value:"\(digest.mealDays)/7")
                    LabeledContent(state.t("digestWaterDays"),value:"\(digest.waterDays)/7")
                    LabeledContent(state.t("digestWalks"),value:digest.walks.formatted())
                    LabeledContent(state.t("routeDistance"),value:(digest.walkingMeters/1000).formatted(.number.precision(.fractionLength(2)))+" km")
                }
                Section(state.t("digestFocus")) { Text(state.t(digest.suggestion)) }
                NavigationLink(state.t("weeklyReview")) { WeeklyReviewView() }
            }.navigationTitle(state.t("digestTitle"))
        }
    }
}
struct OfflineHubView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            Section { Text(state.t("offlineHint")) }
            Section(state.t("offlineReady")) {
                NavigationLink(state.t("recipes")+" · \(Recipe.all.count)") { RecipesView() }
                NavigationLink(state.t("library")+" · \(Exercise.all.count)") { ExerciseLibraryView() }
                NavigationLink(state.t("training")) { TrainingView() }
                NavigationLink(state.t("expiryTitle")) { PantryExpiryView() }
                NavigationLink(state.t("outsideTitle")) { OutsideMealsView() }
                NavigationLink(state.t("waterTitle")) { WaterTrackerView() }
                NavigationLink(state.t("progressDashboard")) { ProgressDashboardView() }
            }
            Section(state.t("offlineCached")) {
                ForEach(state.features.products) { product in Text(product.name) }
                if state.features.products.isEmpty { Text(state.t("noRecords")) }
            }
            Section { Text(state.t("offlineNetwork")) }
        }.navigationTitle(state.t("offlineTitle"))
    }
}
struct AccessibleSettingsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        Form {
            Toggle(state.t("accessLargeText"),isOn:Binding(get:{ state.dailySupport.largeText },set:{ value in var data = state.dailySupport; data.largeText = value; _ = state.saveDailySupport(data) }))
            Toggle(state.t("accessReduceMotion"),isOn:Binding(get:{ state.dailySupport.reduceMotion },set:{ value in var data = state.dailySupport; data.reduceMotion = value; _ = state.saveDailySupport(data) }))
            Text(state.t("accessHint")).font(.body)
        }.navigationTitle(state.t("accessTitle"))
    }
}
struct AccessibleReadingMode: ViewModifier {
    @Environment(\.dynamicTypeSize) private var systemSize
    let enabled: Bool
    func body(content: Content) -> some View { content.dynamicTypeSize(enabled ? max(systemSize,.xxxLarge) : systemSize) }
}
