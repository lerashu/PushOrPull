import SwiftUI
import WatchKit

@main struct PushOrPullWatchApp: App {
    @WKApplicationDelegateAdaptor(WorkoutApplicationDelegate.self) var delegate
    @StateObject private var live = LiveWorkout.shared
    @StateObject private var store = WatchStore()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            NavigationStack { WatchHomeView() }.environmentObject(store).environmentObject(live).tint(.orange)
                .preferredColorScheme(store.scheme)
                .environment(\.locale,Locale(identifier:store.language))
                .environment(\.layoutDirection,store.language == "ar" ? .rightToLeft:.leftToRight)
                .onChange(of:phase) { _, value in if value == .active { store.sync() } }
                .alert(store.message,isPresented:Binding(get:{ !store.message.isEmpty },set:{ if !$0 { store.message = "" } })) { Button(store.t("done")) { store.message = "" } }
        }
    }
}
struct WatchHomeView: View {
    @EnvironmentObject var store: WatchStore
    var body: some View {
        List {
            HStack(spacing:8) { Image("PPBrand").resizable().scaledToFit().frame(width:36,height:36).clipShape(RoundedRectangle(cornerRadius:9)); Text("PushOrPull").font(.headline) }.environment(\.layoutDirection,.leftToRight)
            if store.localMode {
                Section {
                    Text(store.t("watchStandalone")).font(.headline).foregroundStyle(.orange)
                    Text(store.t("watchLocalNote")).font(.caption)
                    NavigationLink(store.t("waterTitle")) { WatchWaterView() }
                    NavigationLink(store.t("training")) { WatchTrainingView() }
                    NavigationLink(store.t("recipes")) { WatchMealsView(favorites:false) }
                    NavigationLink(store.t("favorites")) { WatchMealsView(favorites:true) }
                    NavigationLink(store.t("personalRecords")) { WatchRecordsView() }
                }
            } else if let snapshot = store.snapshot {
                Section {
                    Text("\(Int(snapshot.calories)) kcal").font(.title3.bold()).foregroundStyle(.orange)
                    Text(store.t("calories")).font(.caption)
                    WatchMacros(protein:snapshot.protein,carbs:snapshot.carbs,fat:snapshot.fat)
                    NavigationLink(store.t("waterTitle")) { WatchWaterView() }
                    NavigationLink(store.t("training")) { WatchTrainingView() }
                    NavigationLink(store.t("recipes")) { WatchMealsView(favorites:false) }
                    NavigationLink(store.t("favorites")) { WatchMealsView(favorites:true) }
                    NavigationLink(store.t("personalRecords")) { WatchRecordsView() }
                }
                Section {
                    Text(store.t("watchCached")).font(.caption)
                    Text(snapshot.updatedAt,style:.date); Text(snapshot.updatedAt,style:.time)
                    Text(store.t(store.reachable ? "watchConnected":"watchWaiting")).font(.caption).foregroundStyle(.secondary)
                    if !store.pending.isEmpty { Text(store.t("watchPending") + ": \(store.pending.count)").font(.caption) }
                }
            } else { Text(store.t("watchFirstSync")) }
            NavigationLink(store.t("liveWorkout")) { LiveWorkoutView() }
            Button(store.t("watchSync")) { store.requestSync() }
            if !store.localMode { Button(store.t("watchStandalone")) { store.useLocal() } }
            NavigationLink(store.t("settings")) { WatchSettings() }
        }
    }
}
struct WatchMacros: View {
    @EnvironmentObject var store: WatchStore
    let protein: Double,carbs: Double,fat: Double
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            Text(store.t("protein") + " \(Int(protein)) g")
            Text(store.t("carbs") + " \(Int(carbs)) g")
            Text(store.t("fat") + " \(Int(fat)) g")
        }.font(.caption)
    }
}
struct WatchWaterView: View {
    @EnvironmentObject var store: WatchStore
    var body: some View {
        List {
            Text("\(store.water) / \(store.waterGoal) ml").font(.title3.bold()).foregroundStyle(.orange)
            ForEach([250,500],id:\.self) { ml in Button("+ \(ml) ml") { store.addWater(ml) }.disabled(!store.canRecord || store.water + ml > 10000) }
            Text(store.t(store.localMode ? "watchLocalNote":"watchSetNoteWater")).font(.caption)
        }.navigationTitle(store.t("waterTitle"))
    }
}
struct WatchTrainingView: View {
    @EnvironmentObject var store: WatchStore
    var body: some View {
        List {
            if let draft = store.draft,let exercise = Exercise.all.first(where:{ $0.id == draft.exerciseID }) { NavigationLink(store.t("resumeWorkout")) { WatchExerciseView(exercise:exercise) } }
            if !store.localMode,let today = store.today {
                Section(store.t("training")) {
                    if today.exerciseIDs.isEmpty { Text(store.t("rest")) }
                    if today.completed { Label(store.t("done"),systemImage:"checkmark.circle.fill") }
                    ForEach(today.exerciseIDs,id:\.self) { id in if let exercise = Exercise.all.first(where:{ $0.id == id }) { NavigationLink(store.t(id)) { WatchExerciseView(exercise:exercise) } } }
                }
            } else if !store.localMode { Text(store.t("watchFirstSync")) }
            NavigationLink(store.t("library")) {
                List(Exercise.all) { exercise in NavigationLink(store.t(exercise.id)) { WatchExerciseView(exercise:exercise) } }.navigationTitle(store.t("library"))
            }
        }.navigationTitle(store.t("training"))
    }
}
struct WatchExerciseView: View {
    @EnvironmentObject var store: WatchStore
    let exercise: Exercise
    @State private var restSeconds = 60
    @State private var discarding = false
    private var isCurrent: Bool { store.draft?.exerciseID == exercise.id }
    private func edit(_ change: (inout WatchLiftDraft) -> Void) { guard var draft = store.draft,isCurrent else { return }; change(&draft); store.draft = draft }
    var body: some View {
        List {
            Image("exercise_" + exercise.id).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:12)).accessibilityLabel(store.t(exercise.id))
            Text("\(exercise.sets) × " + exercise.reps).foregroundStyle(.orange)
            Text(store.t("tech_" + exercise.movement.rawValue)).font(.caption)
            if let key = exercise.variationKey { Text(store.t(key)).font(.caption) }
            if exercise.weighted,store.canRecord {
                Text(store.t(store.localMode ? "watchLocalNote":"watchSetNote")).font(.caption)
                if !isCurrent {
                    if store.draft == nil { Button(store.t("startGuidedWorkout")) { store.draft = WatchLiftDraft(exerciseID:exercise.id,repetitions:exercise.repRange.lowerBound) } }
                    else { Text(store.t("resumeWorkout")).font(.caption) }
                } else if let draft = store.draft {
                    Section(store.t("set")) {
                        Stepper("\(draft.kg.formatted(.number.precision(.fractionLength(0...1)))) kg",value:Binding(get:{ store.draft?.kg ?? 10 },set:{ value in edit { $0.kg = value } }),in:0.5...500,step:0.5)
                        Stepper(store.t("repetitions") + ": \(draft.repetitions)",value:Binding(get:{ store.draft?.repetitions ?? 10 },set:{ value in edit { $0.repetitions = value } }),in:1...50)
                        Stepper("RIR: \(draft.reserve)",value:Binding(get:{ store.draft?.reserve ?? 2 },set:{ value in edit { $0.reserve = value } }),in:0...10)
                        Toggle(store.t("goodTechnique"),isOn:Binding(get:{ store.draft?.goodTechnique ?? true },set:{ value in edit { $0.goodTechnique = value } }))
                        Toggle(store.t("painReported"),isOn:Binding(get:{ store.draft?.pain ?? false },set:{ value in edit { $0.pain = value } }))
                        Button(store.t("completeSet")) {
                            edit { $0.sets.append(LiftSet(kg:$0.kg,repetitions:$0.repetitions,reserve:$0.reserve)) }
                            Task { await store.startRest(seconds:restSeconds) }
                        }.disabled(draft.pain || draft.sets.count >= 10 || !LiftSet(kg:draft.kg,repetitions:draft.repetitions,reserve:draft.reserve).valid)
                        if draft.pain { Text(store.t("stopForPain")).font(.caption).foregroundStyle(.orange) }
                        Text("\(draft.sets.count) " + store.t("setsRecorded")).font(.caption)
                        ForEach(draft.sets) { set in Text("\(set.kg.formatted()) kg × \(set.repetitions)").font(.caption) }
                        if !draft.sets.isEmpty {
                            Button(store.t("undoSet")) { edit { $0.sets.removeLast() }; store.stopRest() }
                            Button(store.t("saveSession")) { store.saveLift() }.tint(.orange)
                        }
                        Button(store.t("discardWorkout"),role:.destructive) { discarding = true }
                    }
                }
            }
            Section(store.t("restTimer")) {
                if let end = store.restEnd {
                    TimelineView(.periodic(from:.now,by:1)) { context in Text("\(max(0,Int(ceil(end.timeIntervalSince(context.date))))) s").font(.title3.monospacedDigit()).foregroundStyle(.orange) }
                    Button(store.t("skipRest")) { store.stopRest() }
                }
                Stepper("\(restSeconds) s",value:$restSeconds,in:15...300,step:15)
                Button(store.t("restartTimer")) { Task { await store.startRest(seconds:restSeconds) } }
            }
        }.navigationTitle(store.t(exercise.id))
            .confirmationDialog(store.t("discardWorkout"),isPresented:$discarding) {
                Button(store.t("discardWorkout"),role:.destructive) { store.draft = nil; store.stopRest() }
                Button(store.t("cancel"),role:.cancel) { }
            }
    }
}
struct WatchMealsView: View {
    @EnvironmentObject var store: WatchStore
    let favorites: Bool
    private var day: Int { let start = Calendar.current.dateInterval(of:.weekOfYear,for:Date())?.start ?? Date(); return Calendar.current.dateComponents([.day],from:start,to:Date()).day ?? 0 }
    var body: some View {
        List {
            if favorites {
                ForEach(store.favoriteIDs,id:\.self) { id in if let recipe = Recipe.all.first(where:{ $0.id == id }) { NavigationLink(store.t(id)) { WatchRecipeView(recipe:recipe,scale:1) } } }
            } else if !store.localMode {
                ForEach((store.snapshot?.meals ?? []).filter { $0.day == day }) { meal in
                    if let recipe = Recipe.all.first(where:{ $0.id == meal.recipeID }) { NavigationLink(store.t(recipe.id)) { WatchRecipeView(recipe:recipe,scale:meal.scale) } }
                }
            }
            NavigationLink(store.t("recipes")) { List(Recipe.all) { recipe in NavigationLink(store.t(recipe.id)) { WatchRecipeView(recipe:recipe,scale:1) } } }
        }.navigationTitle(store.t(favorites ? "favorites":"recipes"))
    }
}
struct WatchRecipeView: View {
    @EnvironmentObject var store: WatchStore
    let recipe: Recipe
    let scale: Double
    var body: some View {
        let meal = recipe.adapted(store.ingredientSwaps[recipe.id] ?? [:])
        List {
            Image("food_" + recipe.id).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:12))
            Text("\(Int(meal.nutrition.calories*scale)) kcal").font(.headline).foregroundStyle(.orange)
            WatchMacros(protein:meal.nutrition.protein*scale,carbs:meal.nutrition.carbs*scale,fat:meal.nutrition.fat*scale)
            ForEach(meal.ingredients) { portion in Text(store.t(portion.foodID) + " · \(Int(portion.grams*scale)) g").font(.caption) }
            if !(store.ingredientSwaps[recipe.id] ?? [:]).isEmpty { Text(store.t("swapNote")).font(.caption) }
            Text(store.t(recipe.methodKey)).font(.caption)
            Text(store.t("portionNote")).font(.caption)
            if store.localMode { Button(store.t(store.favoriteIDs.contains(recipe.id) ? "removeFavorite":"addFavorite")) { store.toggleFavorite(recipe.id) } }
        }.navigationTitle(store.t(recipe.id))
    }
}
struct WatchRecordsView: View {
    @EnvironmentObject var store: WatchStore
    var body: some View {
        List {
            Text(store.t("recordsNote")).font(.caption)
            if store.records.isEmpty { Text(store.t("noRecords")) }
            ForEach(store.records) { record in
                VStack(alignment:.leading) { Text(store.t(record.id)); Text("\(record.kg.formatted()) kg × \(record.repetitions)").foregroundStyle(.orange); Text(record.date,style:.date).font(.caption) }
            }
        }.navigationTitle(store.t("personalRecords"))
    }
}
struct WatchSettings: View {
    @EnvironmentObject var live: LiveWorkout
    @EnvironmentObject var store: WatchStore
    @State private var clear = false
    var body: some View {
        List {
            Text(store.t("watchLocalNote")).font(.caption)
            if store.localMode { Stepper("\(store.waterGoal) ml",value:Binding(get:{ store.waterGoal },set:{ store.setWaterGoal($0) }),in:500...6000,step:100) }
            Button(store.t("watchStandalone")) { store.useLocal() }
            Button(store.t("watchSync")) { store.requestSync() }
            Text(store.t("watchPrivacy")).font(.caption)
            Button(store.t("watchClear"),role:.destructive) { clear = true }.disabled(live.active)
        }.navigationTitle(store.t("settings"))
            .confirmationDialog(store.t("watchClear"),isPresented:$clear) { Button(store.t("watchClear"),role:.destructive) { store.clear() }; Button(store.t("cancel"),role:.cancel) { } }
    }
}
