import SwiftUI
import EventKit
import EventKitUI
import UserNotifications

struct MovementSwapView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let sourceID: String
    var day: Int? = nil
    var body: some View {
        List {
            Text(state.t("swapMovementNote")).font(.footnote)
            if let profile = state.profile,let source = Exercise.all.first(where:{ $0.id == sourceID }) {
                let excluded = state.replacementExclusions(source:sourceID,day:day,profile:profile)
                Button(state.t("movementOriginal") + " · " + state.t(source.id)) { if state.replaceExercise(source:sourceID,target:source.id,day:day) { dismiss() } }
                let alternatives = source.replacements(profile:profile,excluding:excluded)
                if alternatives.isEmpty { Text(state.t("noMovementAlternative")).foregroundStyle(.secondary) }
                ForEach(alternatives) { exercise in
                    Button { if state.replaceExercise(source:sourceID,target:exercise.id,day:day) { dismiss() } } label: {
                        HStack(spacing:12) {
                            Image("exercise_"+exercise.id).resizable().scaledToFill().frame(width:64,height:64).clipped().clipShape(RoundedRectangle(cornerRadius:12))
                            VStack(alignment:.leading) { Text(state.t(exercise.id)); Text(state.t(exercise.equipment.rawValue)).font(.caption).foregroundStyle(.secondary) }
                        }
                    }.buttonStyle(.plain)
                }
            }
        }.navigationTitle(state.t("swapMovement"))
    }
}
struct WorkoutCalendarView: View {
    @EnvironmentObject var state: AppState
    @State private var event: CalendarEventDraft?
    var body: some View {
        Form {
            Section { Text(state.t("scheduleNote")).font(.footnote) }
            if let profile = state.profile {
                let items = state.appointments(profile)
                ForEach(items) { item in
                    Section(state.t("training") + " \(item.sourceDay+1)") {
                        Picker(state.t("day"),selection:Binding(get:{ item.weekday },set:{ day in var edit = item; edit.weekday = day; _ = state.setAppointment(edit) })) {
                            ForEach(0..<7,id:\.self) { day in
                                if day == item.weekday || !items.contains(where:{ $0.weekday == day }) { Text(dayName(day)).tag(day) }
                            }
                        }
                        DatePicker(state.t("scheduleTime"),selection:Binding(get:{ item.date(week:week) ?? Date() },set:{ date in var edit = item; let parts = Calendar.current.dateComponents([.hour,.minute],from:date); edit.hour = parts.hour ?? 18; edit.minute = parts.minute ?? 0; _ = state.setAppointment(edit) }),displayedComponents:.hourAndMinute)
                        Text(state.trainingPlan(profile,day:item.weekday).map { state.t($0.id) }.joined(separator:" · ")).font(.caption)
                        Button(state.t("addCalendar")) {
                            guard let date = item.date(week:week) else { return }
                            event = CalendarEventDraft(start:date,title:"PushOrPull · " + state.t("training"),notes:state.trainingPlan(profile,day:item.weekday).map { state.t($0.id) }.joined(separator:"\n"))
                        }
                    }
                }
            }
            Section {
                Toggle(state.t("scheduleAlerts"),isOn:Binding(get:{ state.features.scheduleReminders ?? false },set:{ value in
                    Task { if value { let allowed = await RestNotifier.shared.authorize(); if !allowed { state.message = state.t("notificationDenied"); return } }; state.features.scheduleReminders = value; await WorkoutScheduleNotifier.shared.update(state) }
                }))
                Text(state.t("calendarNote")).font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle(state.t("workoutCalendar"))
            .sheet(item:$event) { draft in CalendarEventEditor(draft:draft) }
    }
    private var week: Date { Calendar.current.dateInterval(of:.weekOfYear,for:Date())!.start }
    private func dayName(_ day: Int) -> String {
        let date = Calendar.current.date(byAdding:.day,value:day,to:week)!
        let formatter = DateFormatter(); formatter.locale = Locale(identifier:state.resolvedLanguage); formatter.dateFormat = "EEEE"; return formatter.string(from:date)
    }
}
struct CalendarEventDraft: Identifiable { var id = UUID(); let start: Date; let title: String; let notes: String }
struct CalendarEventEditor: UIViewControllerRepresentable {
    let draft: CalendarEventDraft
    @Environment(\.dismiss) private var dismiss
    func makeCoordinator() -> Coordinator { Coordinator { dismiss() } }
    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController(),store = EKEventStore()
        controller.eventStore = store; controller.editViewDelegate = context.coordinator
        let event = EKEvent(eventStore:store); event.title = draft.title; event.notes = draft.notes; event.startDate = draft.start; event.endDate = draft.start.addingTimeInterval(3600)
        controller.event = event; return controller
    }
    func updateUIViewController(_ controller: EKEventEditViewController,context: Context) { }
    final class Coordinator: NSObject,EKEventEditViewDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func eventEditViewController(_ controller: EKEventEditViewController,didCompleteWith action: EKEventEditViewAction) { done() }
    }
}
@MainActor final class WorkoutScheduleNotifier {
    static let shared = WorkoutScheduleNotifier()
    private let center = UNUserNotificationCenter.current()
    private var updating = false,again = false
    func update(_ state: AppState) async {
        if updating { again = true; return }; updating = true
        repeat {
            again = false
            let ids = (0..<7).map { "pop.schedule.\($0)" }
            center.removePendingNotificationRequests(withIdentifiers:ids); center.removeDeliveredNotifications(withIdentifiers:ids)
            if state.features.scheduleReminders == true,let profile = state.profile {
                let settings = await center.notificationSettings()
                if [.authorized,.provisional].contains(settings.authorizationStatus) {
                    let now = Date(),week = Calendar.current.dateInterval(of:.weekOfYear,for:now)!.start
                    for appointment in state.appointments(profile) {
                        guard !again,let date = appointment.date(week:week),date > now,EntryReview.notificationAllowed(at:date,pauseUntil:state.growth.reminderPauseUntil),!state.completions.contains(state.completionKey(appointment.weekday)) else { continue }
                        let content = UNMutableNotificationContent(); content.title = "PushOrPull"; content.body = state.t("scheduleReminderBody"); content.sound = .default
                        let parts = Calendar.current.dateComponents([.year,.month,.day,.hour,.minute,.second],from:date)
                        try? await center.add(UNNotificationRequest(identifier:"pop.schedule.\(appointment.sourceDay)",content:content,trigger:UNCalendarNotificationTrigger(dateMatching:parts,repeats:false)))
                    }
                }
            }
        } while again
        updating = false
    }
}
struct BatchCalculatorView: View {
    @EnvironmentObject var state: AppState
    @State private var name = ""
    @State private var ingredients: [Portion]
    @State private var foodID = Food.all[0].id
    @State private var amount = 100.0
    @State private var cooked = 0.0
    @State private var serving = 0.0
    private let recipeID: String?
    init(recipe: Recipe? = nil,scale: Double = 1) {
        recipeID = recipe?.id
        _ingredients = State(initialValue:recipe?.ingredients.map { Portion(foodID:$0.foodID,grams:$0.grams*scale) } ?? [])
    }
    private var dish: BatchDish { BatchDish(name:name,ingredients:ingredients,cookedGrams:cooked,servingGrams:serving) }
    var body: some View {
        Form {
            Section { Text(state.t("batchNote")).font(.footnote); TextField(state.t("dishName"),text:$name).onChange(of:name) { _,value in if value.count > 120 { name = String(value.prefix(120)) } } }
            Section(state.t("ingredients")) {
                Picker(state.t("ingredients"),selection:$foodID) { ForEach(Food.all) { Text(state.t($0.id)).tag($0.id) } }
                LabeledContent(state.t("grams")) { TextField("g",value:$amount,format:.number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                Button(state.t("addIngredient")) { ingredients.append(Portion(foodID:foodID,grams:amount)) }.disabled(!amount.isFinite || amount <= 0 || amount > 20000 || ingredients.count >= 50)
                ForEach(ingredients) { portion in HStack { Text(state.t(portion.foodID)); Spacer(); Text("\(portion.grams.formatted()) g") } }.onDelete { ingredients.remove(atOffsets:$0) }
            }
            Section {
                LabeledContent(state.t("cookedWeight")) { TextField("g",value:$cooked,format:.number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                LabeledContent(state.t("servingWeight")) { TextField("g",value:$serving,format:.number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                if dish.valid {
                    Text("\(Int(dish.servingNutrition.calories)) kcal").font(.title2.bold())
                    MacroView(protein:dish.servingNutrition.protein,carbs:dish.servingNutrition.carbs,fat:dish.servingNutrition.fat)
                }
                Button(state.t("saveCalculation")) { state.features.dishes.insert(dish,at:0) }.disabled(!dish.valid || state.features.dishes.count >= 500)
            }
            if !state.features.dishes.isEmpty {
                Section(state.t("savedCalculations")) {
                    ForEach(state.features.dishes) { dish in VStack(alignment:.leading) { Text(dish.name); Text("\(dish.servingGrams.formatted()) g · \(Int(dish.servingNutrition.calories)) kcal").font(.caption); MacroView(protein:dish.servingNutrition.protein,carbs:dish.servingNutrition.carbs,fat:dish.servingNutrition.fat) } }.onDelete { state.features.dishes.remove(atOffsets:$0) }
                }
            }
        }.navigationTitle(state.t("batchCalculator")).task { if let recipeID,name.isEmpty { name = state.t(recipeID) } }
    }
}
struct FlexibleGoalsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        Form {
            Section { Text(state.t("flexibleGoalNote")).font(.footnote) }
            Section {
                Stepper("\(state.t("goalWorkoutDays")): \(state.features.goals.workoutDays)",value:$state.features.goals.workoutDays,in:1...6)
                Stepper("\(state.t("goalWaterDays")): \(state.features.goals.waterDays)",value:$state.features.goals.waterDays,in:1...7)
                Stepper("\(state.t("goalMealDays")): \(state.features.goals.mealDays)",value:$state.features.goals.mealDays,in:1...7)
            }
            let progress = GoalProgress.count(goals:state.features.goals,completions:state.completions,workouts:state.workouts,quick:state.quickSessions,water:state.waterEntries,waterGoal:state.waterGoal,meals:state.mealRecords,products:state.features.productRecords)
            Section(state.t("week")) {
                goal(state.t("goalWorkoutDays"),count:progress.workouts,target:state.features.goals.workoutDays)
                goal(state.t("goalWaterDays"),count:progress.water,target:state.features.goals.waterDays)
                goal(state.t("goalMealDays"),count:progress.meals,target:state.features.goals.mealDays)
                Text(state.t("goalEncouragement")).font(.footnote)
            }
        }.navigationTitle(state.t("flexibleGoals"))
    }
    private func goal(_ title: String,count: Int,target: Int) -> some View { VStack(alignment:.leading) { Text(title + " · \(count)/\(target)"); ProgressView(value:Double(min(count,target)),total:Double(target)).tint(.orange) } }
}
