import SwiftUI
import HealthKit
import CoreMotion
import StoreKit
import UserNotifications

@MainActor final class AppState: ObservableObject {
    @Published var features = FeatureData() { didSet { save() } }
    var onSaved: (() -> Void)?
    @Published var ingredientSwaps: [String:[String:String]] = [:] { didSet { purchasedFoods = []; save() } }
    @Published var restAlerts = false { didSet { save() } }
    @Published var watchSharingEnabled = true { didSet { if oldValue != watchSharingEnabled { watchEpoch = UUID(); watchReceipts = [:] }; save() } }
    var watchEpoch = UUID()
    var watchReceipts: [String:Date] = [:]
    @Published var favoriteRecipes: Set<String> = [] { didSet { save() } }
    @Published var mealPrepSettings = MealPrepSettings() { didSet { save() } }
    @Published var widgetSharingEnabled = true { didSet { save() } }
    @Published var widgetRoute: WidgetRoute?
    let widgetPublishingAllowed: Bool
    @Published var waterEntries: [WaterEntry] = [] { didSet { save() } }
    @Published var waterGoal = 2000 { didSet { save() } }
    @Published var waterReminderEnabled = false { didSet { save() } }
    @Published var waterReminderHour = 14 { didSet { save() } }
    @Published var recoveryEntries: [RecoveryEntry] = [] { didSet { save() } }
    @Published var mealRecords: [MealRecord] = [] { didSet { save() } }
    @Published var quickSessions: [QuickSession] = [] { didSet { save() } }
    @Published var quickDraft: QuickSession? { didSet { save() } }
    private var shoppingWeek = ""
    @Published var mealSwaps: [String:String] = [:] { didSet { purchasedFoods = []; save() } }
    @Published var purchasedFoods: Set<String> = [] { didSet { save() } }
    @Published var pantryFoods: Set<String> = [] { didSet { save() } }
    @Published var shoppingCountry = Locale.current.region?.identifier ?? "US" { didSet { save() } }
    @Published var foodPrices: [String:Double] = [:] { didSet { save() } }
    @Published var bodyRecords: [BodyRecord] = [] { didSet { save() } }
    @Published var workouts: [GuidedWorkout] = [] { didSet { save() } }
    @Published var workoutDraft: GuidedWorkout? { didSet { save() } }
    @Published var profile: Profile? { didSet { purchasedFoods = []; save() } }
    @Published var completions: Set<String> = []
    @Published var liftLogs: [LiftSession] = [] { didSet { save() } }
    @Published var language = "auto" { didSet { save() } }
    @Published var theme = "system" { didSet { save() } }
    @Published var introSeen = false { didSet { save() } }
    @Published var reminderEnabled = false { didSet { save() } }
    @Published var checkInEnabled = false { didSet { save() } }
    @Published var reminderHour = 18 { didSet { save() } }
    @Published var checkInHour = 20 { didSet { save() } }
    @Published var message = ""
    private let translations: [String: [String: String]]
    private var ready = false
    private(set) var lastSaveSucceeded = true
    private struct Saved: Codable {
        var features: FeatureData? = nil
        var ingredientSwaps: [String:[String:String]]? = nil
        var restAlerts: Bool? = nil
        var watchSharingEnabled: Bool? = nil
        var watchEpoch: UUID? = nil
        var watchReceipts: [String:Date]? = nil
        var favoriteRecipes: Set<String>? = nil
        var mealPrepSettings: MealPrepSettings? = nil
        var widgetSharingEnabled: Bool? = nil
        var waterEntries: [WaterEntry]? = nil
        var waterGoal: Int? = nil
        var waterReminderEnabled: Bool? = nil
        var waterReminderHour: Int? = nil
        var recoveryEntries: [RecoveryEntry]? = nil
        var mealRecords: [MealRecord]? = nil
        var quickSessions: [QuickSession]? = nil
        var quickDraft: QuickSession? = nil
        var shoppingWeek: String? = nil
        var mealSwaps: [String:String]? = nil
        var purchasedFoods: Set<String>? = nil
        var pantryFoods: Set<String>? = nil
        var shoppingCountry: String? = nil
        var foodPrices: [String:Double]? = nil
        var bodyRecords: [BodyRecord]? = nil
        var workouts: [GuidedWorkout]? = nil
        var workoutDraft: GuidedWorkout? = nil
        var reminderEnabled: Bool? = nil
        var checkInEnabled: Bool? = nil
        var reminderHour: Int? = nil
        var checkInHour: Int? = nil
        var liftLogs: [LiftSession]? = nil
        var profile: Profile?
        var completions: Set<String>
        var language: String
        var theme: String
        var introSeen: Bool
    }
    private let fileURL: URL
    init(storageURL: URL? = nil, translationsURL: URL? = nil) {
        widgetPublishingAllowed = storageURL == nil
        fileURL = storageURL ?? FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("PushOrPull/state.json")
        let resource = translationsURL ?? Bundle.main.url(forResource:"Translations",withExtension:"json")
        if let resource, let data = try? Data(contentsOf:resource) {
            translations = (try? JSONDecoder().decode([String:[String:String]].self,from:data)) ?? [:]
        } else { translations = [:] }
        if let data = try? Data(contentsOf:fileURL), let saved = try? JSONDecoder().decode(Saved.self,from:data) {
            apply(saved)
        }
        ready = true
        refreshShoppingWeek()
    }

    private func apply(_ saved: Saved) {
        features = saved.features.flatMap { $0.valid ? $0:nil } ?? FeatureData()
        ingredientSwaps = saved.ingredientSwaps.flatMap { IngredientOptions.valid($0) ? $0:nil } ?? [:]
        restAlerts = saved.restAlerts ?? false
        watchSharingEnabled = saved.watchSharingEnabled ?? true
        watchEpoch = saved.watchEpoch ?? UUID()
        watchReceipts = (saved.watchReceipts ?? [:]).filter { Date().timeIntervalSince($0.value) < 7*86400 }
            favoriteRecipes = Set((saved.favoriteRecipes ?? []).filter { id in Recipe.all.contains { $0.id == id } })
            mealPrepSettings = saved.mealPrepSettings.flatMap { $0.valid ? $0:nil } ?? MealPrepSettings()
            widgetSharingEnabled = saved.widgetSharingEnabled ?? true
            waterEntries = (saved.waterEntries ?? []).filter { $0.valid && $0.date <= Date() }
            waterGoal = min(6000,max(500,saved.waterGoal ?? 2000))
            waterReminderEnabled = saved.waterReminderEnabled ?? false
            waterReminderHour = min(21,max(8,saved.waterReminderHour ?? 14))
            recoveryEntries = (saved.recoveryEntries ?? []).filter { $0.valid && $0.date <= Date() }
            mealRecords = (saved.mealRecords ?? []).filter { $0.valid && $0.date <= Date() }
            quickSessions = (saved.quickSessions ?? []).filter { $0.valid && $0.finished != nil }
            quickDraft = saved.quickDraft.flatMap { $0.valid && $0.finished == nil ? $0:nil }
            if var draft = quickDraft { draft.pause(at:Date()); quickDraft = draft }
            mealSwaps = saved.mealSwaps ?? [:]
            shoppingWeek = saved.shoppingWeek ?? ""
            pantryFoods = saved.pantryFoods ?? []
            shoppingCountry = saved.shoppingCountry.flatMap { Locale.Region.isoRegions.map(\.identifier).contains($0) ? $0 : nil } ?? shoppingCountry
            foodPrices = (saved.foodPrices ?? [:]).filter { $0.value.isFinite && $0.value >= 0 && $0.value <= 1_000_000 }
            bodyRecords = (saved.bodyRecords ?? []).filter(\.valid)
            workouts = (saved.workouts ?? []).filter { $0.valid && $0.finished != nil }
            workoutDraft = saved.workoutDraft.flatMap { $0.valid && $0.finished == nil ? $0 : nil }
            reminderEnabled = saved.reminderEnabled ?? false; checkInEnabled = saved.checkInEnabled ?? false
            reminderHour = min(22,max(8,saved.reminderHour ?? 18)); checkInHour = min(22,max(8,saved.checkInHour ?? 20))
            liftLogs = (saved.liftLogs ?? []).filter(\.valid)
            profile = saved.profile.flatMap { $0.valid ? $0 : nil }; completions = saved.completions; language = saved.language; theme = saved.theme; introSeen = saved.introSeen
            purchasedFoods = saved.purchasedFoods ?? []
    }
    private var saved: Saved { Saved(features:features,ingredientSwaps:ingredientSwaps,restAlerts:restAlerts,watchSharingEnabled:watchSharingEnabled,watchEpoch:watchEpoch,watchReceipts:watchReceipts,favoriteRecipes:favoriteRecipes,mealPrepSettings:mealPrepSettings,widgetSharingEnabled:widgetSharingEnabled,waterEntries:waterEntries,waterGoal:waterGoal,waterReminderEnabled:waterReminderEnabled,waterReminderHour:waterReminderHour,recoveryEntries:recoveryEntries,mealRecords:mealRecords,quickSessions:quickSessions,quickDraft:quickDraft,shoppingWeek:shoppingWeek,mealSwaps:mealSwaps,purchasedFoods:purchasedFoods,pantryFoods:pantryFoods,shoppingCountry:shoppingCountry,foodPrices:foodPrices,bodyRecords:bodyRecords,workouts:workouts,workoutDraft:workoutDraft,reminderEnabled:reminderEnabled,checkInEnabled:checkInEnabled,reminderHour:reminderHour,checkInHour:checkInHour,liftLogs:liftLogs,profile:profile,completions:completions,language:language,theme:theme,introSeen:introSeen) }
    var resolvedLanguage: String {
        if language != "auto" { return language }
        // Respect device preferred language; use region when none of the seven languages match.
        for preferred in Locale.preferredLanguages {
            let code = String(preferred.prefix(2))
            if translations[code] != nil { return code }
        }
        let region = Locale.current.region?.identifier ?? ""
        if region == "AZ" { return "az" }
        if region == "TR" { return "tr" }
        if region == "RU" { return "ru" }
        if region == "IT" { return "it" }
        if ["ES","MX","AR","CO","CL","PE"].contains(region) { return "es" }
        if ["SA","AE","EG","IQ","JO","QA","KW","MA","DZ","TN"].contains(region) { return "ar" }
        return "en"
    }
    func t(_ key: String) -> String { translations[resolvedLanguage]?[key] ?? translations["en"]?[key] ?? key }
    var scheme: ColorScheme? { theme == "system" ? nil : theme == "dark" ? .dark : .light }
    func save() {
        guard ready else { return }
        do {
            try FileManager.default.createDirectory(at:fileURL.deletingLastPathComponent(),withIntermediateDirectories:true)
            var directory = fileURL.deletingLastPathComponent()
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            let data = try JSONEncoder().encode(saved)
            try data.write(to:fileURL,options:[.atomic,.completeFileProtection])
            lastSaveSucceeded = true
            syncWidget(); onSaved?()
        } catch { lastSaveSucceeded = false; message = t("unavailable") }
    }
    func rollbackWatch(receipts: [String:Date],water: [WaterEntry],lifts: [LiftSession]) {
        ready = false; watchReceipts = receipts; waterEntries = water; liftLogs = lifts; ready = true
    }
    func adapted(_ recipe: Recipe) -> Recipe { recipe.adapted(ingredientSwaps[recipe.id] ?? [:]) }
    func appointments(_ profile: Profile,now: Date = Date(),calendar: Calendar = .current) -> [WorkoutAppointment] {
        let original = Exercise.trainingDays(profile)
        let start = calendar.dateInterval(of:.weekOfYear,for:now)?.start ?? calendar.startOfDay(for:now)
        if let week = features.week, week.valid,week.start == start,Set(week.appointments.map(\.sourceDay)) == Set(original) { return week.appointments.sorted { $0.weekday < $1.weekday } }
        return original.map { WorkoutAppointment(sourceDay:$0,weekday:$0) }
    }
    func trainingDays(_ profile: Profile,now: Date = Date(),calendar: Calendar = .current) -> [Int] { appointments(profile,now:now,calendar:calendar).map(\.weekday) }
    func basePlan(_ profile: Profile,day: Int,now: Date = Date(),calendar: Calendar = .current) -> [Exercise] {
        let source = appointments(profile,now:now,calendar:calendar).first { $0.weekday == day }?.sourceDay ?? day
        return Exercise.plan(profile,day:source)
    }
    func trainingPlan(_ profile: Profile,day: Int,now: Date = Date(),calendar: Calendar = .current) -> [Exercise] {
        let base = basePlan(profile,day:day,now:now,calendar:calendar),ids = Set(base.map(\.id))
        var used: Set<String> = []
        return base.map { original in
            if let id = features.exerciseSwaps[original.id],!ids.contains(id),!used.contains(id),let candidate = original.replacements(profile:profile).first(where:{ $0.id == id }) {
                used.insert(id); return candidate
            }
            used.insert(original.id); return original
        }
    }
    func makeWorkout(_ profile: Profile,day: Int,applyFeedback: Bool = true) -> GuidedWorkout {
        let base = basePlan(profile,day:day)
        var result = GuidedWorkout(profile:profile,day:day,logs:liftLogs,exercises:trainingPlan(profile,day:day))
        for index in result.moves.indices { result.moves[index].sourceID = base[index].id }
        return applyFeedback && dailySupport.lighter(for:result,history:workouts) ? result.lighter() : result
    }
    func setAppointment(_ appointment: WorkoutAppointment) -> Bool {
        guard let profile,appointment.valid,workoutDraft == nil,quickDraft == nil else { message = t("scheduleLocked"); return false }
        var items = appointments(profile)
        guard let index = items.firstIndex(where:{ $0.sourceDay == appointment.sourceDay }),!completions.contains(completionKey(items[index].weekday)),!items.enumerated().contains(where:{ $0.offset != index && $0.element.weekday == appointment.weekday }) else { message = t("scheduleConflict"); return false }
        items[index] = appointment
        let start = Calendar.current.dateInterval(of:.weekOfYear,for:Date())!.start
        features.week = WorkoutWeek(start:start,appointments:items)
        return lastSaveSucceeded
    }
    func replacementExclusions(source: String,day: Int?,profile: Profile) -> Set<String> {
        if let draft = workoutDraft { return Set(draft.moves.filter { ($0.sourceID ?? $0.exerciseID) != source }.map(\.exerciseID)) }
        guard let day else { return [] }
        var excluded: Set<String> = []
        for (original,displayed) in zip(basePlan(profile,day:day),trainingPlan(profile,day:day)) where original.id != source {
            excluded.insert(original.id); excluded.insert(displayed.id)
        }
        return excluded
    }
    func replaceExercise(source: String,target: String,day: Int?) -> Bool {
        guard let profile,let original = Exercise.all.first(where:{ $0.id == source }), (target != source || original.available(for:profile)) else { return false }
        if target != source && !original.replacements(profile:profile).contains(where:{ $0.id == target }) { return false }
        if var draft = workoutDraft {
            guard let index = draft.moves.firstIndex(where:{ ($0.sourceID ?? $0.exerciseID) == source }),index == draft.index,!draft.moves[index].sets.contains(where: \.complete),!draft.moves.enumerated().contains(where:{ $0.offset != index && $0.element.exerciseID == target }),let exercise = Exercise.all.first(where:{ $0.id == target }) else { message = t("swapMovementLocked"); return false }
            let prior = draft.moves[index]
            let count = draft.routineID == nil && prior.supersetGroup == nil ? exercise.sets:prior.sets.count
            draft.moves[index] = GuidedMove(exerciseID:target,sets:(0..<count).map { _ in GuidedSet(kg:0,amount:exercise.guidedAmount) },sourceID:source,supersetGroup:prior.supersetGroup)
            draft.restEnd = nil; workoutDraft = draft
            if draft.routineID != nil { return lastSaveSucceeded }
        } else if replacementExclusions(source:source,day:day,profile:profile).contains(target) { message = t("swapMovementLocked"); return false }
        if target == source { features.exerciseSwaps.removeValue(forKey:source) } else { features.exerciseSwaps[source] = target }
        return lastSaveSucceeded
    }
    func cacheProduct(_ product: PackagedProduct) {
        guard product.valid else { return }
        var value = features; value.products.removeAll { $0.barcode == product.barcode }
        value.products.insert(product,at:0); value.products = Array(value.products.prefix(500)); features = value
    }
    func recordProduct(_ product: PackagedProduct,grams: Double,unit: String = "g") {
        let record = ProductRecord(unit:unit,product:product,grams:grams)
        guard record.valid,features.productRecords.count < 20000 else { message = t("unavailable"); return }
        features.productRecords.append(record)
    }
    var trainingTools: TrainingToolsData {
        get { features.trainingTools ?? TrainingToolsData() }
        set { guard newValue.valid else { message = t("toolsInvalid"); return }; features.trainingTools = newValue }
    }
    func saveRoutine(_ routine: CustomRoutine) -> Bool {
        guard routine.valid,let profile,routine.available(profile) else { message = t("toolsEquipment"); return false }
        var tools = trainingTools
        if let index = tools.routines.firstIndex(where:{ $0.id == routine.id }) { tools.routines[index] = routine }
        else { guard tools.routines.count < 50 else { message = t("toolsLimit"); return false }; tools.routines.append(routine) }
        trainingTools = tools; return lastSaveSucceeded
    }
    func startRoutine(_ routine: CustomRoutine) -> Bool {
        guard let profile,routine.available(profile) else { message = t("toolsEquipment"); return false }
        guard workoutDraft == nil,quickDraft == nil else { message = t("scheduleLocked"); return false }
        let start = Calendar.current.dateInterval(of:.weekOfYear,for:Date())!.start
        let day = Calendar.current.dateComponents([.day],from:start,to:Date()).day ?? 0
        var draft = GuidedWorkout(profile:profile,routine:routine,day:day,logs:liftLogs)
        if dailySupport.lighter(for:draft,history:workouts) { draft = draft.lighter() }
        guard draft.valid else { message = t("toolsInvalid"); return false }
        workoutDraft = draft; return lastSaveSucceeded
    }
    func toggleGuidedSet(_ number: Int) {
        guard var draft = workoutDraft,draft.toggleSet(number) else { return }; workoutDraft = draft
    }
    func configureGuidedSuperset(_ enabled: Bool) { guard var draft = workoutDraft,draft.configureSuperset(enabled) else { return }; workoutDraft = draft }
    func undoSupersetRound() { guard var draft = workoutDraft,draft.undoLatestSupersetRound() else { return }; workoutDraft = draft }
    func partnerCounts(_ challenge: PartnerChallenge,now: Date = Date()) -> SharedGoalCounts {
        var calendar = Calendar(identifier:.gregorian); calendar.timeZone = TimeZone(identifier:challenge.timeZone) ?? .current
        return GoalProgress.between(start:challenge.start,end:challenge.end,calendar:calendar,completions:completions,workouts:workouts,quick:quickSessions,water:waterEntries,waterGoal:waterGoal,meals:mealRecords,products:features.productRecords,now:now)
    }
    func createPartnerChallenge(now: Date = Date()) -> Bool {
        var tools = trainingTools
        guard tools.challenges.count < 20,!tools.displayName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { message = t("partnerNameRequired"); return false }
        let week = Calendar.current.dateInterval(of:.weekOfYear,for:now)!
        tools.challenges.insert(PartnerChallenge(start:week.start,end:week.end,timeZone:TimeZone.current.identifier,targets:features.goals),at:0)
        trainingTools = tools; return lastSaveSucceeded
    }
    func partnerEnvelope(_ challenge: PartnerChallenge,includeProgress: Bool,now: Date = Date()) throws -> GoalShareEnvelope {
        guard challenge.valid,challenge.start <= now,challenge.end > now,!trainingTools.displayName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw GoalShareFailure.expired }
        return GoalShareEnvelope(challengeID:challenge.id,participantID:challenge.ownParticipantID,displayName:trainingTools.displayName,start:challenge.start,end:challenge.end,timeZone:challenge.timeZone,targets:challenge.targets,counts:includeProgress ? partnerCounts(challenge,now:now):nil,generatedAt:now)
    }
    func acceptPartnerEnvelope(_ incoming: GoalShareEnvelope,now: Date = Date()) throws {
        let data = try JSONEncoder().encode(incoming),value = try GoalShareEnvelope.decode(data,now:now)
        var tools = trainingTools
        guard !tools.challenges.contains(where:{ $0.ownParticipantID == value.participantID }) else { throw GoalShareFailure.selfImport }
        if let index = tools.challenges.firstIndex(where:{ $0.id == value.challengeID }) {
            var challenge = tools.challenges[index]
            guard challenge.start == value.start,challenge.end == value.end,challenge.timeZone == value.timeZone,challenge.targets == value.targets,challenge.partnerID == nil || challenge.partnerID == value.participantID else { throw GoalShareFailure.conflict }
            guard challenge.partnerUpdatedAt == nil || value.generatedAt > challenge.partnerUpdatedAt! else { throw GoalShareFailure.outdated }
            challenge.partnerID = value.participantID; challenge.partnerName = value.displayName
            challenge.partnerCounts = value.counts; challenge.partnerUpdatedAt = value.generatedAt
            tools.challenges[index] = challenge
        } else {
            guard tools.challenges.count < 20 else { throw GoalShareFailure.invalid }
            tools.challenges.insert(PartnerChallenge(id:value.challengeID,start:value.start,end:value.end,timeZone:value.timeZone,targets:value.targets,partnerID:value.participantID,partnerName:value.displayName,partnerCounts:value.counts,partnerUpdatedAt:value.generatedAt),at:0)
        }
        guard tools.valid else { throw GoalShareFailure.invalid }; trainingTools = tools
        guard lastSaveSucceeded else { throw GoalShareFailure.invalid }
    }

    func toggleFavorite(_ id: String) {
        guard Recipe.all.contains(where:{ $0.id == id }) else { return }
        if favoriteRecipes.contains(id) { favoriteRecipes.remove(id) } else { favoriteRecipes.insert(id) }
    }
    @discardableResult func executeShortcut(_ action: ShortcutAction,now: Date = Date()) -> WidgetRoute? {
        guard let profile else { return nil }
        switch action {
        case .logWater:
            let previous = waterEntries
            addWater(250,now:now)
            if !lastSaveSucceeded { waterEntries = previous; message = t("saveFailed"); return nil }
            if previous == waterEntries { message = t("shortcutWaterLimit") }
            widgetRoute = .water
        case .startWorkout:
            if workoutDraft != nil { widgetRoute = .workout }
            else if quickDraft != nil { widgetRoute = .training }
            else {
                let today = (Calendar.current.component(.weekday,from:now)+5)%7
                if trainingDays(profile,now:now).contains(today) {
                    workoutDraft = makeWorkout(profile,day:today)
                    if !lastSaveSucceeded { workoutDraft = nil; message = t("saveFailed"); return nil }
                    widgetRoute = .workout
                } else { widgetRoute = .training }
            }
        }
        return widgetRoute
    }
    func guideStepComplete(_ step: Int,now: Date = Date()) -> Bool {
        guard let start = growth.guideStart,start <= now else { return false }
        func inside(_ date: Date) -> Bool { date >= start && date <= now }
        switch step {
        case 1,5,7: return growth.checked.contains(step)
        case 2: return waterEntries.contains { $0.valid && inside($0.date) }
        case 3: return mealRecords.contains { $0.valid && inside($0.date) } || features.productRecords.contains { $0.valid && inside($0.date) } || dailySupport.outside.contains { $0.valid && inside($0.date) }
        case 4: return workouts.contains { $0.valid && $0.allComplete && $0.finished.map(inside) == true } || quickSessions.contains { $0.valid && $0.finished.map(inside) == true && $0.elapsed(at:now) >= Double($0.minutes*60) }
        case 6: return personalTools.routes.contains { $0.valid && inside($0.date) }
        default: return false
        }
    }
    var growth: GrowthData { features.growth ?? GrowthData() }
    @discardableResult func saveGrowth(_ value: GrowthData) -> Bool {
        guard value.valid else { return false }
        let previous = features
        var updated = features; updated.growth = value; features = updated
        if !lastSaveSucceeded { features = previous; return false }; return true
    }
    func makeBudgetWorkout(_ profile: Profile,day: Int,minutes: Int) -> GuidedWorkout? {
        guard var draft = TimeBudgetPlan.make(makeWorkout(profile,day:day,applyFeedback:false),minutes:minutes) else { return nil }
        if dailySupport.lighter(for:draft,history:workouts) { draft = draft.lighter() }
        return draft
    }
    @discardableResult func startBudgetWorkout(day: Int,minutes: Int) -> Bool {
        guard let profile,workoutDraft == nil,quickDraft == nil,trainingDays(profile).contains(day),
              let draft = makeBudgetWorkout(profile,day:day,minutes:minutes) else { return false }
        workoutDraft = draft
        if !lastSaveSucceeded { workoutDraft = nil; return false }; return true
    }
    var dailySupport: DailySupportData { features.dailySupport ?? DailySupportData() }
    @discardableResult func saveDailySupport(_ value: DailySupportData) -> Bool {
        guard value.valid, value.feedback.allSatisfy({ entry in workouts.contains { $0.id == entry.workoutID && $0.finished != nil } }) else { return false }
        let previous = features
        var updated = features; updated.dailySupport = value; features = updated
        if !lastSaveSucceeded { features = previous; return false }
        return true
    }
    var personalTools: PersonalToolsData { features.personalTools ?? PersonalToolsData() }
    @discardableResult func savePersonalTools(_ tools: PersonalToolsData) -> Bool {
        guard tools.valid else { return false }
        let previous = features
        var updated = features; updated.personalTools = tools; features = updated
        if !lastSaveSucceeded { features = previous; return false }
        return true
    }
    func waterTotal(on date: Date = Date(),calendar: Calendar = .current) -> Int {
        waterEntries.filter { $0.valid && calendar.isDate($0.date,inSameDayAs:date) }.reduce(0) { $0 + $1.ml }
    }
    func addWater(_ ml: Int,now: Date = Date()) {
        let entry = WaterEntry(date:now,ml:ml)
        guard entry.valid, now <= Date(), waterTotal(on:now) + ml <= 10000 else { return }
        waterEntries.append(entry)
    }
    func recovery(on date: Date = Date(),calendar: Calendar = .current) -> RecoveryEntry? {
        recoveryEntries.filter { $0.valid && calendar.isDate($0.date,inSameDayAs:date) }.max { $0.date < $1.date }
    }
    func logRecovery(_ entry: RecoveryEntry,calendar: Calendar = .current) {
        guard entry.valid, entry.date <= Date() else { return }
        recoveryEntries.removeAll { calendar.isDate($0.date,inSameDayAs:entry.date) }
        recoveryEntries.append(entry)
    }
    func mealDate(day: Int,now: Date = Date(),calendar: Calendar = .current) -> Date? {
        guard (0..<7).contains(day), let start = calendar.dateInterval(of:.weekOfYear,for:now)?.start,
              let date = calendar.date(byAdding:.day,value:day,to:start), date <= now else { return nil }
        return date
    }
    func recordedMeal(day: Int,slot: Int) -> MealRecord? {
        guard let date = mealDate(day:day) else { return nil }
        return mealRecords.first { Calendar.current.isDate($0.date,inSameDayAs:date) && $0.slot == slot }
    }
    @discardableResult func logRepeatedMeal(recipe: Recipe,grams: Double,slot: Int,now: Date = Date()) -> Bool {
        let base = recipe.ingredients.reduce(0) { $0+$1.grams }
        guard now.timeIntervalSince1970.isFinite, now <= Date(), grams.isFinite, grams > 0, grams <= 5000, base > 0 else { return false }
        let ratio = grams/base
        let record = MealRecord(date:now,slot:slot,recipeID:recipe.id,calories:recipe.nutrition.calories*ratio,protein:recipe.nutrition.protein*ratio)
        guard record.valid else { return false }
        let old = mealRecords
        ready = false
        mealRecords.removeAll { Calendar.current.isDate($0.date,inSameDayAs:now) && $0.slot == slot }
        mealRecords.append(record)
        ready = true; save()
        if !lastSaveSucceeded { ready = false; mealRecords = old; ready = true; return false }
        return true
    }
    func toggleMeal(day: Int,slot: Int,recipe: Recipe,scale: Double) {
        guard let date = mealDate(day:day), scale.isFinite, scale > 0 else { return }
        if let existing = recordedMeal(day:day,slot:slot) { mealRecords.removeAll { $0.id == existing.id }; return }
        let record = MealRecord(date:date,slot:slot,recipeID:recipe.id,calories:recipe.nutrition.calories*scale,protein:recipe.nutrition.protein*scale)
        guard record.valid else { return }
        mealRecords.append(record)
    }
    func pauseQuick() {
        guard var draft = quickDraft else { return }
        draft.pause(at:Date()); quickDraft = draft
    }
    func finishQuick() {
        guard var draft = quickDraft, draft.valid else { return }
        draft.pause(at:Date()); guard draft.accumulated >= 1 else { return }
        draft.finished = Date(); quickSessions.append(draft); quickDraft = nil
    }
    func refreshShoppingWeek() {
        let week = completionKey(0)
        if shoppingWeek != week { shoppingWeek = week; purchasedFoods = [] }
    }
    func finish(_ profile: Profile) {
        guard profile.valid, profile.eligible else { return }
        self.profile = profile
    }
    func completionKey(_ day: Int) -> String {
        let date = Calendar.current.dateInterval(of:.weekOfYear,for:Date())?.start ?? Date()
        return "\(Int(date.timeIntervalSince1970))-\(day)"
    }
    func toggle(_ day: Int) {
        let key = completionKey(day)
        if completions.contains(key) { completions.remove(key) } else { completions.insert(key) }
        save()
    }
    func logLift(_ log: LiftSession) {
        guard log.valid, log.date <= Date(), Exercise.all.contains(where:{ $0.id == log.exerciseID && $0.weighted }) else { return }
        liftLogs.append(log)
    }
    func removeLift(_ id: UUID) { liftLogs.removeAll { $0.id == id } }
    var photoDirectory: URL { fileURL.deletingLastPathComponent().appendingPathComponent("progress-photos") }
    func photoURL(_ record: BodyRecord) -> URL? {
        guard record.valid, let name = record.photo else { return nil }
        return photoDirectory.appendingPathComponent(name)
    }
    func addBody(_ record: BodyRecord,photo: Data? = nil) {
        guard record.valid, record.date <= Date() else { return }
        if let photo, let url = photoURL(record) {
            do {
                try FileManager.default.createDirectory(at:photoDirectory,withIntermediateDirectories:true)
                try photo.write(to:url,options:[.atomic,.completeFileProtection])
            } catch { message = t("unavailable"); return }
        }
        bodyRecords.append(record)
    }
    func removeBody(_ id: UUID) {
        if let record = bodyRecords.first(where:{ $0.id == id }),let url = photoURL(record) { try? FileManager.default.removeItem(at:url) }
        bodyRecords.removeAll { $0.id == id }
    }
    @discardableResult func finishWorkout() -> Bool {
        guard var draft = workoutDraft,draft.valid,draft.completedSets > 0 else { return false }
        let originalDraft = workoutDraft,originalLogs = liftLogs,originalWorkouts = workouts,originalCompletions = completions
        ready = false
        draft.finished = Date(); draft.restEnd = nil
        for move in draft.moves {
            guard let exercise = Exercise.all.first(where:{ $0.id == move.exerciseID }),exercise.weighted else { continue }
            let sets = move.sets.filter(\.complete).map { LiftSet(kg:$0.kg,repetitions:$0.amount,reserve:$0.reserve) }
            if !sets.isEmpty { logLift(LiftSession(exerciseID:move.exerciseID,date:draft.finished!,sets:sets,goodTechnique:move.goodTechnique,pain:move.pain)) }
        }
        workouts.append(draft)
        if draft.routineID == nil && draft.budgetMinutes == nil && draft.allComplete && Calendar.current.dateInterval(of:.weekOfYear,for:draft.started)?.start == Calendar.current.dateInterval(of:.weekOfYear,for:Date())?.start { completions.insert(completionKey(draft.day)) }
        workoutDraft = nil; ready = true; save()
        guard !lastSaveSucceeded else { return true }
        ready = false; workoutDraft = originalDraft; liftLogs = originalLogs; workouts = originalWorkouts; completions = originalCompletions; ready = true
        return false
    }
    func exportBackup(password: String) async throws -> Data {
        let stateData = try JSONEncoder().encode(saved)
        let photoURLs = bodyRecords.compactMap { record -> (String,URL)? in guard let name = record.photo,let url = photoURL(record) else { return nil }; return (name,url) }
        return try await Task.detached(priority:.userInitiated) {
            var photos: [String:Data] = [:]
            var size = stateData.count
            for (name,url) in photoURLs {
                let photo = try BackupCodec.read(url); size += photo.count
                guard photo.count <= 4_000_000,size <= 35_000_000 else { throw BackupFailure.tooLarge }
                photos[name] = photo
            }
            return try BackupCodec.encrypt(BackupArchive(version:1,createdAt:Date(),state:stateData,photos:photos),password:password)
        }.value
    }
    func reviewBackup(_ archive: BackupArchive) throws -> BackupCandidate {
        let value = try JSONDecoder().decode(Saved.self,from:archive.state)
        guard value.features?.valid ?? true, value.profile == nil || value.profile?.valid == true,
              ["auto","en","tr","ru","ar","es","it","az"].contains(value.language),["system","light","dark"].contains(value.theme),
              IngredientOptions.valid(value.ingredientSwaps ?? [:]),
              (value.bodyRecords ?? []).count <= 10000,(value.bodyRecords ?? []).allSatisfy({ $0.valid && $0.date <= Date() }),
              (value.liftLogs ?? []).count <= 100000,(value.liftLogs ?? []).allSatisfy({ log in log.valid && log.date <= Date() && Exercise.all.contains { exercise in exercise.id == log.exerciseID && exercise.weighted } }),
              (value.workouts ?? []).allSatisfy(\.valid),value.workoutDraft?.valid ?? true,
              (value.waterEntries ?? []).allSatisfy({ $0.valid && $0.date <= Date() }),
              (value.recoveryEntries ?? []).allSatisfy({ $0.valid && $0.date <= Date() }),
              (value.mealRecords ?? []).allSatisfy({ $0.valid && $0.date <= Date() }),
              (value.quickSessions ?? []).allSatisfy(\.valid),value.quickDraft?.valid ?? true else { throw BackupFailure.invalid }
        let names = Set((value.bodyRecords ?? []).compactMap(\.photo))
        guard names == Set(archive.photos.keys) else { throw BackupFailure.invalid }
        return BackupCandidate(archive:archive,records:(value.features?.trainingTools?.routines.count ?? 0)+(value.features?.trainingTools?.challenges.count ?? 0)+(value.features?.productRecords.count ?? 0)+(value.features?.dishes.count ?? 0)+(value.liftLogs ?? []).count+(value.bodyRecords ?? []).count+(value.waterEntries ?? []).count+(value.workouts ?? []).count+(value.mealRecords ?? []).count+(value.recoveryEntries ?? []).count+(value.quickSessions ?? []).count,favorites:(value.favoriteRecipes ?? []).count)
    }
    func restoreBackup(_ candidate: BackupCandidate) async throws {
        _ = try reviewBackup(candidate.archive)
        var value = try JSONDecoder().decode(Saved.self,from:candidate.archive.state)
        // Permissions and queued Watch commands belong to this installation, never to a backup.
        value.watchEpoch = UUID(); value.watchReceipts = [:]
        value.features?.scheduleReminders = false
        value.reminderEnabled = false; value.checkInEnabled = false; value.waterReminderEnabled = false; value.restAlerts = false
        if var draft = value.quickDraft { draft.pause(at:Date()); value.quickDraft = draft }
        if var draft = value.workoutDraft { draft.restEnd = nil; value.workoutDraft = draft }
        let data = try JSONEncoder().encode(value)
        let directory = fileURL.deletingLastPathComponent(),parent = directory.deletingLastPathComponent()
        let staged = parent.appendingPathComponent("pop-restore-" + UUID().uuidString)
        let archive = candidate.archive,filename = fileURL.lastPathComponent
        try await Task.detached(priority:.userInitiated) {
            do {
                try FileManager.default.createDirectory(at:staged,withIntermediateDirectories:true)
                var url = staged; var properties = URLResourceValues(); properties.isExcludedFromBackup = true; try url.setResourceValues(properties)
                try data.write(to:staged.appendingPathComponent(filename),options:[.atomic,.completeFileProtection])
                if !archive.photos.isEmpty {
                    let photos = staged.appendingPathComponent("progress-photos")
                    try FileManager.default.createDirectory(at:photos,withIntermediateDirectories:true)
                    for (name,data) in archive.photos { try data.write(to:photos.appendingPathComponent(name),options:[.atomic,.completeFileProtection]) }
                }
            } catch { try? FileManager.default.removeItem(at:staged); throw error }
        }.value
        let previous = parent.appendingPathComponent("pop-previous-" + UUID().uuidString)
        let existed = FileManager.default.fileExists(atPath:directory.path)
        do {
            if existed { try FileManager.default.moveItem(at:directory,to:previous) }
            do { try FileManager.default.moveItem(at:staged,to:directory) }
            catch { if existed { try? FileManager.default.moveItem(at:previous,to:directory) }; throw error }
        } catch { try? FileManager.default.removeItem(at:staged); throw error }
        ready = false; apply(value); ready = true
        refreshShoppingWeek(); save()
        try? FileManager.default.removeItem(at:previous)
    }
    func deleteData() {
        ready = false
        features = FeatureData()
        restAlerts = false; watchSharingEnabled = false; watchEpoch = UUID(); watchReceipts = [:]; ingredientSwaps = [:]
        try? FileManager.default.removeItem(at:photoDirectory)
        favoriteRecipes = []; mealPrepSettings = MealPrepSettings(); widgetSharingEnabled = false; widgetRoute = nil
        waterEntries = []; waterGoal = 2000; waterReminderEnabled = false; waterReminderHour = 14
        recoveryEntries = []; mealRecords = []; quickSessions = []; quickDraft = nil
        mealSwaps = [:]; purchasedFoods = []; pantryFoods = []; foodPrices = [:]; shoppingCountry = Locale.current.region?.identifier ?? "US"
        bodyRecords = []; workouts = []; workoutDraft = nil
        reminderEnabled = false; checkInEnabled = false
        reminderHour = 18; checkInHour = 20
        liftLogs = []
        profile = nil; completions = []; introSeen = false
        language = "auto"; theme = "system"
        try? FileManager.default.removeItem(at:fileURL)
        ready = true; syncWidget(); onSaved?()
    }
}

@MainActor final class HealthService: ObservableObject {
    @Published private var stepReading: DailyStepReading?
    // One authoritative daily total. Never substitute or add a phone sensor total.
    var steps: Double? { stepReading?.count(on: Date()) }
    @Published var energy: Double?
    @Published var loading = false
    @Published var error = false
    @Published var updatedAt: Date?
    private let store = HKHealthStore()
    private var observers: [HKObserverQuery] = []
    private var connected = UserDefaults.standard.bool(forKey:"pop.healthConnected")
    private var active = false
    private var refreshing = false
    private var refreshAgain = false
    private var generation = 0
    private var day = Calendar.current.startOfDay(for:Date())
    func connect() async {
        guard HKHealthStore.isHealthDataAvailable(), !loading else { return }
        let token = generation
        loading = true; defer { loading = false }
        do {
            try await store.requestAuthorization(toShare:[],read:[HKQuantityType(.stepCount),HKQuantityType(.activeEnergyBurned)])
            guard token == generation else { return }
            connected = true; UserDefaults.standard.set(true,forKey:"pop.healthConnected")
            resume()
        } catch { if token == generation { self.error = true } }
    }
    func resume() {
        resetDayIfNeeded()
        guard connected, HKHealthStore.isHealthDataAvailable() else { return }
        active = true
        if observers.isEmpty {
            let token = generation
            for type in [HKQuantityType(.stepCount),HKQuantityType(.activeEnergyBurned)] {
                let query = HKObserverQuery(sampleType:type,predicate:nil) { [weak self] _, completion, queryError in
                    Task { @MainActor in
                        defer { completion() }
                        guard let self, self.active, self.generation == token else { return }
                        if queryError != nil { self.error = true }
                        else { await self.refresh() }
                    }
                }
                observers.append(query); store.execute(query)
            }
        }
        Task { await refresh() }
    }
    func pause() {
        active = false; generation += 1; refreshAgain = false
        observers.forEach { store.stop($0) }; observers.removeAll()
    }
    private func resetDayIfNeeded() {
        let today = Calendar.current.startOfDay(for:Date())
        if today != day { day = today; stepReading = nil; energy = nil; updatedAt = nil }
    }
    func refresh() async {
        resetDayIfNeeded()
        guard active, connected, HKHealthStore.isHealthDataAvailable() else { return }
        if refreshing { refreshAgain = true; return }
        refreshing = true
        defer { refreshing = false; if refreshAgain { refreshAgain = false; Task { await refresh() } } }
        let token = generation
        let end = Date()
        let today = Calendar.current.startOfDay(for:end)
        do {
            async let stepTotal = total(HKQuantityType(.stepCount),unit:.count(),start:today,end:end)
            async let energyTotal = total(HKQuantityType(.activeEnergyBurned),unit:.kilocalorie(),start:today,end:end)
            let values = try await (stepTotal,energyTotal)
            guard token == generation, active, connected, today == Calendar.current.startOfDay(for:Date()) else { return }
            stepReading = values.0.flatMap { DailyStepReading(total:$0,start:today,end:end) }
            energy = values.1.flatMap { $0.isFinite && $0 >= 0 && $0 < Double(Int.max) ? $0 : nil }
            updatedAt = end; error = false
        } catch { if token == generation { self.error = true } }
    }
    private func total(_ type: HKQuantityType,unit: HKUnit,start: Date,end: Date) async throws -> Double? {
        let predicate = HKQuery.predicateForSamples(withStart:start,end:end,options:[.strictStartDate,.strictEndDate])
        return try await withCheckedThrowingContinuation { continuation in
            // HealthKit merges overlapping sources; raw sample sums would double-count.
            let query = HKStatisticsQuery(quantityType:type,quantitySamplePredicate:predicate,options:.cumulativeSum) { _, result, error in
                if let error { continuation.resume(throwing:error) }
                else { continuation.resume(returning:result?.sumQuantity()?.doubleValue(for:unit)) }
            };store.execute(query)
        }
    }
    func clear() {
        UserDefaults.standard.removeObject(forKey:"pop.healthConnected")
        UserDefaults.standard.removeObject(forKey:"pop.motionConnected")
        connected = false; pause(); stepReading = nil; energy = nil; updatedAt = nil; error = false
    }
}

@MainActor final class Membership: ObservableObject {
    @Published var product: Product?
    @Published private(set) var entitled = false
    @Published var busy = false
    @Published var failed = false
    @Published private(set) var pending = false
    @Published private(set) var trialAvailable = false
    @Published private(set) var checking = false
    @Published private(set) var offerConfigured = false
    private var expiryTask: Task<Void,Never>?
    private let productID = PlusPolicy.productID
    private var listener: Task<Void,Never>?
    init() {
        listener = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await self.refresh()
                    await transaction.finish()
                }
            }
        }
    }
    deinit { listener?.cancel(); expiryTask?.cancel() }
    func load() async {
        guard !checking else { return };checking = true;failed = false;defer { checking = false }
        do {
            let candidate = try await Product.products(for:[productID]).first
            if let candidate,let info = candidate.subscription,info.subscriptionPeriod.unit == .month,info.subscriptionPeriod.value == 1 {
                product = candidate
            } else { product = nil }
            offerConfigured = product?.subscription?.introductoryOffer.map { PlusPolicy.threeMonthTrial(free:$0.paymentMode == .freeTrial,months:$0.period.unit == .month ? $0.period.value : 0,count:$0.periodCount) } ?? false
            await refresh()
        } catch { offerConfigured = false;product = nil;trialAvailable = false;failed = true;await refresh() }
    }
    func refresh() async {
        var expiresAt: Date?
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               PlusPolicy.grantsAccess(verified:true,id:transaction.productID,expiration:transaction.expirationDate,revoked:transaction.revocationDate != nil,upgraded:transaction.isUpgraded),
               let expires = transaction.expirationDate {
                expiresAt = max(expiresAt ?? expires,expires)
            }
        }
        entitled = expiresAt != nil
        if entitled { pending = false }
        expiryTask?.cancel()
        if let expiresAt {
            // Re-check at expiry even if this screen stays open without a transaction update.
            expiryTask = Task { [weak self] in
                let seconds = max(1,min(86400,expiresAt.timeIntervalSinceNow))
                try? await Task.sleep(nanoseconds:UInt64(seconds*1_000_000_000))
                guard !Task.isCancelled else { return };await self?.refresh()
            }
        }
        trialAvailable = false
        if !entitled,let info = product?.subscription,let offer = info.introductoryOffer,
           PlusPolicy.threeMonthTrial(free:offer.paymentMode == .freeTrial,months:offer.period.unit == .month ? offer.period.value : 0,count:offer.periodCount) {
            trialAvailable = await info.isEligibleForIntroOffer
        }
    }
    func purchase() async {
        guard let product, offerConfigured, !busy else { return }
        busy = true; failed = false; pending = false; defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else { failed = true; return }
                await refresh(); await transaction.finish()
            case .userCancelled: break
            case .pending: pending = true
            @unknown default: break
            }
        } catch { failed = true }
    }
    func restore() async {
        guard !busy else { return };busy = true;failed = false;defer { busy = false }
        do { try await AppStore.sync(); await refresh() } catch { failed = true }
    }
}

@MainActor final class ReminderService: ObservableObject {
    @Published var denied = false
    @Published var failed = false
    private let center = UNUserNotificationCenter.current()
    private var revision = 0
    private var updating = false
    private var updateAgain = false
    private let ids = (0..<28).map { "pop.inactive.\($0)" } + ["pop.checkin","pop.water"]
    func authorize() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options:[.alert,.sound])
            denied = !granted; return granted
        } catch { failed = true; return false }
    }
    func cancel() { center.removePendingNotificationRequests(withIdentifiers:(0..<28).map { "pop.water.\($0)" }); revision += 1; center.removePendingNotificationRequests(withIdentifiers:ids);center.removeDeliveredNotifications(withIdentifiers:ids) }
    func update(_ state: AppState) async {
        if updating { updateAgain = true; return }
        updating = true
        repeat { updateAgain = false; await makePlan(state) } while updateAgain
        updating = false
    }
    private func makePlan(_ state: AppState) async {
        cancel(); failed = false
        let token = revision
        guard state.profile != nil else { return }
        let settings = await center.notificationSettings()
        let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        denied = !allowed && (state.reminderEnabled || state.checkInEnabled || state.waterReminderEnabled)
        guard allowed, token == revision else { return }
        let now = Date(), calendar = Calendar.current
        // Only future inactive-day reminders: opening the app cancels today's reminder.
        if state.reminderEnabled {
            for offset in 1...14 {
                guard let day = calendar.date(byAdding:.day,value:offset,to:now),let date = calendar.date(bySettingHour:state.reminderHour,minute:0,second:0,of:day) else { continue }
                await schedule(id:"pop.inactive.\(offset-1)",body:state.t("reminderBody"),date:date,token:token,pauseUntil:state.growth.reminderPauseUntil)
            }
        }
        if state.waterReminderEnabled {
            for offset in 0..<14 {
                guard let day = calendar.date(byAdding:.day,value:offset,to:now), let date = calendar.date(bySettingHour:state.waterReminderHour,minute:0,second:0,of:day), date > now else { continue }
                await schedule(id:"pop.water.\(offset)",body:state.t("waterReminderBody"),date:date,token:token,pauseUntil:state.growth.reminderPauseUntil)
            }
        }
        if state.checkInEnabled,let date = calendar.date(bySettingHour:state.checkInHour,minute:0,second:0,of:now),date > now {
            await schedule(id:"pop.checkin",body:state.t("checkInBody"),date:date,token:token,pauseUntil:state.growth.reminderPauseUntil)
        }
    }
    private func schedule(id: String,body: String,date: Date,token: Int,pauseUntil: Date?) async {
        guard token == revision, EntryReview.notificationAllowed(at:date,pauseUntil:pauseUntil) else { return }
        let content = UNMutableNotificationContent();content.title = "PushOrPull";content.body = body;content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching:Calendar.current.dateComponents([.year,.month,.day,.hour,.minute],from:date),repeats:false)
        do { try await center.add(UNNotificationRequest(identifier:id,content:content,trigger:trigger)); if token != revision { center.removePendingNotificationRequests(withIdentifiers:[id]) } } catch { failed = true }
    }
}
