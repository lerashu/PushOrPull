import SwiftUI
import Charts

private struct RoutineEditorTicket: Identifiable { let id = UUID(); let routine: CustomRoutine? }
struct RoutineLibraryView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var membership: Membership
    @State private var upsell = false
    @State private var editing: RoutineEditorTicket?
    @State private var guiding = false
    var body: some View {
        List {
            Text(state.t("routineNote")).font(.footnote)
            if state.trainingTools.routines.isEmpty { Text(state.t("routineEmpty")).foregroundStyle(.secondary) }
            ForEach(state.trainingTools.routines) { routine in
                Section(routine.name) {
                    Text(routine.moves.map { state.t($0.id) }.joined(separator:" · ")).font(.caption)
                    Button(state.t("startGuidedWorkout")) { if state.startRoutine(routine) { guiding = true } }.disabled(state.workoutDraft != nil || state.quickDraft != nil)
                    HStack {
                        NavigationLink(state.t("toolsWarmup")) { PreparationFlowView(exerciseIDs:routine.moves.map(\.exerciseID),coolDown:false) }
                        NavigationLink(state.t("toolsCooldown")) { PreparationFlowView(exerciseIDs:routine.moves.map(\.exerciseID),coolDown:true) }
                    }.disabled(state.profile.map { !routine.available($0) } ?? true)
                    Button(state.t("toolsEdit")) { if membership.entitled { editing = RoutineEditorTicket(routine:routine) } else { upsell = true } }
                    Button(state.t("toolsDuplicate")) { if membership.entitled { var copy = routine; copy.id = UUID(); editing = RoutineEditorTicket(routine:copy) } else { upsell = true } }
                    Button(state.t("deleteLog"),role:.destructive) { var tools = state.trainingTools; tools.routines.removeAll { $0.id == routine.id }; state.trainingTools = tools }
                }
            }
        }.navigationTitle(state.t("routineTitle"))
            .toolbar { Button { if membership.entitled { editing = RoutineEditorTicket(routine:nil) } else { upsell = true } } label: { Image(systemName:"plus").accessibilityLabel(state.t("routineCreate")) } }
            .sheet(item:$editing) { item in NavigationStack { RoutineEditorView(routine:item.routine) }.environmentObject(state) }
            .navigationDestination(isPresented:$upsell) { PlusView() }
            .navigationDestination(isPresented:$guiding) { GuidedWorkoutView() }
    }
}
struct RoutineEditorView: View {
    let routine: CustomRoutine?
    var body: some View { PlusAccess(feature:"plusRoutines") { RoutineEditorContentView(routine:routine) } }
}
private struct RoutineEditorContentView: View {
    @EnvironmentObject var membership: Membership
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var routine: CustomRoutine
    @State private var adding = false
    @State private var editingMode: EditMode = .inactive
    init(routine: CustomRoutine?) { _routine = State(initialValue:routine ?? CustomRoutine(name:"",moves:[])) }
    private func change(_ index: Int,_ update: (inout RoutineMove) -> Void) { guard routine.moves.indices.contains(index) else { return }; update(&routine.moves[index]) }
    private func sets(_ index: Int,_ value: Int) {
        change(index) { $0.sets = value }
        if routine.moves.indices.contains(index+1),routine.moves[index].pairNext { routine.moves[index+1].sets = value }
        if index > 0,routine.moves[index-1].pairNext { routine.moves[index-1].sets = value }
    }
    var body: some View {
        Form {
            Section {
                TextField(state.t("routineName"),text:$routine.name).onChange(of:routine.name) { _,value in if value.count > 80 { routine.name = String(value.prefix(80)) } }
                Stepper(state.t("restDuration") + ": \(routine.restSeconds) s",value:$routine.restSeconds,in:15...300,step:15)
                Text(state.t("routineReorderNote")).font(.footnote)
            }
            Section(state.t("training")) {
                ForEach(Array(routine.moves.enumerated()),id:\.element.id) { item in
                    if let exercise = Exercise.all.first(where:{ $0.id == item.element.id }) {
                        let position = item.offset,move = item.element
                        VStack(alignment:.leading,spacing:8) {
                            HStack(spacing:10) { Image("exercise_"+exercise.id).resizable().scaledToFit().frame(width:64,height:56).clipShape(RoundedRectangle(cornerRadius:10)); Text(state.t(exercise.id)).font(.headline) }
                            Stepper(state.t("set") + ": \(move.sets)",value:Binding(get:{ routine.moves.indices.contains(position) ? routine.moves[position].sets:3 },set:{ sets(position,$0) }),in:1...10)
                            Stepper(state.t(exercise.timed ? "durationSeconds":"repetitions") + ": \(move.amount)",value:Binding(get:{ routine.moves.indices.contains(position) ? routine.moves[position].amount:10 },set:{ value in change(position) { $0.amount = value } }),in:1...(exercise.timed ? 7200:(exercise.weighted ? 50:200)),step:exercise.timed ? 5:1)
                            if position+1 < routine.moves.count,exercise.muscle != .cardio,Exercise.all.first(where:{ $0.id == routine.moves[position+1].id })?.muscle != .cardio {
                                Toggle(state.t("supersetPairNext"),isOn:Binding(get:{ routine.moves.indices.contains(position) && routine.moves[position].pairNext },set:{ value in
                                    change(position) { $0.pairNext = value }
                                    if value { routine.moves[position+1].sets = routine.moves[position].sets }
                                })).disabled((position > 0 && routine.moves[position-1].pairNext) || routine.moves[position+1].pairNext)
                            }
                        }.padding(.vertical,4)
                    }
                }.onDelete { offsets in routine.moves.remove(atOffsets:offsets); for i in routine.moves.indices { routine.moves[i].pairNext = false } }
                    .onMove { from,to in routine.moves.move(fromOffsets:from,toOffset:to); for i in routine.moves.indices { routine.moves[i].pairNext = false } }
                Button(state.t("routineAddMove")) { adding = true }.disabled(routine.moves.count >= 20)
            }
            Section { Text(state.t("supersetNote")).font(.footnote); Text(state.t("toolsEquipmentNote")).font(.footnote) }
            Button(state.t("toolsSave")) { if membership.entitled && state.saveRoutine(routine) { dismiss() } }.disabled(!routine.valid || !membership.entitled)
        }.environment(\.editMode,$editingMode).navigationTitle(state.t("routineTitle"))
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button(state.t("cancel")) { dismiss() } }; ToolbarItem(placement:.primaryAction) { Button(state.t(editingMode.isEditing ? "done":"toolsEdit")) { editingMode = editingMode.isEditing ? .inactive:.active } } }
            .sheet(isPresented:$adding) {
                NavigationStack {
                    List(Exercise.all.filter { exercise in state.profile.map { exercise.available(for:$0) } == true && !routine.moves.contains(where:{ $0.id == exercise.id }) }) { exercise in
                        Button { routine.moves.append(RoutineMove(exerciseID:exercise.id,sets:exercise.sets,amount:exercise.guidedAmount)); adding = false } label: { HStack(spacing:10) { Image("exercise_"+exercise.id).resizable().scaledToFit().frame(width:64,height:56); VStack(alignment:.leading) { Text(state.t(exercise.id)); Text(state.t(exercise.equipment.rawValue)).font(.caption) } } }.buttonStyle(.plain)
                    }.navigationTitle(state.t("routineAddMove")).toolbar { Button(state.t("cancel")) { adding = false } }
                }
            }
    }
}
struct PreparationFlowView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.scenePhase) private var phase
    let exerciseIDs: [String]
    let coolDown: Bool
    @State private var index = 0
    @State private var deadline: Date?
    @State private var paused: Int?
    private var steps: [PreparationStep] { Preparation.steps(exerciseIDs:exerciseIDs,coolDown:coolDown) }
    private var current: PreparationStep? { steps.indices.contains(index) ? steps[index]:nil }
    private func remaining(_ now: Date) -> Int { guard let current else { return 0 }; return deadline.map { max(0,Int(ceil($0.timeIntervalSince(now)))) } ?? paused ?? current.seconds }
    private func pause() { paused = remaining(Date()); deadline = nil }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text(state.t("preparationNote")).font(.footnote)
                if let step = current {
                    ProgressView(value:Double(index),total:Double(max(1,steps.count))).tint(.orange)
                    Text("\(index+1) / \(steps.count)").font(.caption)
                    Label(state.t(step.key),systemImage:step.symbol).font(.title2.bold())
                    if let exerciseID = step.exerciseID { ExercisePhoto(exerciseID:exerciseID) }
                    Text(state.t(step.key+"Text"))
                    TimelineView(.periodic(from:.now,by:1)) { context in Text(Duration.seconds(remaining(context.date)).formatted(.time(pattern:.minuteSecond))).font(.system(size:40,weight:.bold,design:.monospaced)).foregroundStyle(.orange) }
                    Button(state.t(deadline == nil ? "liveStart":"livePause")) { if deadline != nil { pause() } else { deadline = Date().addingTimeInterval(Double(remaining(Date()))); paused = nil } }.buttonStyle(.borderedProminent)
                    Button(state.t("next")) { index += 1; paused = nil; deadline = nil }.buttonStyle(.bordered)
                } else {
                    Label(state.t("preparationDone"),systemImage:"checkmark.circle.fill").font(.title2).foregroundStyle(.orange)
                    Button(state.t("restartTimer")) { index = 0; paused = nil; deadline = nil }
                }
                ForEach(steps) { step in HStack { Image(systemName:step.symbol).frame(width:26); Text(state.t(step.key)); Spacer(); Text("\(step.seconds) s").foregroundStyle(.secondary) } }
                Link(state.t("evidenceSource"),destination:URL(string:coolDown ? "https://www.nhs.uk/live-well/exercise/how-to-stretch-after-exercising/":"https://www.nhs.uk/live-well/exercise/how-to-warm-up-before-exercising/")!)
            }.padding(20)
        }.navigationTitle(state.t(coolDown ? "toolsCooldown":"toolsWarmup"))
            .onChange(of:phase) { _,value in if value != .active { pause() } }
            .onDisappear { pause() }
    }
}
struct EightWeekProgressView: View {
    @EnvironmentObject var state: AppState
    @State private var exerciseID = "dbBench"
    @State private var metric = "weight"
    @State private var resetting = false
    @State private var addingMeasurement = false
    private var start: Date? { state.trainingTools.progressStart }
    private var report: EightWeekReport? { start.map { EightWeekReport.build(start:$0,exerciseID:exerciseID,body:state.bodyRecords,lifts:state.liftLogs,workouts:state.workouts) } }
    var body: some View {
        Form {
            Section { Text(state.t("eightWeekNote")).font(.footnote); Button(state.t("addMeasurement")) { addingMeasurement = true } }
            if let start,let report {
                Section {
                    Text(start,style:.date)
                    Text(Calendar.current.date(byAdding:.day,value:56,to:Calendar.current.startOfDay(for:start))!,style:.date)
                    DatePicker(state.t("eightWeekStart"),selection:Binding(get:{ start },set:{ date in var tools = state.trainingTools; tools.progressStart = Calendar.current.startOfDay(for:date); state.trainingTools = tools }),in:Date(timeIntervalSince1970:86400)...Date(),displayedComponents:.date)
                    Picker(state.t("bodyMeasurements"),selection:$metric) { Text(state.t("weight")).tag("weight"); Text(state.t("waist")).tag("waist"); Text(state.t("eightWeekLoad")).tag("load"); Text(state.t("repetitions")).tag("repetitions") }
                    if metric == "load" || metric == "repetitions" { Picker(state.t("training"),selection:$exerciseID) { ForEach(Exercise.all.filter(\.weighted)) { Text(state.t($0.id)).tag($0.id) } } }
                }
                Section {
                    let values = report.weeks.filter { value($0) != nil }
                    if values.isEmpty { Text(state.t("noProgressData")) }
                    else {
                        Chart(values) { point in PointMark(x:.value(state.t("week"),point.week),y:.value(unit,value(point)!)).foregroundStyle(.orange).symbolSize(65) }.chartXScale(domain:1...8).chartYAxisLabel(unit).chartYScale(domain:.automatic(includesZero:false)).frame(height:200)
                        if let change = change(report) { Text(state.t("eightWeekChange") + ": " + change.formatted(.number.precision(.fractionLength(1))) + " " + unit) }
                        else { Text(state.t("eightWeekNeedTwo")).font(.footnote) }
                    }
                }
                Section(state.t("week")) {
                    ForEach(report.weeks) { point in
                        VStack(alignment:.leading,spacing:5) {
                            HStack { Text(state.t("week") + " \(point.week)").font(.headline); Spacer(); Text(value(point).map { $0.formatted(.number.precision(.fractionLength(0...1))) + " " + unit } ?? "—") }
                            Text(point.start,style:.date).font(.caption)
                            Text(point.start > Date() ? state.t("eightWeekFuture"):state.t("eightWeekSessions") + ": \(point.sessions)").font(.caption)
                        }
                    }
                }
                Button(state.t("eightWeekReset")) { resetting = true }
            } else { Button(state.t("eightWeekBegin")) { var tools = state.trainingTools; tools.progressStart = Calendar.current.startOfDay(for:Date()); state.trainingTools = tools }.buttonStyle(.borderedProminent) }
        }.navigationTitle(state.t("eightWeekTitle"))
            .sheet(isPresented:$addingMeasurement) { BodyMeasurementView() }
            .confirmationDialog(state.t("eightWeekReset"),isPresented:$resetting) { Button(state.t("eightWeekReset")) { var tools = state.trainingTools; tools.progressStart = Calendar.current.startOfDay(for:Date()); state.trainingTools = tools }; Button(state.t("cancel"),role:.cancel) {} }
    }
    private var unit: String { metric == "waist" ? "cm":metric == "repetitions" ? state.t("repetitions"):"kg" }
    private func value(_ point: EightWeekPoint) -> Double? { switch metric { case "waist":point.waist; case "load":point.load; case "repetitions":point.repetitions.map(Double.init); default:point.weight } }
    private func change(_ report: EightWeekReport) -> Double? {
        if metric == "weight",let first = report.firstBody,let last = report.lastBody,first.id != last.id { return last.weight-first.weight }
        if metric == "waist",let first = report.firstWaist,let last = report.lastWaist,first.id != last.id,let a = first.waist,let b = last.waist { return b-a }
        if let first = report.firstLift,let last = report.lastLift,first.id != last.id {
            let a = first.sets.max { $0.kg == $1.kg ? $0.repetitions < $1.repetitions:$0.kg < $1.kg }!,b = last.sets.max { $0.kg == $1.kg ? $0.repetitions < $1.repetitions:$0.kg < $1.kg }!
            if metric == "load" { return b.kg-a.kg }; if metric == "repetitions",abs(a.kg-b.kg) < 0.001 { return Double(b.repetitions-a.repetitions) }
        }
        return nil
    }
}
