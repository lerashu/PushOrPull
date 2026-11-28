import SwiftUI
import UniformTypeIdentifiers

struct GrowthHub: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            NavigationLink(state.t("guideTitle")) { FirstWeekGuideView() }
            NavigationLink(state.t("budgetWorkoutTitle")) { TimeBudgetWorkoutView() }
            NavigationLink(state.t("badgesTitle")) { AchievementsView() }
            NavigationLink(state.t("monthlySummary")) { MonthlySummaryView() }
            NavigationLink(state.t("comparisonTitle")) { LiftComparisonView() }
            NavigationLink(state.t("issueTitle")) { IssueReportView() }
        }.navigationTitle(state.t("growthTitle"))
    }
}
struct MonthlySummaryView: View {
    @EnvironmentObject var state: AppState
    private var start: Date { Calendar.current.date(byAdding:.day,value:-29,to:Date()) ?? Date() }
    private var guided: [GuidedWorkout] { state.workouts.filter { $0.valid && $0.allComplete && $0.finished.map { $0 >= start && $0 <= Date() } == true } }
    private var quick: [QuickSession] { state.quickSessions.filter { $0.valid && $0.finished.map { $0 >= start && $0 <= Date() } == true && $0.elapsed(at:$0.finished!) >= Double($0.minutes * 60) } }
    private var lifts: [LiftSession] { state.liftLogs.filter { $0.valid && !$0.pain && $0.goodTechnique && $0.date >= start && $0.date <= Date() } }
    private var volume: Double { lifts.flatMap(\.sets).reduce(0) { $0 + $1.kg * Double($1.repetitions) } }
    var body: some View {
        List {
            Section { Text(state.t("monthlySummaryNote")).font(.footnote).foregroundStyle(.secondary) }
            Section(state.t("training")) {
                LabeledContent(state.t("monthlyWorkouts"),value:(guided.count + quick.count).formatted())
                LabeledContent(state.t("monthlyGuided"),value:guided.count.formatted())
                LabeledContent(state.t("monthlyQuick"),value:quick.count.formatted())
                LabeledContent(state.t("monthlyVolume"),value:volume.formatted(.number.precision(.fractionLength(0))) + " kg·rep")
            }
            Section(state.t("monthlyFocus")) {
                if let exercise = Exercise.all.max(by:{ lhs,rhs in lifts.filter { $0.exerciseID == lhs.id }.count < lifts.filter { $0.exerciseID == rhs.id }.count }), lifts.contains(where:{ $0.exerciseID == exercise.id }) {
                    Text(state.t(exercise.id))
                } else { Text(state.t("monthlyNoData")).foregroundStyle(.secondary) }
            }
        }.navigationTitle(state.t("monthlySummary"))
    }
}
struct FirstWeekGuideView: View {
    @EnvironmentObject var state: AppState
    @State private var now = Date()
    func complete(_ step: Int) -> Bool { state.guideStepComplete(step,now:now) }
    var body: some View {
        List {
            Section { Text(state.t("guideHint")) }
            if state.growth.guideStart == nil {
                Button(state.t("guideStart")) { var value = state.growth; value.guideStart = Date(); _ = state.saveGrowth(value); now = Date() }
            } else {
                Section {
                    ProgressView(value:Double((1...7).filter { complete($0) || ($0 == 6 && state.growth.skipWalk) }.count),total:7)
                    Text(state.t("guideProgressNote")).font(.footnote)
                }
                ForEach(1...7,id:\.self) { step in
                    Section(state.t("guideStep")+" \(step)") {
                        Label(state.t("guideTask\(step)"),systemImage:complete(step) ? "checkmark.circle.fill" : "circle")
                        destination(step)
                        if [1,5,7].contains(step) {
                            Toggle(state.t("guideReadDone"),isOn:Binding(get:{ state.growth.checked.contains(step) },set:{ checked in var value = state.growth; if checked { value.checked.insert(step) } else { value.checked.remove(step) }; _ = state.saveGrowth(value) }))
                        }
                        if step == 6 {
                            Toggle(state.t("guideSkipWalk"),isOn:Binding(get:{ state.growth.skipWalk },set:{ skip in var value = state.growth; value.skipWalk = skip; _ = state.saveGrowth(value) }))
                        }
                    }
                }
            }
        }.navigationTitle(state.t("guideTitle"))
            .onAppear { now = Date() }
            .onReceive(Timer.publish(every:60,on:.main,in:.common).autoconnect()) { now = $0 }
    }
    @ViewBuilder func destination(_ step: Int) -> some View {
        switch step {
        case 1: NavigationLink(state.t("guideOpen")) { SettingsView() }
        case 2: NavigationLink(state.t("guideOpen")) { WaterTrackerView() }
        case 3: NavigationLink(state.t("guideOpen")) { RecipesView() }
        case 4: NavigationLink(state.t("guideOpen")) { TrainingView() }
        case 5: NavigationLink(state.t("guideOpen")) { ExerciseLibraryView() }
        case 6: NavigationLink(state.t("guideOpen")) { WalkRoutesView() }
        default: NavigationLink(state.t("guideOpen")) { PersonalDigestView() }
        }
    }
}
struct TimeBudgetWorkoutView: View {
    @EnvironmentObject var state: AppState
    @State private var minutes = 25
    @State private var day = 0
    @State private var showing = false
    var body: some View {
        ScrollView {
            if let profile = state.profile {
                VStack(alignment:.leading,spacing:18) {
                    Text(state.t("budgetWorkoutHint")).font(.footnote).foregroundStyle(.secondary)
                    Picker(state.t("budgetMinutes"),selection:$minutes) { ForEach([15,25,35,45,60],id:\.self) { Text("\($0) "+state.t("minutes")).tag($0) } }.pickerStyle(.menu)
                    Picker(state.t("budgetDay"),selection:$day) { ForEach(state.trainingDays(profile),id:\.self) { Text(state.t("budgetDay")+" \($0+1)").tag($0) } }.pickerStyle(.menu)
                    if let plan = state.makeBudgetWorkout(profile,day:day,minutes:minutes) {
                        Text(state.t("budgetEstimated")+" "+(Double(TimeBudgetPlan.seconds(plan))/60).rounded(.up).formatted()+" "+state.t("minutes")).font(.headline)
                        ForEach(plan.moves) { move in
                            Card {
                                Text(state.t(move.exerciseID)).font(.headline)
                                Text(state.t("budgetSets")+": \(move.sets.count)")
                                ForEach(move.sets) { set in Text("\(set.amount) "+state.t(Exercise.all.first(where:{ $0.id == move.exerciseID })!.timed ? "durationSeconds" : "repetitions")) }
                            }
                        }
                        Button(state.t("budgetStart")) {
                            if state.startBudgetWorkout(day:day,minutes:minutes) { showing = true }
                            else { state.message = state.t("budgetBlocked") }
                        }.buttonStyle(.borderedProminent).disabled(state.workoutDraft != nil || state.quickDraft != nil)
                    }
                    if state.workoutDraft != nil { NavigationLink(state.t("resumeWorkout")) { GuidedWorkoutView() } }
                }.padding(20)
            }
        }.navigationTitle(state.t("budgetWorkoutTitle"))
            .onAppear { if let profile = state.profile,!state.trainingDays(profile).contains(day) { day = state.trainingDays(profile).first ?? 0 } }
            .navigationDestination(isPresented:$showing) { GuidedWorkoutView() }
    }
}
struct AchievementsView: View {
    @AppStorage("pop.badge-preview") private var previewRequested = true
    private var preview: Bool { BadgePreviewMode.enabled(previewRequested) }
    @EnvironmentObject var state: AppState
    private let keys = ["badgeFirstWorkout","badgeTenWorkouts","badgeTwentyFive","badgeFirstMeal","badgeFirstWalk","badgePersonalBest"]
    var body: some View {
        Group {
            let earned = EarnedBadges.keys(workouts:state.workouts,quick:state.quickSessions,lifts:state.liftLogs,meals:state.mealRecords,outside:state.dailySupport.outside,products:state.features.productRecords,routes:state.personalTools.routes,now:Date())
            List {
                ActivityMilestoneSection()
                Text(state.t("badgesHint")).font(.footnote)
                ForEach(keys,id:\.self) { key in
                    VStack(alignment:.leading,spacing:8) {
                        Label(state.t(key),systemImage:(preview || earned.contains(key)) ? "medal.fill" : "medal")
                        Text(state.t(preview ? "badgePreviewStatus" : earned.contains(key) ? "badgeEarned" : "badgeNotYet")).font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical,8).accessibilityElement(children:.combine)
                }
            }.navigationTitle(state.t("badgesTitle"))
        }
    }
}
struct LiftComparisonView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dynamicTypeSize) private var textSize
    var initialExercise: String? = nil
    @State private var exerciseID = "dbBench"
    @State private var beforeID: UUID?
    @State private var afterID: UUID?
    private var history: [LiftSession] { state.liftLogs.filter { $0.exerciseID == exerciseID && $0.valid && !$0.pain && $0.goodTechnique && $0.date <= Date() }.sorted { $0.date > $1.date } }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text(state.t("comparisonHint")).font(.footnote).foregroundStyle(.secondary)
                Picker(state.t("comparisonExercise"),selection:$exerciseID) { ForEach(Exercise.all.filter(\.weighted)) { Text(state.t($0.id)).tag($0.id) } }.pickerStyle(.menu)
                if history.count >= 2 {
                    Picker(state.t("comparisonBefore"),selection:$beforeID) { ForEach(history) { Text($0.date.formatted(date:.abbreviated,time:.shortened)).tag(Optional($0.id)) } }.pickerStyle(.menu)
                    Picker(state.t("comparisonAfter"),selection:$afterID) { ForEach(history) { Text($0.date.formatted(date:.abbreviated,time:.shortened)).tag(Optional($0.id)) } }.pickerStyle(.menu)
                    if let first = history.first(where:{ $0.id == beforeID }),let second = history.first(where:{ $0.id == afterID }),let comparison = LiftComparison(first,second) {
                        if textSize >= .xxxLarge { VStack { session(first,"comparisonBefore"); session(second,"comparisonAfter") } }
                        else { HStack(alignment:.top) { session(first,"comparisonBefore"); session(second,"comparisonAfter") } }
                        if let delta = comparison.comparableRepetitionChange {
                            Text(state.t(delta > 0 ? "helpMoreReps" : delta < 0 ? "helpFewerReps" : "helpSameReps").replacingOccurrences(of:"{count}",with:abs(delta).formatted())).font(.headline)
                        } else { Text(state.t("helpMixedLogs")).font(.footnote) }
                        Text(state.t("comparisonLoadChange")+": "+comparison.loadChange.formatted()+" kg")
                        Text(state.t("comparisonVolumeChange")+": "+comparison.volumeChange.formatted()+" kg·rep")
                    } else { Text(state.t("comparisonOrder")) }
                } else { Text(state.t("comparisonNeedTwo")) }
            }.padding(20)
        }.navigationTitle(state.t("comparisonTitle"))
            .onAppear { if let initialExercise { exerciseID = initialExercise }; reset() }
            .onChange(of:exerciseID) { _, _ in reset() }
    }
    func reset() { afterID = history.first?.id; beforeID = history.dropFirst().first?.id }
    func session(_ log: LiftSession,_ key: String) -> some View {
        Card {
            Text(state.t(key)).font(.headline)
            Text(log.date,format:.dateTime.day().month().year()).font(.caption)
            Text(state.t("comparisonMaxLoad")+": "+(log.sets.map(\.kg).max() ?? 0).formatted()+" kg")
            Text(state.t("comparisonReps")+": "+log.sets.reduce(0) { $0+$1.repetitions }.formatted())
            Text(state.t("comparisonVolume")+": "+LiftComparison.volume(log).formatted()+" kg·rep")
            ForEach(log.sets) { set in Text("\(set.kg.formatted()) kg × \(set.repetitions)").font(.caption) }
        }.accessibilityElement(children:.combine)
    }
}
struct IssueReportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = String(decoding:configuration.file.regularFileContents ?? Data(),as:UTF8.self) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:Data(text.utf8)) }
}
struct IssueReportView: View {
    @EnvironmentObject var state: AppState
    @State private var area = IssueArea.home
    @State private var details = ""
    @State private var diagnostics = false
    @State private var preview: String?
    @State private var exporting = false
    var report: SupportReport {
        SupportReport(area:area,description:details,diagnostics:diagnostics ? ["appVersion":Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0","osVersion":ProcessInfo.processInfo.operatingSystemVersionString,"language":state.resolvedLanguage] : nil)
    }
    var body: some View {
        Form {
            Section {
                Text(state.t("issueHint")).font(.footnote)
                Picker(state.t("issueArea"),selection:$area) { ForEach(IssueArea.allCases,id:\.self) { Text(state.t("issue_"+$0.rawValue)).tag($0) } }
                TextField(state.t("issueDescription"),text:$details,axis:.vertical).lineLimit(4...12)
                Toggle(state.t("issueDiagnostics"),isOn:$diagnostics)
                Text(state.t("issuePrivacy")).font(.footnote).foregroundStyle(.secondary)
                Button(state.t("issuePreview")) { preview = try? report.preview() }.disabled(!report.valid)
            }
            if let preview {
                Section(state.t("issuePreview")) {
                    Text(preview).font(.caption.monospaced()).textSelection(.enabled)
                    ShareLink(item:preview) { Label(state.t("issueShare"),systemImage:"square.and.arrow.up") }
                    Button(state.t("issueSave")) { exporting = true }
                }
            }
        }.navigationTitle(state.t("issueTitle"))
            .onChange(of:details) { _, _ in preview = nil }
            .onChange(of:area) { _, _ in preview = nil }
            .onChange(of:diagnostics) { _, _ in preview = nil }
            .fileExporter(isPresented:$exporting,document:IssueReportFile(text:preview ?? ""),contentType:.json,defaultFilename:"PushOrPull-issue") { result in if case .failure = result { state.message = state.t("saveFailed") } }
    }
}

// Contextual help stays inside the existing flows; no extra tab or stored health inference.
struct ContextHelp: View {
    @EnvironmentObject var state: AppState
    @State private var expanded = false
    var body: some View {
        DisclosureGroup(state.t("helpTerms"),isExpanded:$expanded) {
            VStack(alignment:.leading,spacing:12) {
                ForEach(["helpCalories","helpMacros","helpSets","helpRIR"],id:\.self) { key in Text(state.t(key)) }
            }.font(.subheadline).padding(.vertical,8)
        }
    }
}
struct PracticalHelp: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        DisclosureGroup(state.t("helpStuck")) {
            VStack(alignment:.leading,spacing:12) {
                NavigationLink(state.t("helpTime")) { TimeBudgetWorkoutView() }
                NavigationLink(state.t("helpEquipment")) { SettingsView() }
                NavigationLink(state.t("helpHard")) { ExerciseLibraryView() }
                Text(state.t("helpHardNote")).font(.footnote).foregroundStyle(.secondary)
            }.padding(.vertical,8)
        }
    }
}
struct TodayHelpCard: View {
    @EnvironmentObject var state: AppState
    let profile: Profile
    var body: some View {
        TimelineView(.periodic(from:.now,by:60)) { context in
            let day = (Calendar.current.component(.weekday,from:context.date)+5)%7
            let planned = state.trainingDays(profile,now:context.date).contains(day)
            let done = state.workouts.contains { $0.valid && $0.allComplete && $0.finished.map { $0 <= context.date && Calendar.current.isDate($0,inSameDayAs:context.date) } == true } || state.quickSessions.contains { $0.valid && $0.finished.map { $0 <= context.date && Calendar.current.isDate($0,inSameDayAs:context.date) } == true && $0.elapsed(at:context.date) >= Double($0.minutes*60) }
            let last = state.workouts.filter { $0.valid && $0.allComplete }.compactMap(\.finished).filter { $0 <= context.date }.max()
            let returning = last.map { Calendar.current.dateComponents([.day],from:$0,to:context.date).day ?? 0 >= 14 } ?? false
            Card {
                Label(state.t("helpToday"),systemImage:"lightbulb.fill").font(.headline).foregroundStyle(.orange)
                if state.workoutDraft != nil {
                    Text(state.t("helpResumeNote"))
                    NavigationLink(state.t("resumeWorkout")) { GuidedWorkoutView() }.buttonStyle(.borderedProminent)
                } else if state.quickDraft != nil {
                    Text(state.t("helpResumeNote"))
                    NavigationLink(state.t("quickTitle")) { QuickWorkoutView() }.buttonStyle(.borderedProminent)
                } else if returning {
                    Text(state.t("helpReturn"))
                    NavigationLink(state.t("budgetWorkoutTitle")) { TimeBudgetWorkoutView() }.buttonStyle(.borderedProminent)
                } else if planned && !done {
                    Text(state.t("helpPlanned"))
                    NavigationLink(state.t("training")) { TrainingView() }.buttonStyle(.borderedProminent)
                } else {
                    Text(state.t(done ? "helpDone" : "helpRest"))
                    NavigationLink(state.t("recipes")) { RecipesView() }.buttonStyle(.borderedProminent)
                }
                PracticalHelp()
            }
        }
    }
}

struct WhyThisPlan: View {
    @EnvironmentObject var state: AppState
    let profile: Profile
    var body: some View {
        DisclosureGroup(state.t("supportWhy")) {
            VStack(alignment:.leading,spacing:10) {
                Text(state.t("supportWhyEnergy"))
                Text("\(profile.weight.formatted()) kg · \(profile.height.formatted()) cm · \(profile.age)")
                Text(state.t("maintenanceCalories")+": "+profile.maintenanceCalories.rounded().formatted()+" kcal")
                Text(state.t("goalAdjustment")+": "+profile.goalAdjustment.rounded().formatted()+" kcal")
                Text(state.t("supportWhyTraining"))
                NavigationLink(state.t("settings")) { SettingsView() }
            }.font(.footnote).padding(.vertical,8)
        }
    }
}
struct FirstWorkoutSupport: View {
    @EnvironmentObject var state: AppState
    let draft: GuidedWorkout
    let exercise: Exercise
    private var first: Bool { state.growth.introHidden == false || !state.workouts.contains { $0.valid && $0.allComplete && $0.finished.map { $0 <= Date() } == true } }
    var body: some View {
        if first && state.growth.introHidden != true {
            Card {
                Label(state.t("supportFirst"),systemImage:"hand.wave.fill").font(.headline)
                if draft.completedSets == 0 {
                    Text(state.t("supportFirstWarmup"))
                    NavigationLink(state.t("toolsWarmup")) { PreparationFlowView(exerciseIDs:draft.moves.map(\.exerciseID),coolDown:false) }
                }
                Text(state.t(exercise.weighted ? "supportFirstLoad" : "supportFirstMove"))
                Text(state.t(draft.remainingRest(at:Date()) > 0 ? "supportFirstRest" : "supportFirstRecord"))
                Button(state.t("supportHide")) { var value = state.growth; value.introHidden = true; _ = state.saveGrowth(value) }.font(.caption)
            }
        }
    }
}
struct ReminderPauseControls: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var reminders: ReminderService
    func pause(_ days: Int?) {
        var value = state.growth
        value.reminderPauseUntil = days.flatMap { Calendar.current.date(byAdding:.day,value:$0,to:Calendar.current.startOfDay(for:Date())) }
        _ = state.saveGrowth(value)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if let until = state.growth.reminderPauseUntil, until > Date() {
                Text(state.t("supportPaused")+" "+until.formatted(date:.abbreviated,time:.shortened))
                Button(state.t("supportResume")) { pause(nil) }
            }
            Button(state.t("supportSkipToday")) { pause(1) }
            Button(state.t("supportPauseWeek")) { pause(7) }
            Text(state.t("supportPauseNote")).font(.footnote).foregroundStyle(.secondary)
            Button(state.t("supportShowGuide")) { var value = state.growth; value.introHidden = false; _ = state.saveGrowth(value) }
        }
    }
}
struct RepeatMealView: View {
    @EnvironmentObject var state: AppState
    @State private var recipeID = ""
    @State private var grams = 300.0
    @State private var slot = 0
    @State private var confirming = false
    @State private var saved = false
    private var recipe: Recipe? { Recipe.all.first { $0.id == recipeID } }
    private var yesterday: [MealRecord] {
        guard let date = Calendar.current.date(byAdding:.day,value:-1,to:Date()) else { return [] }
        return state.mealRecords.filter { $0.valid && Calendar.current.isDate($0.date,inSameDayAs:date) }.sorted { $0.slot < $1.slot }
    }
    private func select(_ id: String,calories: Double? = nil) {
        guard let value = Recipe.all.first(where:{ $0.id == id }) else { return }
        recipeID = id
        let base = value.ingredients.reduce(0) { $0+$1.grams }
        grams = min(5000,max(1,base * (calories.map { $0/value.nutrition.calories } ?? 1)))
        saved = false
    }
    var body: some View {
        Form {
            Section(state.t("supportYesterday")) {
                if yesterday.isEmpty { Text(state.t("supportNoYesterday")) }
                ForEach(yesterday) { record in
                    Button(state.t(record.recipeID)+" · "+record.calories.rounded().formatted()+" kcal") { select(record.recipeID,calories:record.calories); slot = record.slot }
                }
            }
            Section(state.t("favorites")) {
                ForEach(Recipe.all.filter { state.favoriteRecipes.contains($0.id) }) { value in Button(state.t(value.id)) { select(value.id) } }
            }
            Section(state.t("recipes")) {
                Picker(state.t("recipes"),selection:Binding(get:{ recipeID },set:{ select($0) })) {
                    Text(state.t("supportChoose")).tag("")
                    ForEach(Recipe.all) { Text(state.t($0.id)).tag($0.id) }
                }
            }
            if let recipe {
                let base = recipe.ingredients.reduce(0) { $0+$1.grams }
                let ratio = grams/base
                Section(state.t("supportPortion")) {
                    RecipePhoto(recipeID:recipe.id).frame(height:160).clipped()
                    TextField("g",value:$grams,format:.number).keyboardType(.decimalPad)
                    Picker(state.t("supportSlot"),selection:$slot) { ForEach(0..<4,id:\.self) { Text(state.t("supportSlot")+" \($0+1)").tag($0) } }
                    Text((recipe.nutrition.calories*ratio).rounded().formatted()+" kcal")
                    MacroView(protein:recipe.nutrition.protein*ratio,carbs:recipe.nutrition.carbs*ratio,fat:recipe.nutrition.fat*ratio)
                    ForEach(recipe.ingredients,id:\.foodID) { ingredient in Text(state.t(ingredient.foodID)+": "+(ingredient.grams*ratio).rounded().formatted()+" g") }
                    Toggle(state.t("supportOften"),isOn:Binding(get:{ state.favoriteRecipes.contains(recipe.id) },set:{ if $0 { state.favoriteRecipes.insert(recipe.id) } else { state.favoriteRecipes.remove(recipe.id) } }))
                    Text(state.t("supportMealReview")).font(.footnote)
                    if EntryReview.meal(grams:grams,calories:recipe.nutrition.calories*ratio) { Text(state.t("supportCheckNote")).foregroundStyle(.orange) }
                    Button(state.t("logMeal")) { confirming = true }.disabled(!grams.isFinite || grams <= 0 || grams > 5000 || recipe.nutrition.calories*ratio > 10000)
                    if saved { Label(state.t("mealLogged"),systemImage:"checkmark.circle.fill") }
                }
            }
        }.navigationTitle(state.t("supportRepeat"))
            .onChange(of:grams) { _, _ in saved = false }
            .onChange(of:slot) { _, _ in saved = false }
            .confirmationDialog(state.t("supportMealConfirm"),isPresented:$confirming,titleVisibility:.visible) {
                Button(state.t("supportConfirm")) { if let recipe { saved = state.logRepeatedMeal(recipe:recipe,grams:grams,slot:slot) } }
                Button(state.t("cancel"),role:.cancel) { }
            }
    }
}
struct WeightContext: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        DisclosureGroup(state.t("supportWeightTitle")) {
            VStack(alignment:.leading,spacing:10) {
                Text(state.t("supportWeightNote"))
                let records = state.bodyRecords.filter { $0.valid && $0.date <= Date() }.sorted { $0.date < $1.date }
                if let first = records.first,let last = records.last,Calendar.current.dateComponents([.day],from:first.date,to:last.date).day ?? 0 >= 14 {
                    Text(state.t("supportWeightSpan")+" "+first.date.formatted(date:.abbreviated,time:.omitted)+" – "+last.date.formatted(date:.abbreviated,time:.omitted))
                    Text(state.t("supportWeightDifference")+": "+(last.weight-first.weight).formatted()+" kg")
                } else { Text(state.t("supportWeightNeed")) }
            }.font(.footnote).padding(.vertical,8)
        }
    }
}

struct PlusAccess<Content: View>: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var membership: Membership
    let feature: String
    @ViewBuilder let content: () -> Content
    var body: some View {
        Group {
            if membership.entitled { content() }
            else {
                ScrollView {
                    VStack(alignment:.leading,spacing:20) {
                        Image(systemName:"lock.circle.fill").font(.system(size:48)).foregroundStyle(.orange).accessibilityHidden(true)
                        Text(state.t(feature)).font(.title2.bold())
                        Text(state.t("plusLocked"))
                        NavigationLink(state.t("premium")) { PlusView() }.buttonStyle(.borderedProminent)
                        Text(state.t("plusSavedRoutines")).font(.footnote).foregroundStyle(.secondary)
                    }.padding(24)
                }
            }
        }.task { await membership.refresh() }
    }
}

extension AppState {
    func activityMilestones(now: Date = Date()) -> ActivityMilestones {
        ActivityMilestones(workouts:workouts,quick:quickSessions,meals:mealRecords,products:features.productRecords,outside:dailySupport.outside,water:waterEntries,routes:personalTools.routes,now:now)
    }
}
struct ActivityMemberBadge: View {
    @AppStorage("pop.badge-preview") private var previewRequested = true
    @EnvironmentObject var state: AppState
    @State private var showingBadges = false
    var body: some View {
        Group {
            if let level = BadgePreviewMode.enabled(previewRequested) ? 100 : state.activityMilestones().highest {
                Button { showingBadges = true } label: {
                    ActivityMedal(level:level).frame(minWidth:44,minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(state.t("activityBadge\(level)"))
                    .accessibilityHint(state.t("activityBadgeOpen"))
            }
        }
        .navigationDestination(isPresented:$showingBadges) { AchievementsView() }
    }
}
struct ActivityMedal: View {
    let level: Int
    var earned = true
    var body: some View {
        Image(systemName:level == 100 ? "rosette" : level == 30 ? "seal.fill" : "medal.fill")
            .font(.system(size:14,weight:.semibold))
            .foregroundStyle(earned ? Color.orange : Color.secondary)
            .frame(width:30,height:30)
            .background(earned ? Color.orange.opacity(0.14) : Color.secondary.opacity(0.08),in:Circle())
            .overlay(Circle().stroke(earned ? Color.orange.opacity(0.3) : .clear,lineWidth:0.5))
            .accessibilityHidden(true)
    }
}
struct ActivityMilestoneSection: View {
    @AppStorage("pop.badge-preview") private var previewRequested = true
    private var preview: Bool { BadgePreviewMode.enabled(previewRequested) }
    @EnvironmentObject var state: AppState
    var body: some View {
        Group {
            let milestones = state.activityMilestones(now:Date())
            VStack(alignment:.leading,spacing:14) {
                Text(state.t("activityBadgeTitle")).font(.headline)
                Text(state.t("activityBadgeDays").replacingOccurrences(of:"{count}",with:milestones.recordedDays.formatted())).font(.subheadline)
                ForEach(ActivityMilestones.thresholds,id:\.self) { level in
                    HStack(spacing:12) {
                        ActivityMedal(level:level,earned:preview || milestones.recordedDays >= level)
                        VStack(alignment:.leading,spacing:4) {
                            Text(state.t("activityBadge\(level)")).font(.subheadline.weight(.semibold))
                            Text(state.t(preview ? "badgePreviewStatus" : milestones.recordedDays >= level ? "badgeEarned":"badgeNotYet")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength:8)
                        Text("\(min(milestones.recordedDays,level))/\(level)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }.accessibilityElement(children:.combine)
                }
                if preview { Text(state.t("badgePreviewNote")).font(.footnote).foregroundStyle(.orange) }
                Text(state.t("activityBadgeNote")).font(.footnote).foregroundStyle(.secondary)
            }.padding(.vertical,8)
        }
    }
}

// Presentation-only test mode; never grants subscription access or activity credit.
enum BadgePreviewMode {
    static func enabled(_ requested: Bool) -> Bool {
        #if DEBUG
        return requested
        #else
        return false
        #endif
    }
}
