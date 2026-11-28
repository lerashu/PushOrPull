import SwiftUI
import PhotosUI
import StoreKit

@main @MainActor struct PushOrPullApp: App {
    @StateObject private var state: AppState
    @StateObject private var account: LocalAccount
    @StateObject private var health = HealthService()
    @StateObject private var membership = Membership()
    @StateObject private var reminders = ReminderService()
    @Environment(\.scenePhase) private var scenePhase
    init() {
        let appState = AppState()
        _state = StateObject(wrappedValue:appState)
        let localAccount = LocalAccount(existingProfile:appState.profile != nil)
        _account = StateObject(wrappedValue:localAccount)
        ShortcutBridge.shared.accessAllowed = { [weak localAccount] in localAccount?.allowed == true }
        ShortcutBridge.shared.state = appState
        PushOrPullShortcuts.updateAppShortcutParameters()
    }
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(account).environmentObject(state).environmentObject(health).environmentObject(membership).environmentObject(reminders)
                .tint(.orange).preferredColorScheme(state.scheme)
                .modifier(AccessibleReadingMode(enabled:state.dailySupport.largeText))
                .environment(\.locale,Locale(identifier:state.resolvedLanguage))
                .environment(\.layoutDirection,state.resolvedLanguage == "ar" ? .rightToLeft : .leftToRight)
                .task { PhoneWatchBridge.shared.start(state); RestNotifier.shared.install(); RestNotifier.shared.update(state); state.syncWidget(); WorkoutLiveBridge.shared.update(state,force:true); health.resume(); await ExpiryNotifier.shared.update(state); await reminders.update(state); await WorkoutScheduleNotifier.shared.update(state); await membership.load() }
                .onChange(of:scenePhase) { _, phase in
                    if phase == .active { Task { await membership.refresh() }; PhoneWatchBridge.shared.publish(); RestNotifier.shared.update(state); state.syncWidget(); WorkoutLiveBridge.shared.update(state,force:true); health.resume(); Task { await ExpiryNotifier.shared.update(state); await reminders.update(state); await WorkoutScheduleNotifier.shared.update(state) } }
                    else { health.pause(); state.pauseQuick() }
                }
                .onOpenURL { url in
                    guard url.scheme == "pushorpull", account.allowed, state.profile != nil else { return }
                    if let host = url.host, let action = ShortcutAction(rawValue:host) { state.executeShortcut(action) }
                    else if let host = url.host, let route = WidgetRoute(rawValue:host) { state.widgetRoute = route }
                }
                .onChange(of:state.features.dailySupport?.batches) { _, _ in Task { await ExpiryNotifier.shared.update(state) } }
                .onChange(of:state.features.dailySupport?.expiryAlerts) { _, _ in Task { await ExpiryNotifier.shared.update(state) } }
                .onChange(of:state.features.week) { _, _ in Task { await WorkoutScheduleNotifier.shared.update(state) } }
                .onChange(of:state.features.scheduleReminders) { _, _ in Task { await WorkoutScheduleNotifier.shared.update(state) } }
                .onChange(of:state.completions) { _, _ in Task { await WorkoutScheduleNotifier.shared.update(state) } }
                .onChange(of:state.workoutDraft) { _, _ in WorkoutLiveBridge.shared.update(state) }
                .onChange(of:state.workoutDraft?.restEnd) { _, _ in RestNotifier.shared.update(state) }
                .onChange(of:state.restAlerts) { _, _ in RestNotifier.shared.update(state) }
                .onChange(of:state.resolvedLanguage) { _, _ in Task { await ExpiryNotifier.shared.update(state) }; RestNotifier.shared.update(state); WorkoutLiveBridge.shared.update(state); state.syncWidget(); Task { await reminders.update(state); await WorkoutScheduleNotifier.shared.update(state) } }
                .onChange(of:state.growth.reminderPauseUntil) { _, _ in Task { await reminders.update(state); await WorkoutScheduleNotifier.shared.update(state); await ExpiryNotifier.shared.update(state) } }
                .onChange(of:state.profile) { _, _ in Task { await reminders.update(state); await WorkoutScheduleNotifier.shared.update(state) } }
        }
    }
}
struct RootView: View {
    @EnvironmentObject var account: LocalAccount
    @EnvironmentObject var state: AppState
    var body: some View {
        Group {
            if !state.introSeen { IntroView() }
            else if !account.allowed { AuthView() }
            else if state.profile == nil { SetupView() }
            else { MainView() }
        }.sheet(item:Binding(get:{ account.allowed ? state.widgetRoute : nil },set:{ state.widgetRoute = $0 })) { route in
            NavigationStack {
                Group {
                    switch route {
                    case .water: WaterTrackerView()
                    case .training: TrainingView()
                    case .workout: GuidedWorkoutView()
                    }
                }.toolbar { ToolbarItem(placement:.cancellationAction) { Button(state.t("done")) { state.widgetRoute = nil } } }
            }
        }.alert(state.message,isPresented:Binding(get:{ !state.message.isEmpty },set:{ if !$0 { state.message = "" } })) { Button("OK") { state.message = "" } }
    }
}
struct Brand: View {
    var showsIcon = false
    var body: some View {
        HStack(spacing:12) {
            if showsIcon {
                Image("PPBrand").resizable().scaledToFit().frame(width:64,height:64)
                    .clipShape(RoundedRectangle(cornerRadius:16,style:.continuous))
                    .shadow(color:.black.opacity(0.12),radius:8,y:4)
                    .accessibilityHidden(true)
            }
            HStack(spacing:0) {
                Text("PUSH").foregroundStyle(.primary)
                Text("OR").foregroundStyle(.orange)
                Text("PULL").foregroundStyle(.primary)
            }.font(.title.bold()).tracking(-1).fixedSize(horizontal:false,vertical:true)
        }.environment(\.layoutDirection,.leftToRight).accessibilityElement(children:.ignore).accessibilityLabel("PushOrPull")
    }
}
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { VStack(alignment:.leading,spacing:14) { content }.frame(maxWidth:.infinity,alignment:.leading).padding(20).background(.quaternary.opacity(0.45),in:RoundedRectangle(cornerRadius:24)) }
}
// Fixed symbol canvas keeps narrow and wide SF Symbols aligned in every row.
struct AppSymbol: View {
    let name: String
    var size: CGFloat = 32
    var canvas: CGFloat = 56
    var body: some View {
        Image(systemName:name).resizable().scaledToFit()
            .frame(width:size,height:size).foregroundStyle(.orange)
            .frame(width:canvas,height:canvas)
            .background(.orange.opacity(0.10),in:RoundedRectangle(cornerRadius:16))
            .accessibilityHidden(true)
    }
}
struct PrimaryButton: View {
    let title: String
    var action: () -> Void
    var body: some View { Button(action:action) { Text(title).font(.headline).frame(maxWidth:.infinity).padding(16).foregroundStyle(.black).background(.orange,in:RoundedRectangle(cornerRadius:18)) }.buttonStyle(.plain) }
}
struct LanguagePicker: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        Picker(state.t("language"),selection:$state.language) {
            Text(state.t("automatic")).tag("auto")
            ForEach([("en","English"),("tr","Türkçe"),("ru","Русский"),("ar","العربية"),("es","Español"),("it","Italiano"),("az","Azərbaycan dili")],id:\.0) { Text($0.1).tag($0.0) }
        }
    }
}
struct IntroView: View {
    @EnvironmentObject var state: AppState
    @State private var page = 0
    let icons = ["figure.strengthtraining.traditional","fork.knife","chart.line.uptrend.xyaxis"]
    var body: some View {
        VStack(spacing:22) {
            HStack { Brand(); Spacer(); Button(state.t("skip")) { state.introSeen = true } }.padding(.horizontal,24)
            LanguagePicker().pickerStyle(.menu)
            TabView(selection:$page) {
                ForEach(0..<3) { index in
                    VStack(spacing:28) {
                        ZStack {
                            Circle().fill(.orange.opacity(0.1)).frame(width:260,height:260)
                            Circle().stroke(.orange.opacity(0.4),lineWidth:1).frame(width:215,height:215)
                            Image(systemName:icons[index]).font(.system(size:105,weight:.light)).foregroundStyle(.orange)
                        }
                        Text(state.t("intro\(index+1)")).font(.largeTitle.bold()).multilineTextAlignment(.center)
                        Text(state.t("introNote")).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.padding(24).tag(index)
                }
            }.tabViewStyle(.page(indexDisplayMode:.always))
            PrimaryButton(title:state.t("next")) { if page < 2 { withAnimation { page += 1 } } else { state.introSeen = true } }.padding(24)
        }.padding(.top,20)
    }
}
struct SetupView: View {
    @EnvironmentObject var state: AppState
    @State private var profile = Profile()
    @State private var heightInputValid = true
    @State private var weightInputValid = true
    @Environment(\.dismiss) private var dismiss
    private let editingExisting: Bool
    init(existing: Profile? = nil) {
        editingExisting = existing != nil
        _profile = State(initialValue: existing ?? Profile())
    }
    var body: some View {
        NavigationStack {
            Group {
                Form {
                    Section(state.t("profile")) {
                        Picker(state.t("sex"),selection:$profile.sex) { Text(state.t("male")).tag(0); Text(state.t("female")).tag(1) }
                        MeasurementInput(title:state.t("height"),unit:"cm",value:$profile.height,isValid:$heightInputValid,range:120...230,step:1)
                        MeasurementInput(title:state.t("weight"),unit:"kg",value:$profile.weight,isValid:$weightInputValid,range:35...250,step:0.5)
                        Stepper("\(state.t("age")): \(profile.age)",value:$profile.age,in:18...85)
                    }
                    Section(state.t("energyPreview")) {
                        EnergySummary(profile:profile)
                        if editingExisting { Text(state.t("profileAutoSaved")).font(.footnote).foregroundStyle(.secondary) }
                    }
                    Section(state.t("goal")) {
                        Picker(state.t("goal"),selection:$profile.goal) { choices(["lose","gain","maintain"]) }
                        Stepper("\(state.t("days")): \(profile.days)",value:$profile.days,in:1...6)
                        Picker(state.t("location"),selection:Binding(get:{ profile.location },set:{ profile.trainingPlace = $0 })) { choices(["atHome","atGym"]) }
                        if profile.location == 0 {
                            Toggle(state.t("dumbbellsAvailable"),isOn:Binding(get:{ profile.hasDumbbells },set:{ profile.homeDumbbells = $0 }))
                        }
                        Picker(state.t("training"),selection:$profile.training) { choices(["fullbody","split","cardio"]) }
                        Picker(state.t("activity"),selection:$profile.activity) { choices(["sedentary","light","moderate","active"]) }
                        Picker(state.t("diet"),selection:$profile.dietary) { choices(["balanced","vegetarian"]) }
                        TextField(state.t("restrictions"),text:$profile.restrictions)
                    }
                    Section {
                        Toggle(state.t("eligible"),isOn:$profile.eligible)
                        Text(state.t("safety")).font(.footnote).foregroundStyle(.secondary)
                        PrimaryButton(title:state.t(editingExisting ? "saveProfile" : "next")) { state.finish(profile); dismiss() }.disabled(!profile.valid || !profile.eligible || !heightInputValid || !weightInputValid)
                    }
                }.navigationTitle(state.t("profile"))
                    .onChange(of:profile) { _, updated in
                        // Editing updates the single published profile immediately. Onboarding keeps a draft.
                        if editingExisting { state.finish(updated) }
                    }
            }
        }
    }
    func choices(_ keys: [String]) -> some View { ForEach(Array(keys.enumerated()),id:\.offset) { Text(state.t($0.element)).tag($0.offset) } }
}
struct MainView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        TabView {
            NavigationStack {
                DashboardView().modifier(SoftEntrance()).toolbar {
                    ToolbarItem(placement:.topBarTrailing) {
                        NavigationLink { SettingsView() } label: { Image(systemName:"gearshape.fill").accessibilityLabel(state.t("settings")) }
                    }
                }
            }.tabItem { Label(state.t("home"),systemImage:"house.fill") }
            NavigationStack { TrainingView().modifier(SoftEntrance()) }.tabItem { Label(state.t("training"),systemImage:"dumbbell.fill") }
            NavigationStack { NutritionView() }.tabItem { Label(state.t("nutrition"),systemImage:"chart.pie.fill") }
            NavigationStack { RecipesView().modifier(SoftEntrance()) }.tabItem { Label(state.t("recipes"),systemImage:"fork.knife") }
            NavigationStack { GymsView().modifier(SoftEntrance()) }.tabItem { Label(state.t("gymsTab"),systemImage:"mappin.and.ellipse") }
        }
    }
}
struct MacroView: View {
    @EnvironmentObject var state: AppState
    let protein: Double, carbs: Double, fat: Double
    var body: some View {
        HStack {
            macro("protein",protein,.orange); Spacer(); macro("carbs",carbs,.blue); Spacer(); macro("fat",fat,.purple)
        }
    }
    func macro(_ key: String,_ value: Double,_ color: Color) -> some View {
        VStack(alignment:.leading,spacing:6) { Text(state.t(key)).font(.caption).foregroundStyle(.secondary); Text("\(Int(value)) g").font(.headline); Capsule().fill(color).frame(width:55,height:4) }
    }
}
struct EnergySummary: View {
    @EnvironmentObject var state: AppState
    let profile: Profile
    private func kcal(_ value: Double) -> String { "\(Int(value.rounded()).formatted()) kcal" }
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Text(state.t("calories")).foregroundStyle(.secondary)
            Text(kcal(profile.calories)).font(.system(size:36,weight:.bold,design:.rounded)).foregroundStyle(.orange)
            energyRow("maintenanceCalories",profile.maintenanceCalories)
            energyRow("restingCalories",profile.restingCalories)
            energyRow("goalAdjustment",profile.goalAdjustment)
            if profile.targetIsLimited {
                energyRow("calculatedTarget",profile.calculatedTarget)
                Text(state.t("targetFloorNote")).font(.footnote).foregroundStyle(.secondary)
            }
            MacroView(protein:profile.protein,carbs:profile.carbs,fat:profile.fat)
            Text(state.t("energyEstimateNote")).font(.caption).foregroundStyle(.secondary)
            WhyThisPlan(profile:profile)
            ContextHelp()
        }
    }
    private func energyRow(_ key: String,_ value: Double) -> some View {
        HStack(alignment:.firstTextBaseline) {
            Text(state.t(key)).font(.subheadline)
            Spacer(minLength:8)
            Text(kcal(value)).font(.subheadline.monospacedDigit()).multilineTextAlignment(.trailing)
        }
    }
}
struct DashboardView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var health: HealthService
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        ScrollView {
            if let profile = state.profile {
                VStack(alignment:.leading,spacing:20) {
                    HStack { Brand(showsIcon:true);Spacer(minLength:8);ActivityMemberBadge();PlusMemberBadge() }
                    Text(state.t("welcome")).font(.title2.bold())
                    TodayHelpCard(profile:profile)
                    NavigationLink { GrowthHub() } label: { WellnessLinkRow(title:state.t("growthTitle"),symbol:"flag.checkered") }.buttonStyle(.plain)
                    NavigationLink { DailySupportHub() } label: { WellnessLinkRow(title:state.t("dailySupportTitle"),symbol:"sparkles.rectangle.stack") }.buttonStyle(.plain)
                    NavigationLink { HomeLayoutEditor() } label: { Label(state.t("editHomeLayout"),systemImage:"slider.horizontal.3") }.buttonStyle(.bordered)
                    ForEach(state.personalTools.home.visible) { card in
                        homeCard(card,profile:profile)
                    }
                    Text(state.t("safety")).font(.footnote).foregroundStyle(.secondary)
                }.padding(20)
            }
        }.navigationTitle(state.t("home")).navigationBarTitleDisplayMode(.inline)
            .refreshable { await health.refresh() }
            .onReceive(Timer.publish(every:60,on:.main,in:.common).autoconnect()) { _ in Task { await health.refresh() } }
    }
    @ViewBuilder func homeCard(_ card: HomeCard,profile: Profile) -> some View {
        switch card {
        case .energy: Card { EnergySummary(profile:profile) }
        case .nutrition: NutritionToolsLinks()
        case .partner: link("partnerTitle","person.2.fill") { PartnerGoalsView() }
        case .progress: link("eightWeekTitle","chart.xyaxis.line") { EightWeekProgressView() }
        case .goals: link("flexibleGoals","target") { FlexibleGoalsView() }
        case .water: link("waterTitle","drop.fill") { WaterTrackerView() }
        case .recovery: link("recoveryTitle","moon.zzz.fill") { RecoveryView() }
        case .review: link("weeklyReview","chart.bar.xaxis") { WeeklyReviewView() }
        case .quick: link("quickTitle","timer") { QuickWorkoutView() }
        case .activity:
            VStack(alignment:.leading,spacing:12) {
                    if textSize >= .xxxLarge { VStack(spacing:12) { stepCard; energyCard } }
                    else { HStack { stepCard; energyCard } }
                    Button(state.t("connect")) { Task { await health.connect() } }.buttonStyle(.bordered).disabled(health.loading)
                    if health.error { Text(state.t("unavailable")).foregroundStyle(.secondary) }
                    if health.steps == nil || health.energy == nil { Text(state.t("helpHealth")).font(.footnote).foregroundStyle(.secondary) }
                    Text(state.t("dailyStepSource")).font(.caption).foregroundStyle(.secondary)
                    Text(state.t("liveHealthNote")).font(.footnote).foregroundStyle(.secondary)
                    if let date = health.updatedAt { Text(state.t("lastUpdated") + " " + date.formatted(date:.omitted,time:.shortened)).font(.caption).foregroundStyle(.secondary) }
                    Text(state.t("healthNote")).font(.footnote).foregroundStyle(.secondary)
            }
        case .training: link("training","dumbbell.fill") { TrainingView() }
        case .records: link("progressDashboard","chart.xyaxis.line") { ProgressDashboardView() }
        case .plus: link("premium","sparkles") { PlusView() }
        case .routes: link("walkRoutes","map.fill") { WalkRoutesView() }
        case .shortcuts: link("siriShortcuts","waveform") { ShortcutsGuideView() }
        }
    }
    var stepCard: some View { Card { AppSymbol(name:"figure.walk",size:24,canvas:44); Text(state.t("steps")).font(.caption); Text(health.steps.map { Int($0).formatted() } ?? "—").font(.title.bold()) }.accessibilityElement(children:.combine) }
    var energyCard: some View { Card { AppSymbol(name:"flame.fill",size:24,canvas:44); Text(state.t("burned")).font(.caption); Text(health.energy.map { "\(Int($0)) kcal" } ?? "—").font(.title2.bold()) }.accessibilityElement(children:.combine) }
    func link<Destination: View>(_ key: String,_ symbol: String,@ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination:destination()) { WellnessLinkRow(title:state.t(key),symbol:symbol) }.buttonStyle(.plain)
    }

}
struct TrainingView: View {
    @EnvironmentObject var state: AppState
    @State private var day = 0
    @State private var guiding = false
    var body: some View {
        ScrollView {
            if let profile = state.profile {
                VStack(alignment:.leading,spacing:18) {
                    if state.workoutDraft != nil { NavigationLink(state.t("resumeWorkout")) { GuidedWorkoutView() }.buttonStyle(.borderedProminent) }
                    PracticalHelp()
                    ContextHelp()
                    NavigationLink { TimeBudgetWorkoutView() } label: { WellnessLinkRow(title:state.t("budgetWorkoutTitle"),symbol:"clock") }.buttonStyle(.plain)
                    NavigationLink { QuickWorkoutView() } label: { WellnessLinkRow(title:state.t("quickTitle"),symbol:"timer") }.buttonStyle(.plain)
                    NavigationLink { RecordsView() } label: { WellnessLinkRow(title:state.t("personalRecords"),symbol:"trophy.fill") }.buttonStyle(.plain)
                    NavigationLink { WorkoutCalendarView() } label: { WellnessLinkRow(title:state.t("workoutCalendar"),symbol:"calendar") }.buttonStyle(.plain)
                    NavigationLink { RoutineLibraryView() } label: { WellnessLinkRow(title:state.t("routineTitle"),symbol:"list.bullet.clipboard") }.buttonStyle(.plain)
                    HStack {
                        NavigationLink(state.t("toolsWarmup")) { PreparationFlowView(exerciseIDs:state.trainingPlan(profile,day:day).map(\.id),coolDown:false) }
                        NavigationLink(state.t("toolsCooldown")) { PreparationFlowView(exerciseIDs:state.trainingPlan(profile,day:day).map(\.id),coolDown:true) }
                    }.buttonStyle(.bordered)
                    weekPicker
                    HStack { AppSymbol(name:profile.location == 0 ? "house.fill" : "dumbbell.fill",size:24,canvas:44); Text(state.t(profile.location == 0 ? "atHome" : "atGym")).font(.headline) }
                    NavigationLink(state.t("library")) { ExerciseLibraryView() }.buttonStyle(.bordered)
                    NavigationLink(state.t("supplementGuide")) { SupplementGuideView() }.buttonStyle(.bordered)
                    NavigationLink(state.t("trainingSafety")) { TrainingSafetyView() }.buttonStyle(.bordered)
                    if let recovery = state.recovery() {
                        Card {
                            Text(state.t(recovery.adviceKey)).font(.subheadline)
                            if recovery.adviceKey == "recoveryLight", state.workoutDraft == nil, state.quickDraft == nil, state.trainingDays(profile).contains(day) {
                                Button(state.t("startLightWorkout")) {
                                    let draft = state.makeWorkout(profile,day:day).lighter()
                                    state.workoutDraft = draft; guiding = true
                                }.buttonStyle(.bordered)
                            }
                        }
                    }
                    let trainingDays = Set(state.trainingDays(profile))
                    if trainingDays.contains(day) {
                        if state.workoutDraft == nil && state.quickDraft == nil {
                            Button(state.t("startGuidedWorkout")) {
                                state.workoutDraft = state.makeWorkout(profile,day:day)
                                guiding = true
                            }.buttonStyle(.borderedProminent)
                        }
                        ForEach(state.trainingPlan(profile,day:day)) { exercise in
                            Card {
                                ExerciseRow(exercise:exercise)
                                let source = state.basePlan(profile,day:day).first { state.features.exerciseSwaps[$0.id] == exercise.id || $0.id == exercise.id }?.id ?? exercise.id
                                NavigationLink(state.t("swapMovement")) { MovementSwapView(sourceID:source,day:day) }.font(.subheadline)
                            }
                        }
                        PrimaryButton(title:state.t(state.completions.contains(state.completionKey(day)) ? "completed" : "complete")) { state.toggle(day) }
                    } else { Card { Label(state.t("rest"),systemImage:"moon.zzz.fill").font(.title2) } }
                    Text(state.t("weightGuidance")).font(.footnote).foregroundStyle(.secondary)
                    Text(state.t("exerciseNote")).font(.footnote).foregroundStyle(.secondary)
                }.padding(20)
            }
        }.navigationTitle(state.t("training"))
            .navigationDestination(isPresented:$guiding) { GuidedWorkoutView() }
    }
    var weekPicker: some View {
        VStack(alignment:.leading) {
            Text(state.t("week")).font(.headline)
            Picker(state.t("day"),selection:$day) { ForEach(0..<7) { Text("\($0+1)").tag($0) } }.pickerStyle(.segmented)
        }
    }
}
private struct MealDestination: Hashable {
    let recipeID: String
    let scale: Double
}
private struct NutritionToolsLinks: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        VStack(spacing:10) {
            NavigationLink { OutsideMealsView() } label: { row(title:state.t("outsideTitle"),symbol:"fork.knife.circle") }
            NavigationLink { PantryExpiryView() } label: { row(title:state.t("expiryTitle"),symbol:"calendar.badge.clock") }
            NavigationLink { ShoppingListView() } label: {
                row(title:state.t("shoppingList"),symbol:"cart.fill")
            }
            NavigationLink { PantryView() } label: {
                row(title:state.t("pantryTitle"),symbol:"cabinet.fill")
            }
            NavigationLink { BudgetMealsView() } label: {
                row(title:state.t("budgetMeals"),symbol:"banknote.fill")
            }
            NavigationLink { MealPrepView() } label: {
                row(title:state.t("mealPrep"),symbol:"takeoutbag.and.cup.and.straw.fill")
            }
        }.buttonStyle(.plain)
    }
    private func row(title: String,symbol: String) -> some View {
        HStack(spacing:12) {
            Image(systemName:symbol)
                .font(.system(size:21,weight:.semibold))
                .foregroundStyle(.orange)
                .frame(width:44,height:44)
                .background(.orange.opacity(0.12),in:RoundedRectangle(cornerRadius:12))
                .accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth:.infinity,alignment:.leading)
            Image(systemName:"chevron.forward")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .frame(width:16).accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth:.infinity,minHeight:72,alignment:.leading)
        .background(.quaternary.opacity(0.45),in:RoundedRectangle(cornerRadius:18))
        .contentShape(RoundedRectangle(cornerRadius:18))
    }
}

struct NutritionView: View {
    @EnvironmentObject var state: AppState
    @State private var day = 0
    private var meals: [(Recipe,Double)] {
        guard let profile = state.profile,
              profile.valid,
              profile.restrictions.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return [] }
        return NutritionTools.meals(profile:profile,day:day,swaps:state.mealSwaps,ingredients:state.ingredientSwaps)
    }
    var body: some View {
        ScrollView {
            if let profile = state.profile {
                LazyVStack(spacing:18) {
                    Card { EnergySummary(profile:profile) }
                    NutritionToolsLinks()
                    NavigationLink(state.t("supportRepeat")) { RepeatMealView() }.buttonStyle(.bordered)
                    HStack {
                        NavigationLink(state.t("barcodeTitle")) { BarcodeFoodView() }
                        NavigationLink(state.t("batchCalculator")) { BatchCalculatorView() }
                    }.buttonStyle(.bordered)
                    Picker(state.t("day"),selection:$day) {
                        ForEach(0..<7,id:\.self) { Text("\($0+1)").tag($0) }
                    }.pickerStyle(.segmented)
                    ForEach(Array(meals.enumerated()),id:\.offset) { entry in
                        let recipe = entry.element.0
                        let scale = entry.element.1
                        NavigationLink(value:MealDestination(recipeID:recipe.id,scale:scale)) {
                            HStack(spacing:12) {
                                RecipePhoto(recipeID:recipe.id).frame(width:72,height:72)
                                VStack(alignment:.leading,spacing:6) {
                                    Text(state.t(recipe.id)).font(.headline).foregroundStyle(.primary)
                                    Text("\(Int((recipe.nutrition.calories * scale).rounded())) kcal").font(.subheadline).foregroundStyle(.secondary)
                                }.frame(maxWidth:.infinity,alignment:.leading)
                                Image(systemName:"chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            }.padding(16).background(.quaternary.opacity(0.45),in:RoundedRectangle(cornerRadius:20))
                        }.buttonStyle(.plain)
                        if state.mealDate(day:day) != nil {
                            Button {
                                state.toggleMeal(day:day,slot:entry.offset,recipe:recipe,scale:scale)
                            } label: {
                                Label(state.t(state.recordedMeal(day:day,slot:entry.offset) == nil ? "logMeal":"mealLogged"),systemImage:state.recordedMeal(day:day,slot:entry.offset) == nil ? "circle":"checkmark.circle.fill")
                            }.buttonStyle(.bordered)
                        }
                    }
                    ForEach(Array(meals.enumerated()),id:\.offset) { entry in
                        NavigationLink { MealSwapView(day:day,slot:entry.offset,recipe:entry.element.0,scale:entry.element.1) } label: {
                            Label(state.t("swapMeal") + ": " + state.t(entry.element.0.id),systemImage:"arrow.triangle.2.circlepath")
                        }
                    }
                    Text(state.t("mealNote")).font(.footnote).foregroundStyle(.secondary)
                }.padding(20)
            }
        }.navigationTitle(state.t("nutrition"))
            .navigationDestination(for:MealDestination.self) { selection in
                if let recipe = Recipe.all.first(where:{ $0.id == selection.recipeID }) {
                    RecipeDetail(recipe:recipe,scale:selection.scale)
                }
            }
    }
}
struct ExerciseRow: View {
    @EnvironmentObject var state: AppState
    let exercise: Exercise
    var body: some View {
        NavigationLink { ExerciseDetailView(exercise:exercise) } label: {
            HStack(alignment:.center,spacing:12) {
                ExercisePhoto(exerciseID:exercise.id).frame(width:88,height:66)
                VStack(alignment:.leading,spacing:4) {
                    Text(state.t(exercise.id)).font(.headline).foregroundStyle(.primary)
                    Text("\(exercise.sets) × \(exercise.reps)").font(.subheadline).foregroundStyle(.secondary)
                    Text("\(state.t(exercise.muscle.rawValue)) · \(state.t(exercise.equipment.rawValue))").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct ExerciseLibraryView: View {
    @EnvironmentObject var state: AppState
    @State private var muscle = "all"
    var filtered: [Exercise] {
        guard let profile = state.profile else { return [] }
        return Exercise.all.filter { $0.available(for:profile) && (muscle == "all" || $0.muscle.rawValue == muscle) }
    }
    var body: some View {
        List {
            Picker(state.t("library"),selection:$muscle) {
                Text(state.t("all")).tag("all")
                ForEach(Muscle.allCases,id:\.rawValue) { Text(state.t($0.rawValue)).tag($0.rawValue) }
            }
            ForEach(filtered) { exercise in
                ExerciseRow(exercise:exercise)
                    .listRowInsets(EdgeInsets(top:10,leading:16,bottom:10,trailing:16))
            }
            Text(state.t("weightGuidance")).font(.footnote).foregroundStyle(.secondary)
        }.navigationTitle(state.t("library"))
    }
}
struct RecipesView: View {
    @EnvironmentObject var state: AppState
    @State private var category = "all"
    @State private var search = ""
    @State var favoritesOnly = false
    var filtered: [Recipe] {
        Recipe.all.map { state.adapted($0) }.filter {
            (!favoritesOnly || state.favoriteRecipes.contains($0.id)) &&
            (category == "all" || $0.category.rawValue == category) &&
            (search.isEmpty || state.t($0.id).localizedCaseInsensitiveContains(search) || $0.ingredients.contains { state.t($0.foodID).localizedCaseInsensitiveContains(search) })
        }
    }
    var body: some View {
        List {
            Picker(state.t("recipes"),selection:$category) {
                Text(state.t("all")).tag("all")
                ForEach(MealCategory.allCases,id:\.rawValue) { Text(state.t($0.rawValue)).tag($0.rawValue) }
            }
            Toggle(state.t("favoritesOnly"),isOn:$favoritesOnly)
            if filtered.isEmpty { Text(state.t(favoritesOnly ? "noFavorites":"noRecipeMatches")).foregroundStyle(.secondary) }
            NavigationLink(state.t("mealPrep")) { MealPrepView() }
            ForEach(filtered) { recipe in
                HStack(spacing:12) {
                NavigationLink { RecipeDetail(recipe:recipe) } label: {
                    HStack(spacing:16) {
                        RecipePhoto(recipeID:recipe.id).frame(width:72,height:72)
                        VStack(alignment:.leading,spacing:6) {
                            Text(state.t(recipe.id)).font(.headline)
                            Text("\(Int(recipe.nutrition.calories)) kcal · \(recipe.minutes) \(state.t("minutes"))").font(.subheadline).foregroundStyle(.secondary)
                            Text(state.t(recipe.category.rawValue)).font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical,8)
                }
                Button { state.toggleFavorite(recipe.id) } label: {
                    Image(systemName:state.favoriteRecipes.contains(recipe.id) ? "heart.fill":"heart")
                        .foregroundStyle(.orange).frame(width:44,height:44)
                }.buttonStyle(.borderless)
                    .accessibilityLabel(state.t(state.favoriteRecipes.contains(recipe.id) ? "removeFavorite":"addFavorite"))
                }
            }
        }.searchable(text:$search,prompt:state.t("search")).navigationTitle(state.t("recipes"))
    }
}
struct RecipeDetail: View {
    @EnvironmentObject var state: AppState
    let original: Recipe
    var scale: Double
    init(recipe: Recipe,scale: Double = 1) { original = recipe; self.scale = scale }
    private var recipe: Recipe { state.adapted(Recipe.all.first { $0.id == original.id } ?? original) }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                RecipePhoto(recipeID:recipe.id).frame(height:250)
                Text(state.t("recipePhotoNote")).font(.caption).foregroundStyle(.secondary)
                Card {
                    Text("\(Int(recipe.nutrition.calories * scale)) kcal").font(.title.bold())
                    MacroView(protein:recipe.nutrition.protein * scale,carbs:recipe.nutrition.carbs * scale,fat:recipe.nutrition.fat * scale)
                }
                NavigationLink { MealPrepView(recipe:recipe,scale:scale) } label: {
                    WellnessLinkRow(title:state.t("prepThisRecipe"),symbol:"takeoutbag.and.cup.and.straw.fill")
                }.buttonStyle(.plain)
                NavigationLink { IngredientSwapView(recipeID:recipe.id) } label: { WellnessLinkRow(title:state.t("swapIngredients"),symbol:"arrow.triangle.swap") }.buttonStyle(.plain)
                if !(state.ingredientSwaps[recipe.id] ?? [:]).isEmpty { Text(state.t("swapNote")).font(.footnote).foregroundStyle(.secondary) }
                NavigationLink(state.t("batchCalculator")) { BatchCalculatorView(recipe:recipe,scale:scale) }
                RecipePersonalNotes(recipeID:recipe.id)
                Text(state.t("ingredients")).font(.title2.bold())
                ForEach(recipe.ingredients) { portion in HStack { Text(state.t(portion.foodID)); Spacer(); Text("\(Int(portion.grams * scale)) g").foregroundStyle(.secondary) } }
                Text(state.t("preparation")).font(.title2.bold())
                Label("\(recipe.minutes) \(state.t("minutes"))",systemImage:"clock").foregroundStyle(.secondary)
                Text(state.t(recipe.methodKey))
                Text(state.t("portionNote")).font(.footnote).foregroundStyle(.secondary)
                Text(state.t("mealNote")).font(.footnote).foregroundStyle(.secondary)
            }.padding(20)
        }.navigationTitle(state.t(recipe.id)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.topBarTrailing) {
                    Button { state.toggleFavorite(recipe.id) } label: { Image(systemName:state.favoriteRecipes.contains(recipe.id) ? "heart.fill":"heart") }
                        .accessibilityLabel(state.t(state.favoriteRecipes.contains(recipe.id) ? "removeFavorite":"addFavorite"))
                }
            }
    }
}
struct RecipePersonalNotes: View {
    @EnvironmentObject var state: AppState
    let recipeID: String
    @AppStorage("pop.recipe-notes.v1") private var rawNotes = "{}"
    @State private var rating = 0
    @State private var note = ""
    private var stored: [String:[String:String]] { (try? JSONDecoder().decode([String:[String:String]].self,from:Data(rawNotes.utf8))) ?? [:] }
    var body: some View {
        Card {
            Text(state.t("recipePersonalNotes")).font(.headline)
            Picker(state.t("recipeRating"),selection:$rating) { Text(state.t("recipeNoRating")).tag(0); ForEach(1...5,id:\.self) { Text("\($0) ★").tag($0) } }.pickerStyle(.menu)
            TextField(state.t("recipeNote"),text:$note,axis:.vertical).lineLimit(2...5)
            Button(state.t("save")) {
                var value = stored; value[recipeID] = ["rating":"\(rating)","note":String(note.prefix(300))]
                if let data = try? JSONEncoder().encode(value) { rawNotes = String(decoding:data,as:UTF8.self) }
            }.buttonStyle(.bordered)
        }.onAppear { let value = stored[recipeID] ?? [:]; rating = Int(value["rating"] ?? "0") ?? 0; note = value["note"] ?? "" }
    }
}
struct TrainingSafetyView: View {
    @EnvironmentObject var state: AppState
    @State private var area = ""
    private let areas = ["shoulder","back","knee","other"]
    var body: some View {
        Form {
            Section { Text(state.t("trainingSafetyNote")).font(.footnote) }
            Section(state.t("trainingSafetyArea")) {
                Picker(state.t("trainingSafetyArea"),selection:$area) { Text(state.t("trainingSafetyNone")).tag(""); ForEach(areas,id:\.self) { Text(state.t("trainingSafety_\($0)")).tag($0) } }
                if !area.isEmpty {
                    Text(state.t("trainingSafetyAlternative")).font(.footnote)
                    NavigationLink(state.t("library")) { ExerciseLibraryView() }
                    NavigationLink(state.t("swapMovement")) { TrainingView() }
                }
            }
            Section(state.t("trainingSafetyUrgentTitle")) { Text(state.t("trainingSafetyUrgentNote")).foregroundStyle(.red) }
        }.navigationTitle(state.t("trainingSafety"))
    }
}
struct PlusView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var membership: Membership
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22) {
                Image(systemName:"sparkles").font(.system(size:70)).foregroundStyle(.orange)
                Text(state.t("premiumNote"))
                VStack(alignment:.leading,spacing:12) {
                    Label(state.t("plusPlate"),systemImage:"fork.knife.circle")
                    Label(state.t("plusRoutines"),systemImage:"list.bullet.clipboard")
                    Label(state.t("plusPrep"),systemImage:"takeoutbag.and.cup.and.straw")
                }
                Text(state.t("plusFreeFeatures")).font(.footnote).foregroundStyle(.secondary)
                if membership.entitled {
                    Label(state.t("plusActive"),systemImage:"checkmark.seal.fill").foregroundStyle(.orange)
                    NavigationLink(state.t("plate")) { PlateView() }.buttonStyle(.borderedProminent)
                    NavigationLink(state.t("routineTitle")) { RoutineLibraryView() }
                    NavigationLink(state.t("mealPrep")) { MealPrepView() }
                } else if let product = membership.product {
                    Text(product.displayPrice+" / "+state.t("plusMonth")).font(.title.bold())
                    if !membership.offerConfigured { Text(state.t("plusNotConfigured")).foregroundStyle(.orange) }
                    if membership.trialAvailable { Text(state.t("plusTrialTerms").replacingOccurrences(of:"{price}",with:product.displayPrice)).font(.headline) }
                    else { Text(state.t("plusRegularTerms").replacingOccurrences(of:"{price}",with:product.displayPrice)).font(.footnote) }
                    PrimaryButton(title:state.t(membership.trialAvailable ? "plusStartTrial":"subscribe")) { Task { await membership.purchase() } }.disabled(membership.busy || membership.checking || !membership.offerConfigured)
                } else {
                    Text(state.t("plusNotConfigured")).foregroundStyle(.secondary)
                    Button(state.t("authRetry")) { Task { await membership.load() } }.disabled(membership.busy || membership.checking)
                }
                if membership.pending { Text(state.t("plusPending")).font(.footnote) }
                Button(state.t("restore")) { Task { await membership.restore() } }.disabled(membership.busy)
                if membership.failed { Text(state.t("unavailable")).foregroundStyle(.red) }
                Text(state.t("plusRenewalNote")).font(.footnote)
                Link(state.t("manage"),destination:URL(string:"https://apps.apple.com/account/subscriptions")!)
                NavigationLink(state.t("privacy")) { LegalView(kind:"privacy") }
                Link(state.t("terms"),destination:URL(string:"https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            }.padding(24)
        }.navigationTitle(state.t("premium"))
            .task { await membership.load() }
    }
}
struct PlateView: View {
    private var allowed: Bool { membership.entitled }
    @EnvironmentObject var state: AppState
    @EnvironmentObject var membership: Membership
    @State private var portions: [Portion] = [Portion(foodID:"chicken",grams:150)]
    @State private var selected: PhotosPickerItem?
    @State private var imageData: Data?
    var body: some View {
        let photoTitle = state.t("photo")
        Group {
            if allowed {
                Form {
                    Section {
                        PhotosPicker(selection:$selected,matching:.images) { Label(photoTitle,systemImage:"photo") }
                        if let imageData, let image = UIImage(data:imageData) { Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:160) }
                        Text(state.t("photoNote")).font(.footnote)
                    }
                    ForEach($portions) { $portion in
                        Section {
                            Picker(state.t("ingredients"),selection:$portion.foodID) { ForEach(Food.all) { Text(state.t($0.id)).tag($0.id) } }
                            Stepper("\(Int(portion.grams)) g",value:$portion.grams,in:5...1000,step:5)
                        }
                    }.onDelete { portions.remove(atOffsets:$0) }
                    Button(state.t("add")) { if portions.count < 20 { portions.append(Portion(foodID:"rice",grams:100)) } }
                    Section {
                        let result = Nutrition(portions)
                        Text("\(Int(result.calories)) kcal").font(.title.bold())
                        MacroView(protein:result.protein,carbs:result.carbs,fat:result.fat)
                    }
                }.onChange(of:selected) { _, value in
                    Task {
                        if let data = try? await value?.loadTransferable(type:Data.self), data.count < 15_000_000 { imageData = data }
                    }
                }
            } else { PlusView() }
        }.navigationTitle(state.t("plate"))
    }
}
struct SettingsView: View {
    #if DEBUG
    @AppStorage("pop.badge-preview") private var badgePreview = true
    #endif
    @EnvironmentObject var account: LocalAccount
    @EnvironmentObject var state: AppState
    @EnvironmentObject var health: HealthService
    @EnvironmentObject var reminders: ReminderService
    @State private var deleting = false
    var body: some View {
        Form {
            Section { LanguagePicker(); Picker(state.t("theme"),selection:$state.theme) { Text(state.t("system")).tag("system"); Text(state.t("lightTheme")).tag("light"); Text(state.t("darkTheme")).tag("dark") } }
            #if DEBUG
            Section {
                Toggle(state.t("badgePreviewTitle"),isOn:$badgePreview)
                Text(state.t("badgePreviewNote")).font(.footnote).foregroundStyle(.secondary)
            }
            #endif
            Section(state.t("reminderSettings")) {
                Toggle(state.t("inactivityReminder"),isOn:notificationBinding(checkIn:false))
                if state.reminderEnabled { Stepper(state.t("reminderTime") + ": \(state.reminderHour):00",value:$state.reminderHour,in:8...22) }
                Toggle(state.t("workoutCheckIn"),isOn:notificationBinding(checkIn:true))
                if state.checkInEnabled { Stepper(state.t("reminderTime") + ": \(state.checkInHour):00",value:$state.checkInHour,in:8...22) }
                ReminderPauseControls()
                Text(state.t("reminderNote")).font(.footnote).foregroundStyle(.secondary)
                if reminders.denied { Text(state.t("notificationDenied")).font(.footnote).foregroundStyle(.secondary) }
                if reminders.failed { Text(state.t("unavailable")).foregroundStyle(.secondary) }
                Link(state.t("notificationSystemSettings"),destination:URL(string:UIApplication.openSettingsURLString)!)
            }
            Section {
                Toggle(state.t("restAlerts"),isOn:Binding(get:{ state.restAlerts },set:{ value in Task { if !value { state.restAlerts = false } else if await RestNotifier.shared.authorize() { state.restAlerts = true } else { state.message = state.t("notificationDenied") } } }))
                NavigationLink(state.t("watchTitle")) { WatchSettingsView() }
                NavigationLink(state.t("backupTitle")) { BackupView() }
                NavigationLink(state.t("exportProgress")) { ProgressExportView() }
                NavigationLink(state.t("offlineTitle")) { OfflineView() }
                NavigationLink(state.t("personalRecords")) { RecordsView() }
            }
            Section(state.t("widgetName")) {
                Toggle(state.t("widgetSharing"),isOn:$state.widgetSharingEnabled)
                Text(state.t("widgetSetup")).font(.footnote)
                Text(state.t("widgetPrivacy")).font(.footnote).foregroundStyle(.secondary)
                if SharedWidgetStore.fileURL == nil { Text(state.t("widgetUnavailable")).font(.footnote).foregroundStyle(.secondary) }
            }
            Section {
                NavigationLink { AccountSettingsView() } label: { HStack { Text(state.t("account"));Spacer(minLength:8);PlusMemberBadge() } }
                NavigationLink(state.t("profile")) { SetupView(existing:state.profile) }
                NavigationLink(state.t("premium")) { PlusView() }
                Link(state.t("manage"),destination:URL(string:"https://apps.apple.com/account/subscriptions")!)
                NavigationLink(state.t("privacy")) { LegalView(kind:"privacy") }
                NavigationLink(state.t("terms")) { LegalView(kind:"terms") }
            }
            Section {
                Text(state.t("safety")).font(.footnote)
                Button(state.t("delete"),role:.destructive) { deleting = true }
            }
        }.navigationTitle(state.t("settings"))
            .onChange(of:state.reminderHour) { _, _ in Task { await reminders.update(state) } }
            .onChange(of:state.checkInHour) { _, _ in Task { await reminders.update(state) } }
            .confirmationDialog(state.t("delete"),isPresented:$deleting,titleVisibility:.visible) {
                Button(state.t("delete"),role:.destructive) { if account.delete() { reminders.cancel(); RestNotifier.shared.cancel(); health.clear(); state.deleteData() } }
                Button(state.t("cancel"),role:.cancel) { }
            } message: { Text(state.t("deleteNote")) }
    }
    private func notificationBinding(checkIn: Bool) -> Binding<Bool> {
        Binding(get:{ checkIn ? state.checkInEnabled : state.reminderEnabled },set:{ enabled in
            Task {
                if enabled { let allowed = await reminders.authorize(); if !allowed { return } }
                if checkIn { state.checkInEnabled = enabled } else { state.reminderEnabled = enabled }
                await reminders.update(state)
            }
        })
    }

}
struct LegalView: View {
    @EnvironmentObject var state: AppState
    let kind: String
    var body: some View { ScrollView { VStack(alignment:.leading,spacing:20) { Text(state.t(kind + "Note"));if kind == "privacy" { Text(state.t("authPrivacyNote")) } }.padding(24) }.navigationTitle(state.t(kind)) }
}

struct RecipePhoto: View {
    let recipeID: String
    var body: some View {
        Color.clear.overlay {
            Image("food_" + recipeID).resizable().scaledToFill()
        }.clipped().clipShape(RoundedRectangle(cornerRadius:16)).accessibilityHidden(true)
    }
}
struct ExercisePhoto: View {
    @EnvironmentObject var state: AppState
    let exerciseID: String
    var body: some View {
        Image("exercise_" + exerciseID).resizable().scaledToFit()
            .background(Color.white).clipShape(RoundedRectangle(cornerRadius:12))
            .accessibilityLabel(state.t("accessExercisePhoto")+" "+state.t(exerciseID))
    }
}

struct MeasurementInput: View {
    @EnvironmentObject var state: AppState
    let title: String
    let unit: String
    @Binding var value: Double
    @Binding var isValid: Bool
    let range: ClosedRange<Double>
    let step: Double
    @State private var text = ""
    @FocusState private var focused: Bool
    private var parsed: Double? { Double(String(text.map { character in character.wholeNumberValue.flatMap { (0...9).contains($0) ? Character(String($0)) : nil } ?? character }).trimmingCharacters(in:.whitespaces).replacingOccurrences(of:"٫",with:".").replacingOccurrences(of:",",with:".")) }
    private var valid: Bool { if let number = parsed { return number.isFinite && range.contains(number) };return false }
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text(title);Spacer()
                TextField(unit,text:$text).keyboardType(.decimalPad).focused($focused)
                    .multilineTextAlignment(.trailing).frame(width:90).textFieldStyle(.roundedBorder)
                    .accessibilityLabel(title + " " + unit)
                Text(unit).foregroundStyle(.secondary)
            }
            Stepper(state.t("adjustValue"),value:$value,in:range,step:step)
            if !text.isEmpty && !valid { Text(state.t("measurementRange") + " \(Int(range.lowerBound))–\(Int(range.upperBound)) " + unit).font(.caption).foregroundStyle(.red) }
        }
        .onAppear { sync() }
        .onChange(of:text) { _, _ in isValid = valid; if valid, let number = parsed { value = number } }
        .onChange(of:value) { _, _ in if !focused || parsed != value { sync() } }
        .onChange(of:focused) { _, active in if !active { sync() } }
        .toolbar { ToolbarItemGroup(placement:.keyboard) { if focused { Spacer();Button(state.t("done")) { focused = false } } } }
    }
    private func sync() { text = value.formatted(.number.precision(.fractionLength(0...1))) }
}
struct SoftEntrance: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @EnvironmentObject var state: AppState
    private var reduced: Bool { reduceMotion || state.dailySupport.reduceMotion }
    func body(content: Content) -> some View {
        content.opacity(visible || reduced ? 1:0.96).offset(y:visible || reduced ? 0:3)
            .onAppear {
                guard !visible else { return }
                withAnimation(reduced ? nil:.easeOut(duration:0.16)) { visible = true }
            }
    }
}

struct MealSwapView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let day: Int
    let slot: Int
    let recipe: Recipe
    let scale: Double
    var body: some View {
        List {
            Text(state.t("swapNote")).font(.footnote)
            if let profile = state.profile, profile.restrictions.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                ForEach(NutritionTools.alternatives(to:recipe,scale:scale,profile:profile,ingredients:state.ingredientSwaps),id:\.0.id) { item in
                    Button {
                        state.mealSwaps["\(day)-\(slot)"] = item.0.id
                        dismiss()
                    } label: {
                        HStack {
                            RecipePhoto(recipeID:item.0.id).frame(width:64,height:64)
                            VStack(alignment:.leading) {
                                Text(state.t(item.0.id)).foregroundStyle(.primary)
                                Text("\(Int((item.0.nutrition.calories * item.1).rounded())) kcal · \(Int((item.0.nutrition.protein * item.1).rounded())) g " + state.t("protein")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Button(state.t("resetMeal")) { state.mealSwaps.removeValue(forKey:"\(day)-\(slot)"); dismiss() }
            }
        }.navigationTitle(state.t("swapMeal"))
    }
}

struct PantryView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            Section(state.t("pantrySelect")) {
                ForEach(Food.all) { food in
                    Toggle(state.t(food.id),isOn:Binding(get:{ state.pantryFoods.contains(food.id) },set:{ selected in
                        if selected { state.pantryFoods.insert(food.id) } else { state.pantryFoods.remove(food.id) }
                    }))
                }
            }
            Section(state.t("pantryResults")) {
                if let profile = state.profile {
                    let recipes = NutritionTools.pantryRecipes(profile:profile,pantry:state.pantryFoods,ingredients:state.ingredientSwaps)
                    if recipes.isEmpty { Text(state.t("pantryEmpty")) }
                    ForEach(recipes) { recipe in
                        NavigationLink { RecipeDetail(recipe:recipe,scale:1) } label: {
                            HStack {
                                RecipePhoto(recipeID:recipe.id).frame(width:60,height:60)
                                VStack(alignment:.leading) {
                                    Text(state.t(recipe.id))
                                    let missing = recipe.ingredients.filter { !state.pantryFoods.contains($0.foodID) }
                                    Text(missing.isEmpty ? state.t("pantryReady") : state.t("pantryMissing") + ": " + missing.map { state.t($0.foodID) }.joined(separator:", ")).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }.navigationTitle(state.t("pantryTitle"))
    }
}

import CoreLocation

@MainActor final class ShoppingLocation: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published var country: String?
    private(set) var coordinate: CLLocationCoordinate2D?
    private var requestID = UUID()
    @Published var loading = false
    @Published var failed = false
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    override init() { super.init(); manager.delegate = self; manager.desiredAccuracy = kCLLocationAccuracyKilometer }
    func locate() {
        requestID = UUID(); geocoder.cancelGeocode()
        failed = false; country = nil; coordinate = nil; loading = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: loading = false; failed = true
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard loading else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .denied, .restricted: loading = false; failed = true
        default: break
        }
    }
    func locationManager(_ manager: CLLocationManager,didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { loading = false; failed = true; return }
        let activeID = requestID
        geocoder.reverseGeocodeLocation(location) { [weak self] places,error in
            Task { @MainActor in
                guard let self, self.requestID == activeID else { return }
                self.coordinate = location.coordinate
                self.country = places?.first?.isoCountryCode
                self.loading = false; self.failed = self.country == nil
            }
        }
    }
    func locationManager(_ manager: CLLocationManager,didFailWithError error: Error) { loading = false; failed = true }
    func stop() { requestID = UUID(); manager.stopUpdatingLocation(); geocoder.cancelGeocode(); loading = false }
}

struct ShoppingListView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openURL) private var openURL
    @StateObject private var location = ShoppingLocation()
    private var locale: Locale { Locale(identifier:state.resolvedLanguage + "_" + state.shoppingCountry) }
    private var currency: String? { NutritionTools.currency(country:state.shoppingCountry) }
    private var items: [ShoppingItem] { state.profile.map { NutritionTools.shopping(profile:$0,swaps:state.mealSwaps,ingredients:state.ingredientSwaps) } ?? [] }
    private func priceKey(_ id: String) -> String { state.shoppingCountry + ":" + id }
    private func money(_ value: Double) -> String {
        guard let currency else { return String(format:"%.2f",value) }
        return value.formatted(.currency(code:currency).locale(locale))
    }
    private var countryCodes: [String] { Locale.Region.isoRegions.map(\.identifier).filter { $0.count == 2 }.sorted { countryName($0) < countryName($1) } }
    private func countryName(_ code: String) -> String { locale.localizedString(forRegionCode:code) ?? code }
    var body: some View {
        List {
            Section(state.t("shoppingRegion")) {
                Picker(state.t("shoppingCountry"),selection:$state.shoppingCountry) {
                    ForEach(countryCodes,id:\.self) { Text(countryName($0)).tag($0) }
                }
                Button { location.locate() } label: { Label(state.t("useLocation"),systemImage:"location") }.disabled(location.loading)
                if location.loading { ProgressView() }
                if location.failed { Text(state.t("locationFallback")).font(.footnote) }
                Text(currency ?? state.t("currencyUnknown")).font(.caption)
            }
            Section {
                Text(state.t("shoppingNote")).font(.footnote)
                Button(state.t("nearbyMarkets")) {
                    var parts = URLComponents(string:"https://maps.apple.com/")!
                    parts.queryItems = [URLQueryItem(name:"q",value:"supermarket " + countryName(state.shoppingCountry))]
                    if location.country == state.shoppingCountry, let coordinate = location.coordinate {
                        parts.queryItems = [URLQueryItem(name:"q",value:"supermarket"), URLQueryItem(name:"sll",value:"\(coordinate.latitude),\(coordinate.longitude)")]
                    }
                    if let url = parts.url { openURL(url) }
                }
                Text(state.t("stockUnknown")).font(.footnote).foregroundStyle(.secondary)
            }
            Section(state.t("shoppingList")) {
                ForEach(items) { item in
                    VStack(alignment:.leading,spacing:8) {
                        Toggle(isOn:Binding(get:{ state.purchasedFoods.contains(item.id) },set:{ selected in
                            if selected { state.purchasedFoods.insert(item.id) } else { state.purchasedFoods.remove(item.id) }
                        })) {
                            Text(state.t(["rice","quinoa","wholePasta","lentils","chickpeas","chicken","turkey","salmon"].contains(item.id) ? "shop_" + item.id : item.id) + " · " + item.grams.formatted(.number.precision(.fractionLength(0)).locale(locale)) + " g")
                        }
                        HStack {
                            Text(state.t("pricePerKg")).font(.caption)
                            TextField(state.t("priceUnknown"),value:Binding<Double?>(get:{ state.foodPrices[priceKey(item.id)] },set:{ value in
                                if let value, value.isFinite, value >= 0, value <= 1_000_000 { state.foodPrices[priceKey(item.id)] = value }
                                else { state.foodPrices.removeValue(forKey:priceKey(item.id)) }
                            }),format:.number.locale(locale)).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        }
                        if let price = state.foodPrices[priceKey(item.id)] { Text(money(price * item.grams / 1000)).font(.caption).foregroundStyle(.secondary) }
                    }.padding(.vertical,4)
                }
                if items.isEmpty { Text(state.t("pantryEmpty")) }
            }
            Section(state.t("shoppingBudget")) {
                let priced = items.filter { state.foodPrices[priceKey($0.id)] != nil }
                Text(money(priced.reduce(0) { $0 + (state.foodPrices[priceKey($1.id)] ?? 0) * $1.grams / 1000 })).font(.title2.bold())
                Text(state.t("pricedItems") + ": \(priced.count)/\(items.count)").font(.caption)
                Text(state.t("budgetNote")).font(.footnote)
                Button(state.t("resetChecks")) { state.purchasedFoods = [] }
            }
        }.navigationTitle(state.t("shoppingList"))
            .onAppear { state.refreshShoppingWeek() }
            .environment(\.locale,locale)
            .onChange(of:location.country) { _,country in if let country { state.shoppingCountry = country } }
            .onDisappear { location.stop() }
            .toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer(); Button(state.t("done")) { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil) } } }
    }
}

private struct WellnessLinkRow: View {
    let title: String
    let symbol: String
    var body: some View {
        HStack(spacing:12) {
            Image(systemName:symbol).font(.system(size:21,weight:.semibold)).foregroundStyle(.orange)
                .frame(width:44,height:44).background(.orange.opacity(0.12),in:RoundedRectangle(cornerRadius:12)).accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(.primary).frame(maxWidth:.infinity,alignment:.leading)
            Image(systemName:"chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width:16).accessibilityHidden(true)
        }.padding(14).frame(maxWidth:.infinity,minHeight:72)
            .background(.quaternary.opacity(0.45),in:RoundedRectangle(cornerRadius:18))
    }
}
struct WaterTrackerView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var reminders: ReminderService
    @State private var reviewWater: Int?
    @State private var custom = 250
    @State private var requesting = false
    private func addReviewedWater(_ amount: Int,total: Int) {
        if EntryReview.water(amount:amount,total:total) { reviewWater = amount } else { state.addWater(amount) }
    }
    var body: some View {
        TimelineView(.periodic(from:.now,by:60)) { timeline in
            let total = state.waterTotal(on:timeline.date)
            List {
                Section {
                    Text("\(total.formatted()) / \(state.waterGoal.formatted()) mL").font(.title2.bold())
                    ProgressView(value:Double(min(total,state.waterGoal)),total:Double(state.waterGoal))
                    HStack {
                        ForEach([250,500],id:\.self) { ml in
                            Button("+ \(ml) mL") { addReviewedWater(ml,total:total) }.buttonStyle(.bordered).disabled(total + ml > 10000)
                        }
                    }
                    Stepper(state.t("waterAmount") + ": \(custom) mL",value:$custom,in:50...2000,step:50)
                    Button(state.t("waterAdd")) { addReviewedWater(custom,total:total) }.disabled(total + custom > 10000)
                    Stepper(state.t("waterGoal") + ": \(state.waterGoal) mL",value:$state.waterGoal,in:500...6000,step:100)
                    Text(state.t("waterNote")).font(.footnote).foregroundStyle(.secondary)
                    Link(state.t("waterSource"),destination:URL(string:"https://www.nhs.uk/live-well/eat-well/food-guidelines-and-food-labels/water-drinks-nutrition/")!)
                }
                Section(state.t("waterReminder")) {
                    Toggle(state.t("waterReminder"),isOn:Binding(get:{ state.waterReminderEnabled },set:{ enabled in
                        requesting = true
                        Task {
                            defer { requesting = false }
                            if enabled { let allowed = await reminders.authorize(); if !allowed { return } }
                            state.waterReminderEnabled = enabled; await reminders.update(state)
                        }
                    })).disabled(requesting)
                    if state.waterReminderEnabled { Stepper(state.t("reminderTime") + ": \(state.waterReminderHour):00",value:$state.waterReminderHour,in:8...21) }
                    Text(state.t("waterReminderNote")).font(.footnote)
                    if reminders.denied { Text(state.t("notificationDenied")).font(.footnote) }
                    if reminders.failed { Text(state.t("unavailable")).font(.footnote) }
                    Link(state.t("notificationSystemSettings"),destination:URL(string:UIApplication.openSettingsURLString)!)
                }
                Section(state.t("waterToday")) {
                    let entries = state.waterEntries.filter { Calendar.current.isDate($0.date,inSameDayAs:timeline.date) }.sorted { $0.date > $1.date }
                    if entries.isEmpty { Text(state.t("noRecords")) }
                    ForEach(entries) { entry in
                        HStack {
                            Text(entry.date.formatted(date:.omitted,time:.shortened))
                            Spacer(); Text("\(entry.ml.formatted()) mL")
                            Button(role:.destructive) { state.waterEntries.removeAll { $0.id == entry.id } } label: { Image(systemName:"trash") }.accessibilityLabel(state.t("delete"))
                        }
                    }
                }
            }.navigationTitle(state.t("waterTitle"))
        }.alert(state.t("supportCheck"),isPresented:Binding(get:{ reviewWater != nil },set:{ if !$0 { reviewWater = nil } })) {
            Button(state.t("cancel"),role:.cancel) { reviewWater = nil }
            Button(state.t("supportConfirm")) { if let amount = reviewWater { state.addWater(amount) }; reviewWater = nil }
        } message: { Text(state.t("supportCheckNote")+" "+(reviewWater ?? 0).formatted()+" mL") }
        .onChange(of:state.waterReminderHour) { _,_ in Task { await reminders.update(state) } }
    }
}
struct RecoveryView: View {
    @EnvironmentObject var state: AppState
    @State private var date = Date()
    @State private var hours = 7.5
    @State private var fatigue = 2
    @State private var discomfort = false
    @State private var saved = false
    private var entry: RecoveryEntry { RecoveryEntry(date:date,sleepHours:hours,fatigue:fatigue,discomfort:discomfort) }
    var body: some View {
        Form {
            Section(state.t("recoveryLog")) {
                DatePicker(state.t("day"),selection:$date,in:...Date(),displayedComponents:.date)
                Stepper(state.t("sleepHours") + ": " + hours.formatted(.number.precision(.fractionLength(1))),value:$hours,in:0...16,step:0.5)
                Picker(state.t("fatigue"),selection:$fatigue) { ForEach(1...5,id:\.self) { Text(state.t("fatigue\($0)")).tag($0) } }
                Toggle(state.t("recoveryDiscomfort"),isOn:$discomfort)
                Button(state.t("recoverySave")) { state.logRecovery(entry); saved = true }.disabled(!entry.valid)
                if saved { Label(state.t("recoverySaved"),systemImage:"checkmark.circle") }
            }
            Section(state.t("recoveryAdvice")) {
                Text(state.t(entry.adviceKey))
                Text(state.t("recoveryNote")).font(.footnote).foregroundStyle(.secondary)
                Link(state.t("sleepSource"),destination:URL(string:"https://www.cdc.gov/sleep/about/")!)
            }
            Section(state.t("recoveryHistory")) {
                ForEach(state.recoveryEntries.sorted { $0.date > $1.date }) { entry in
                    VStack(alignment:.leading) {
                        Text(entry.date.formatted(date:.abbreviated,time:.omitted))
                        Text(state.t("sleepHours") + ": " + entry.sleepHours.formatted(.number.precision(.fractionLength(1))) + " · " + state.t("fatigue\(entry.fatigue)")).font(.caption)
                        Button(state.t("delete"),role:.destructive) { state.recoveryEntries.removeAll { $0.id == entry.id } }
                    }
                }
            }
        }.navigationTitle(state.t("recoveryTitle"))
            .onAppear { load() }
            .onChange(of:date) { _,_ in load() }
            .onChange(of:hours) { _,_ in saved = false }
            .onChange(of:fatigue) { _,_ in saved = false }
            .onChange(of:discomfort) { _,_ in saved = false }
    }
    private func load() {
        if let entry = state.recovery(on:date) { hours = entry.sleepHours; fatigue = entry.fatigue; discomfort = entry.discomfort }
        else { hours = 7.5; fatigue = 2; discomfort = false }
        saved = false
    }
}
struct BudgetMealsView: View {
    @EnvironmentObject var state: AppState
    @State private var day = 0
    private func money(_ value: Double) -> String {
        let locale = Locale(identifier:state.resolvedLanguage + "_" + state.shoppingCountry)
        guard let currency = NutritionTools.currency(country:state.shoppingCountry) else { return value.formatted(.number.locale(locale)) + " · " + state.t("currencyUnknown") }
        return value.formatted(.currency(code:currency).locale(locale))
    }
    var body: some View {
        List {
            Section {
                Text(state.t("budgetMealsNote")).font(.footnote)
                NavigationLink(state.t("shoppingList")) { ShoppingListView() }
                Picker(state.t("day"),selection:$day) { ForEach(0..<7,id:\.self) { Text("\($0+1)").tag($0) } }.pickerStyle(.segmented)
            }
            if let profile = state.profile {
                let meals = NutritionTools.meals(profile:profile,day:day,swaps:state.mealSwaps,ingredients:state.ingredientSwaps)
                if meals.isEmpty { Text(state.t("pantryEmpty")) }
                ForEach(Array(meals.enumerated()),id:\.offset) { slot,item in
                    Section(state.t(item.0.id)) {
                        NavigationLink { RecipeDetail(recipe:item.0,scale:item.1) } label: {
                            BudgetMealPreview(recipe:item.0,scale:item.1)
                        }
                        if let originalCost = NutritionTools.recipeCost(item.0,scale:item.1,country:state.shoppingCountry,prices:state.foodPrices) {
                            Text(state.t("currentMealCost") + ": " + money(originalCost))
                            let options = NutritionTools.budgetAlternatives(to:item.0,scale:item.1,profile:profile,country:state.shoppingCountry,prices:state.foodPrices,ingredients:state.ingredientSwaps)
                            if options.isEmpty { Text(state.t("noBudgetOptions")).font(.footnote) }
                            ForEach(options) { option in
                                VStack(alignment:.leading,spacing:8) {
                                    NavigationLink { RecipeDetail(recipe:option.recipe,scale:option.scale) } label: {
                                        BudgetMealPreview(recipe:option.recipe,scale:option.scale)
                                    }
                                    Text(money(option.cost) + " · " + state.t("budgetSavings") + " " + money(originalCost-option.cost)).font(.subheadline).foregroundStyle(.secondary)
                                    Button(state.t("useBudgetMeal")) { state.mealSwaps["\(day)-\(slot)"] = option.id }.buttonStyle(.bordered)
                                }
                            }
                        } else {
                            Text(state.t("budgetMissingPrices")).font(.footnote)
                            let missing = item.0.ingredients.filter { state.foodPrices[state.shoppingCountry + ":" + $0.foodID] == nil }
                            Text(missing.map { state.t($0.foodID) }.joined(separator:", ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.navigationTitle(state.t("budgetMeals"))
    }
}
private struct BudgetMealPreview: View {
    @EnvironmentObject var state: AppState
    let recipe: Recipe
    let scale: Double
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            RecipePhoto(recipeID:recipe.id).frame(maxWidth:.infinity).frame(height:160)
            Text(state.t(recipe.id)).font(.headline).foregroundStyle(.primary)
            Text("\(Int((recipe.nutrition.calories*scale).rounded())) kcal · \(Int((recipe.nutrition.protein*scale).rounded())) g " + state.t("protein"))
                .font(.subheadline).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,4)
    }
}

struct WeeklyReviewView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        TimelineView(.periodic(from:.now,by:60)) { context in
            let review = WeeklyReview(water:state.waterEntries,recovery:state.recoveryEntries,meals:state.mealRecords,body:state.bodyRecords,workouts:state.workouts,quick:state.quickSessions,now:context.date)
            List {
                Section {
                    Text(review.interval.start.formatted(date:.abbreviated,time:.omitted) + " – " + review.interval.end.addingTimeInterval(-1).formatted(date:.abbreviated,time:.omitted))
                    Text(state.t("weeklyNote")).font(.footnote).foregroundStyle(.secondary)
                }
                Section(state.t("training")) {
                    if let profile = state.profile {
                        let scheduled = state.trainingDays(profile)
                        let completed = scheduled.filter { state.completions.contains(state.completionKey($0)) }.count
                        LabeledContent(state.t("weeklyPlanned"),value:"\(completed)/\(scheduled.count)")
                    }
                    LabeledContent(state.t("weeklyGuided"),value:review.guidedCount.formatted())
                    LabeledContent(state.t("weeklyQuick"),value:review.quickCount.formatted())
                    LabeledContent(state.t("weeklyQuickMinutes"),value:review.quickMinutes.formatted(.number.precision(.fractionLength(1))))
                    Text(state.t("weeklyTrainingNote")).font(.footnote)
                }
                Section(state.t("nutrition")) {
                    LabeledContent(state.t("weeklyMealCount"),value:review.loggedMeals.formatted())
                    LabeledContent(state.t("weeklyMealCalories"),value:review.averageCalories.map { $0.formatted(.number.precision(.fractionLength(0))) + " kcal" } ?? state.t("noRecords"))
                    Text(state.t("recordedDays") + ": \(review.mealDays)/7").font(.caption)
                    Text(state.t("weeklyMealsNote")).font(.footnote)
                }
                Section(state.t("waterTitle")) {
                    LabeledContent(state.t("weeklyWater"),value:review.averageWater.map { $0.formatted(.number.precision(.fractionLength(0))) + " mL" } ?? state.t("noRecords"))
                    Text(state.t("recordedDays") + ": \(review.waterDays)/7").font(.caption)
                }
                Section(state.t("recoveryTitle")) {
                    LabeledContent(state.t("weeklySleep"),value:review.averageSleep.map { $0.formatted(.number.precision(.fractionLength(1))) + " h" } ?? state.t("noRecords"))
                    Text(state.t("recordedDays") + ": \(review.recoveryDays)/7").font(.caption)
                }
                Section(state.t("progressDashboard")) {
                    LabeledContent(state.t("weeklyWeight"),value:review.weightChange.map { $0.formatted(.number.precision(.fractionLength(1))) + " kg" } ?? state.t("needTwoWeights"))
                    NavigationLink(state.t("progressDashboard")) { ProgressDashboardView() }
                }
            }.navigationTitle(state.t("weeklyReview"))
        }
    }
}
struct QuickWorkoutView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var minutes = 10
    @State private var discard = false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text(state.t("quickNote")).font(.footnote).foregroundStyle(.secondary)
                if let recovery = state.recovery() { Card { Text(state.t(recovery.adviceKey)) } }
                if let draft = state.quickDraft {
                    TimelineView(.periodic(from:.now,by:1)) { context in
                        let phase = draft.phase(at:context.date)
                        let elapsed = draft.elapsed(at:context.date)
                        Card {
                            Text(state.t(phase.key)).font(.title2.bold())
                            Text(Duration.seconds(phase.remaining).formatted(.time(pattern:.minuteSecond))).font(.largeTitle.monospacedDigit())
                            ProgressView(value:elapsed,total:Double(draft.minutes*60))
                            if let id = phase.exerciseID,let exercise = Exercise.all.first(where:{ $0.id == id }) {
                                Text(state.t(id)).font(.headline)
                                ExercisePhoto(exerciseID:id).frame(maxHeight:240)
                                NavigationLink(state.t("quickInstructions")) { ExerciseDetailView(exercise:exercise) }
                            }
                            if phase.key == "quickWarmup" || phase.key == "quickCooldown" { Text(state.t("quickWalkNote")).font(.footnote) }
                            if phase.key == "quickFinished" {
                                Button(state.t("quickSave")) { state.finishQuick() }.buttonStyle(.borderedProminent)
                            } else {
                                Button(state.t(draft.runningSince == nil ? "quickResume":"quickPause")) {
                                    if draft.runningSince != nil { state.pauseQuick() }
                                    else { var next = draft; next.resume(at:Date()); state.quickDraft = next }
                                }.buttonStyle(.borderedProminent)
                                Button(state.t("quickSavePartial")) { state.finishQuick() }.disabled(elapsed < 1)
                            }
                            Button(state.t("discardWorkout"),role:.destructive) { state.pauseQuick(); discard = true }
                        }
                    }
                } else {
                    Picker(state.t("quickDuration"),selection:$minutes) { ForEach([10,15,20],id:\.self) { Text("\($0) " + state.t("quickMinutesUnit")).tag($0) } }.pickerStyle(.segmented)
                    Text(state.t("quickStructure")).font(.subheadline)
                    Button(state.t("quickStart")) {
                        var draft = QuickSession(minutes:minutes); draft.resume(at:Date()); state.quickDraft = draft
                    }.buttonStyle(.borderedProminent).disabled(state.workoutDraft != nil)
                    if state.workoutDraft != nil { Text(state.t("quickDraftConflict")).font(.footnote) }
                    ForEach(["squat","wallPushup","birdDog","gluteBridge","calfRaise","march"],id:\.self) { id in
                        if let exercise = Exercise.all.first(where:{ $0.id == id }) { ExerciseRow(exercise:exercise) }
                    }
                }
                if !state.quickSessions.isEmpty {
                    Card {
                        Text(state.t("weeklyQuick")).font(.headline)
                        ForEach(state.quickSessions.sorted { ($0.finished ?? $0.started) > ($1.finished ?? $1.started) }) { session in
                            HStack {
                                VStack(alignment:.leading) {
                                    Text((session.finished ?? session.started).formatted(date:.abbreviated,time:.shortened))
                                    Text((session.accumulated/60).formatted(.number.precision(.fractionLength(1))) + " " + state.t("quickMinutesUnit")).font(.caption)
                                }
                                Spacer()
                                Button(role:.destructive) { state.quickSessions.removeAll { $0.id == session.id } } label: { Image(systemName:"trash") }.accessibilityLabel(state.t("delete"))
                            }
                        }
                    }
                }
            }.padding(20)
        }.navigationTitle(state.t("quickTitle"))
            .onDisappear { state.pauseQuick() }
            .onChange(of:scenePhase) { _,phase in if phase != .active { state.pauseQuick() } }
            .confirmationDialog(state.t("discardWorkout"),isPresented:$discard,titleVisibility:.visible) {
                Button(state.t("discardWorkout"),role:.destructive) { state.quickDraft = nil }
                Button(state.t("cancel"),role:.cancel) { }
            }
    }
}

struct MealPrepView: View {
    var recipe: Recipe? = nil
    var scale = 1.0
    var body: some View { PlusAccess(feature:"plusPrep") { MealPrepContentView(recipe:recipe,scale:scale) } }
}
private struct MealPrepContentView: View {
    @EnvironmentObject var state: AppState
    var recipe: Recipe? = nil
    var scale = 1.0
    private var settings: MealPrepSettings { state.mealPrepSettings }
    private var plan: MealPrepPlan {
        if let recipe { return MealPrepPlan(recipe:recipe,scale:scale,portions:settings.portions) }
        guard let profile = state.profile else { return MealPrepPlan(recipe:Recipe.all[0],scale:0,portions:0) }
        return MealPrepPlan(profile:profile,swaps:state.mealSwaps,settings:settings,ingredients:state.ingredientSwaps)
    }
    private var shareText: String {
        state.t("prepShopping") + "\n" + plan.shopping.map { item in
            purchaseName(item.id) + ": " + item.grams.formatted(.number.precision(.fractionLength(0))) + " g"
        }.joined(separator:"\n") + "\n\n" + state.t("prepShoppingNote")
    }
    private func purchaseName(_ id: String) -> String {
        state.t(["rice","quinoa","wholePasta","lentils","chickpeas","chicken","turkey","salmon"].contains(id) ? "shop_" + id:id)
    }
    var body: some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:18) {
                Card {
                    if recipe != nil {
                        Stepper(state.t("prepPortions") + ": \(settings.portions)",value:$state.mealPrepSettings.portions,in:1...20)
                    } else {
                        Picker(state.t("prepDays"),selection:Binding(get:{ settings.days },set:{ days in
                            var updated = settings; updated.days = days; updated.startDay = min(updated.startDay,7-days); state.mealPrepSettings = updated
                        })) { ForEach(3...5,id:\.self) { Text("\($0)").tag($0) } }.pickerStyle(.segmented)
                        Stepper(state.t("prepPeople") + ": \(settings.people)",value:$state.mealPrepSettings.people,in:1...6)
                        Picker(state.t("prepStart"),selection:$state.mealPrepSettings.startDay) {
                            ForEach(0...(7-settings.days),id:\.self) { Text(state.t("day") + " \($0+1)").tag($0) }
                        }
                    }
                    Text(state.t(recipe == nil ? "prepPlanNote":"prepRecipeNote")).font(.footnote).foregroundStyle(.secondary)
                }
                if plan.recipes.isEmpty { Text(state.t("pantryEmpty")) }
                else {
                    Card {
                        Text(state.t("prepTotal") + ": \(plan.portions) " + state.t("prepPortions")).font(.headline)
                        Text(plan.nutrition.calories.formatted(.number.precision(.fractionLength(0))) + " kcal")
                        MacroView(protein:plan.nutrition.protein,carbs:plan.nutrition.carbs,fat:plan.nutrition.fat)
                    }
                    ForEach(plan.recipes) { batch in
                        Card {
                            NavigationLink { RecipeDetail(recipe:batch.recipe,scale:batch.perPortionScale) } label: {
                                BudgetMealPreview(recipe:batch.recipe,scale:batch.perPortionScale)
                            }.buttonStyle(.plain)
                            Text(state.t("prepPortions") + ": \(batch.portions) · " + state.t("prepPerPortion")).font(.caption)
                            Text(state.t("prepBatchIngredients")).font(.headline)
                            ForEach(batch.recipe.ingredients) { portion in
                                HStack(alignment:.top) {
                                    Text(state.t(portion.foodID)).frame(maxWidth:.infinity,alignment:.leading)
                                    Text((portion.grams*batch.totalScale).formatted(.number.precision(.fractionLength(0))) + " g").foregroundStyle(.secondary)
                                }
                            }
                            Text(state.t(batch.recipe.methodKey)).font(.footnote)
                        }
                    }
                    Card {
                        Text(state.t("prepShopping")).font(.title3.bold())
                        Text(state.t("prepShoppingNote")).font(.footnote).foregroundStyle(.secondary)
                        ForEach(plan.shopping) { item in
                            HStack(alignment:.top) {
                                Text(purchaseName(item.id)).frame(maxWidth:.infinity,alignment:.leading)
                                Text(item.grams.formatted(.number.precision(.fractionLength(0))) + " g").foregroundStyle(.secondary)
                            }
                        }
                        ShareLink(item:shareText) { Label(state.t("prepShare"),systemImage:"square.and.arrow.up") }.buttonStyle(.bordered)
                    }
                    Card {
                        Text(state.t("prepStorageTitle")).font(.headline)
                        Text(state.t("prepStorageNote")).font(.footnote)
                        Link(state.t("prepStorageSource"),destination:URL(string:"https://www.fsis.usda.gov/food-safety/safe-food-handling-and-preparation/food-safety-basics/leftovers-and-food-safety")!)
                    }
                }
            }.padding(20)
        }.navigationTitle(state.t("mealPrep"))
    }
}
