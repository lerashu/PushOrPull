import SwiftUI
import Charts
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

struct ExerciseDetailView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.scenePhase) private var scenePhase
    let exercise: Exercise
    @State private var now = Date()
    @State private var logging = false
    private var history: [LiftSession] { state.liftLogs.filter { $0.exerciseID == exercise.id }.sorted { $0.date > $1.date } }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                VStack(alignment:.leading,spacing:6) {
                    Text(state.t(exercise.muscle.rawValue)).font(.headline)
                    Text(state.t(exercise.equipment.rawValue)).foregroundStyle(.secondary)
                }
                VStack(spacing:8) {
                    ExercisePhoto(exerciseID:exercise.id)
                    HStack {
                        Text(state.t("startPosition")).frame(maxWidth:.infinity)
                        Text(state.t("movementPhase")).frame(maxWidth:.infinity)
                    }.font(.caption).foregroundStyle(.secondary)
                }.environment(\.layoutDirection,.leftToRight)
                Text(state.t("exercisePhotoNote")).font(.footnote).foregroundStyle(.secondary)
                Card {
                    Text(state.t("howToMove")).font(.headline)
                    Text(state.t("tech_" + exercise.movement.rawValue))
                    if let key = exercise.variationKey { Text(state.t(key)).foregroundStyle(.secondary) }
                    Text("\(exercise.sets) × \(exercise.reps)").font(.headline)
                    Text(state.t("exerciseNote")).font(.footnote).foregroundStyle(.secondary)
                }
                NavigationLink { ExerciseSetupNotesView(exercise:exercise) } label: {
                    Card {
                        Label(state.t("exerciseSetupNotes"),systemImage:"note.text")
                        if let note = state.personalTools.notes[exercise.id] {
                            ForEach(Array([note.seat,note.grip,note.angle,note.text].filter { !$0.isEmpty }.enumerated()),id:\.offset) { _, value in Text(value).font(.subheadline).foregroundStyle(.secondary) }
                        } else { Text(state.t("setupNoteHint")).font(.footnote).foregroundStyle(.secondary) }
                    }
                }.buttonStyle(.plain)
                if exercise.weighted {
                    NavigationLink(state.t("comparisonTitle")) { LiftComparisonView(initialExercise:exercise.id) }
                    let review = Progression.review(exercise,logs:state.liftLogs,now:now)
                    Card {
                        Text(state.t("weeklyReview")).font(.headline)
                        Text(review.weekStart,format:.dateTime.day().month().year()).font(.caption).foregroundStyle(.secondary)
                        Text(state.t(review.action.rawValue)).font(.title3.bold()).foregroundStyle(review.action == .stopForPain ? .red : .orange)
                        Text(state.t(review.reasonKey))
                        if let kg = review.suggestedKG { Text("\(kg.formatted()) kg").font(.title2.bold()) }
                        if review.action == .increaseLoad { Text(state.t("restartRepRange") + ": \(exercise.repRange.lowerBound)–\(exercise.repRange.upperBound)").font(.subheadline) }
                        Text(state.t("weeklyReviewNote")).font(.footnote).foregroundStyle(.secondary)
                        Link(state.t("evidenceSource"),destination:URL(string:"https://pmc.ncbi.nlm.nih.gov/articles/PMC11209834/")!)
                    }
                    PrimaryButton(title:state.t("logSession")) { logging = true }
                    Text(state.t(exercise.equipment == .dumbbell ? "perDumbbell" : "totalLoad")).font(.footnote).foregroundStyle(.secondary)
                    Text(state.t("history")).font(.title2.bold())
                    if history.count >= 2 {
                        Card {
                            Text(state.t("recordedLoadChart")).font(.headline)
                            Chart(history.reversed()) { log in
                                LineMark(x:.value("Date",log.date),y:.value("kg",log.sets.map(\.kg).max() ?? 0)).foregroundStyle(.orange)
                                PointMark(x:.value("Date",log.date),y:.value("kg",log.sets.map(\.kg).max() ?? 0)).foregroundStyle(.orange)
                            }.chartYAxisLabel("kg").frame(height:180)
                        }
                    }
                    ForEach(history) { log in
                        Card {
                            HStack { Text(log.date,format:.dateTime.day().month().year());Spacer();Button(role:.destructive) { state.removeLift(log.id) } label: { Image(systemName:"trash").accessibilityLabel(state.t("deleteLog")) } }
                            ForEach(log.sets) { set in Text("\(set.kg.formatted()) kg × \(set.repetitions) · RIR \(set.reserve)").font(.subheadline.monospacedDigit()) }
                            if log.pain { Text(state.t("painReported")).foregroundStyle(.red) }
                        }
                    }
                }
                NavigationLink(state.t("supplementGuide")) { SupplementGuideView() }.buttonStyle(.bordered)
            }.padding(20)
        }.navigationTitle(state.t(exercise.id)).navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented:$logging) { LiftLogView(exercise:exercise) }
            .onAppear { now = Date() }
            .onChange(of:scenePhase) { _, phase in if phase == .active { now = Date() } }
            .onReceive(Timer.publish(every:60,on:.main,in:.common).autoconnect()) { now = $0 }
    }
}
struct LiftLogView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise
    @State private var reviewingLoad = false
    @State private var session: LiftSession
    init(exercise: Exercise) {
        self.exercise = exercise
        _session = State(initialValue:LiftSession(exerciseID:exercise.id,sets:(0..<exercise.sets).map { _ in LiftSet(kg:0,repetitions:exercise.repRange.lowerBound) }))
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(state.t("sessionDate"),selection:$session.date,in:...Date(),displayedComponents:.date)
                    Text(state.t(exercise.equipment == .dumbbell ? "perDumbbell" : "totalLoad")).font(.footnote)
                    Text(state.t("rirExplanation")).font(.footnote)
                }
                ForEach($session.sets) { $set in
                    Section("\(state.t("set")) \((session.sets.firstIndex { $0.id == set.id } ?? 0)+1)") {
                        HStack { Text("kg");TextField("0",value:$set.kg,format:.number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                        Stepper("\(state.t("repetitions")): \(set.repetitions)",value:$set.repetitions,in:1...50)
                        Stepper("RIR: \(set.reserve)",value:$set.reserve,in:0...10)
                    }
                }
                Section {
                    Toggle(state.t("goodTechnique"),isOn:$session.goodTechnique)
                    Toggle(state.t("painReported"),isOn:$session.pain)
                    Picker(state.t("loadIncrement"),selection:$session.loadIncrement) {
                        ForEach([0.25,0.5,1.0,1.25,2.0,2.5,5.0,10.0],id:\.self) { Text("\($0.formatted()) kg").tag($0) }
                    }
                    Text(state.t("incrementNote")).font(.footnote)
                    PrimaryButton(title:state.t("saveSession")) {
                        let previous = state.liftLogs.filter { $0.exerciseID == exercise.id && $0.valid && $0.date < session.date }.max { $0.date < $1.date }?.sets.map(\.kg).max()
                        if session.sets.contains(where:{ EntryReview.load(kg:$0.kg,previous:previous) }) { reviewingLoad = true }
                        else { state.logLift(session); dismiss() }
                    }.disabled(!session.valid)
                }
            }.navigationTitle(state.t("logSession"))
                .alert(state.t("supportCheck"),isPresented:$reviewingLoad) {
                    Button(state.t("cancel"),role:.cancel) { }
                    Button(state.t("supportConfirm")) { state.logLift(session); dismiss() }
                } message: { Text(state.t("supportCheckNote")) }
                .toolbar { ToolbarItem(placement:.cancellationAction) { Button(state.t("cancel")) { dismiss() } } }
        }
    }
}
struct SupplementGuideView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Card { Label(state.t("supplementGuide"),systemImage:"info.circle").font(.headline);Text(state.t("supplementBoundary"));Text(state.t("supplementCaution")).foregroundStyle(.secondary) }
                ForEach(SupplementInfo.all) { info in
                    Card {
                        Text(state.t(info.id)).font(.title3.bold())
                        Text(state.t(info.id + "Text"))
                        Link(state.t("evidenceSource"),destination:URL(string:info.source)!)
                    }
                }
                Card { Text(state.t("recoveryBasics")).font(.headline);Text(state.t("recoveryBasicsText")) }
            }.padding(20)
        }.navigationTitle(state.t("supplementGuide")).navigationBarTitleDisplayMode(.inline)
    }
}

struct GuidedWorkoutView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var pendingSet: Int?
    @State private var abandoning = false
    @State private var finishedExerciseIDs: [String]?
    @State private var finishedID: UUID?
    private var draft: GuidedWorkout? { state.workoutDraft }
    private func edit(_ change: (inout GuidedWorkout) -> Void) {
        guard var value = draft else { return };change(&value);state.workoutDraft = value
    }
    var body: some View {
        ScrollView {
            if let draft, draft.moves.indices.contains(draft.index),
               let exercise = Exercise.all.first(where:{ $0.id == draft.moves[draft.index].exerciseID }) {
                VStack(alignment:.leading,spacing:18) {
                    FirstWorkoutSupport(draft:draft,exercise:exercise)
                    Text("\(draft.index+1) / \(draft.moves.count)").font(.headline)
                    ProgressView(value:Double(draft.completedSets),total:Double(max(1,draft.plannedSets))).tint(.orange)
                    Text(state.t(exercise.id)).font(.title2.bold())
                    if !draft.pairIndices.isEmpty {
                        Text(state.t("toolsSuperset") + " · " + draft.pairIndices.map { state.t(draft.moves[$0].exerciseID) }.joined(separator:" + ")).font(.headline).foregroundStyle(.orange)
                        Text(state.t("supersetRoundNote")).font(.footnote)
                        Button(state.t("undoSupersetRound")) { state.undoSupersetRound() }
                    }
                    Toggle(state.t("toolsSuperset"),isOn:Binding(get:{ !draft.pairIndices.isEmpty },set:{ state.configureGuidedSuperset($0) })).disabled(!draft.canConfigureSuperset)
                    Text(state.t("lockWorkoutNote")).font(.footnote)
                    Button(state.t("lockWorkout")) { WorkoutLiveBridge.shared.start(state) }.buttonStyle(.bordered)
                    Button(state.t("lockWorkoutStop")) { WorkoutLiveBridge.shared.stop() }.font(.caption)
                    NavigationLink(state.t("swapMovement")) { MovementSwapView(sourceID:draft.moves[draft.index].sourceID ?? exercise.id,day:draft.day) }
                    NavigationLink(state.t("toolsWarmup")) { PreparationFlowView(exerciseIDs:draft.moves.map(\.exerciseID),coolDown:false) }
                    ExercisePhoto(exerciseID:exercise.id)
                    Text(state.t("tech_" + exercise.movement.rawValue)).font(.subheadline)
                    Text(state.t(exercise.timed ? "durationSeconds":"repetitions")).font(.caption).foregroundStyle(.secondary)
                    if exercise.weighted {
                        Text(state.t(exercise.equipment == .dumbbell ? "perDumbbell":"totalLoad")).font(.footnote)
                        Text(state.t("rirExplanation")).font(.footnote).foregroundStyle(.secondary)
                        if let previous = state.liftLogs.filter({ $0.exerciseID == exercise.id }).max(by:{ $0.date < $1.date }) {
                            Text(state.t("previousWorkout") + ": " + previous.date.formatted(date:.abbreviated,time:.omitted)).font(.caption)
                            Text(previous.sets.map { "\($0.kg.formatted()) kg × \($0.repetitions)" }.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    ForEach(Array(draft.moves[draft.index].sets.enumerated()),id:\.element.id) { entry in
                        let number = entry.offset
                        let set = entry.element
                        Card {
                            HStack { Text("\(state.t("set")) \(number+1)").font(.headline);Spacer();if set.complete { Image(systemName:"checkmark.circle.fill").foregroundStyle(.orange) } }
                            if exercise.weighted {
                                HStack {
                                    Text("kg")
                                    TextField("0",value:Binding(get:{ state.workoutDraft?.moves[draft.index].sets[number].kg ?? 0 },set:{ value in edit { $0.moves[draft.index].sets[number].kg = value } }),format:.number)
                                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).disabled(set.complete)
                                }
                                Stepper("RIR: \(set.reserve)",value:Binding(get:{ state.workoutDraft?.moves[draft.index].sets[number].reserve ?? 2 },set:{ value in edit { $0.moves[draft.index].sets[number].reserve = value } }),in:0...10).disabled(set.complete)
                            }
                            Stepper("\(state.t(exercise.timed ? "durationSeconds":"repetitions")): \(set.amount)",value:Binding(get:{ state.workoutDraft?.moves[draft.index].sets[number].amount ?? 10 },set:{ value in edit { $0.moves[draft.index].sets[number].amount = value } }),in:1...(exercise.timed ? 7200:50),step:exercise.timed ? 5:1).disabled(set.complete)
                            Button(state.t(set.complete ? "undoSet":"completeSet")) {
                                let previous = state.liftLogs.filter { $0.exerciseID == exercise.id && $0.valid && $0.date <= Date() }.max { $0.date < $1.date }?.sets.map(\.kg).max()
                                if !set.complete && exercise.weighted && EntryReview.load(kg:set.kg,previous:previous) { pendingSet = number }
                                else { state.toggleGuidedSet(number) }
                            }.buttonStyle(.borderedProminent).disabled(!draft.canToggleSet(number) || (!set.complete && !set.valid(for:exercise)))
                        }
                    }
                    Card {
                        Text(state.t("restTimer")).font(.headline)
                        TimelineView(.periodic(from:.now,by:1)) { context in
                            let seconds = draft.remainingRest(at:context.date)
                            Text(String(format:"%02d:%02d",seconds/60,seconds%60)).font(.largeTitle.monospacedDigit().bold()).foregroundStyle(.orange)
                        }
                        Stepper("\(state.t("restDuration")): \(draft.restSeconds) s",value:Binding(get:{ state.workoutDraft?.restSeconds ?? 60 },set:{ seconds in edit { $0.restSeconds = seconds } }),in:15...300,step:15)
                        HStack {
                            Button(state.t("restartTimer")) { edit { $0.restEnd = Date().addingTimeInterval(Double($0.restSeconds)) } }
                            Button(state.t("skipRest")) { edit { $0.restEnd = nil } }
                        }.buttonStyle(.bordered)
                    }
                    Toggle(state.t("goodTechnique"),isOn:Binding(get:{ state.workoutDraft?.moves[draft.index].goodTechnique ?? true },set:{ value in edit { $0.moves[draft.index].goodTechnique = value } }))
                    Toggle(state.t("painReported"),isOn:Binding(get:{ state.workoutDraft?.moves[draft.index].pain ?? false },set:{ value in edit { $0.moves[draft.index].pain = value } }))
                    if draft.moves[draft.index].pain { Text(state.t("reasonPain")).foregroundStyle(.red) }
                    if let next = draft.nextExerciseIndex {
                        PrimaryButton(title:state.t("nextExercise")) { edit { $0.index = next;$0.restEnd = nil } }.disabled(!draft.groupComplete)
                        Text(state.t("upNext") + ": " + state.t(draft.moves[next].exerciseID)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    PrimaryButton(title:state.t("finishWorkout")) { if state.finishWorkout() { finishedExerciseIDs = draft.moves.map(\.exerciseID); finishedID = draft.id } }.disabled(draft.completedSets == 0 || !draft.valid)
                    Text(state.t("partialWorkoutNote")).font(.footnote).foregroundStyle(.secondary)
                    Button(state.t("discardWorkout"),role:.destructive) { abandoning = true }
                }.padding(20)
            } else if let finishedExerciseIDs {
                VStack(spacing:18) {
                    Label(state.t("toolsWorkoutSaved"),systemImage:"checkmark.circle.fill").font(.title2).foregroundStyle(.orange)
                    if let finishedID { Card { WorkoutFeedbackView(workoutID:finishedID) } }
                    NavigationLink(state.t("toolsCooldown")) { PreparationFlowView(exerciseIDs:finishedExerciseIDs,coolDown:true) }.buttonStyle(.bordered)
                    Button(state.t("done")) { dismiss() }.buttonStyle(.borderedProminent)
                }.padding(20)
            } else { Text(state.t("noActiveWorkout")).padding() }
        }.alert(state.t("supportCheck"),isPresented:Binding(get:{ pendingSet != nil },set:{ if !$0 { pendingSet = nil } })) {
                Button(state.t("cancel"),role:.cancel) { pendingSet = nil }
                Button(state.t("supportConfirm")) { if let number = pendingSet { state.toggleGuidedSet(number) }; pendingSet = nil }
            } message: { Text(state.t("supportCheckNote")) }
            .navigationTitle(state.t("workoutGuide")).navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(state.t("discardWorkout"),isPresented:$abandoning,titleVisibility:.visible) {
                Button(state.t("discardWorkout"),role:.destructive) { state.workoutDraft = nil;dismiss() }
            }
    }
}
struct ProgressDashboardView: View {
    @EnvironmentObject var state: AppState
    @State private var adding = false
    @State private var metric = 0
    @State private var exerciseID = "dbBench"
    private var measurements: [BodyRecord] { state.bodyRecords.sorted { $0.date < $1.date } }
    var body: some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:18) {
                WeightContext()
                NavigationLink(state.t("eightWeekTitle")) { EightWeekProgressView() }
                Button(state.t("addMeasurement")) { adding = true }.buttonStyle(.borderedProminent)
                Picker(state.t("bodyMeasurements"),selection:$metric) { Text(state.t("weight")).tag(0);Text(state.t("waist")).tag(1) }.pickerStyle(.segmented)
                let points = measurements.filter { metric == 0 || $0.waist != nil }
                if points.isEmpty { Text(state.t("noProgressData")).foregroundStyle(.secondary) }
                else {
                    Card {
                        Chart(points) { record in
                            let value = metric == 0 ? record.weight:(record.waist ?? 0)
                            LineMark(x:.value(state.t("sessionDate"),record.date),y:.value(state.t(metric == 0 ? "weight":"waist"),value)).foregroundStyle(.orange)
                            PointMark(x:.value(state.t("sessionDate"),record.date),y:.value(state.t(metric == 0 ? "weight":"waist"),value)).foregroundStyle(.orange)
                        }.chartYScale(domain:.automatic(includesZero:false)).chartYAxisLabel(metric == 0 ? "kg":"cm").frame(height:200)
                        if let first = points.first,let last = points.last {
                            let change = metric == 0 ? last.weight-first.weight:(last.waist ?? 0)-(first.waist ?? 0)
                            Text(state.t("changeSinceFirst") + ": " + change.formatted(.number.precision(.fractionLength(1))) + (metric == 0 ? " kg":" cm"))
                        }
                    }
                }
                Text(state.t("strengthProgress")).font(.title2.bold())
                Picker(state.t("training"),selection:$exerciseID) { ForEach(Exercise.all.filter(\.weighted)) { exercise in Text(state.t(exercise.id)).tag(exercise.id) } }
                let liftHistory = state.liftLogs.filter { $0.exerciseID == exerciseID }.sorted { $0.date < $1.date }
                if liftHistory.isEmpty { Text(state.t("noProgressData")).foregroundStyle(.secondary) }
                else {
                    Card {
                        Chart(liftHistory) { log in
                            let kg = log.sets.map(\.kg).max() ?? 0
                            LineMark(x:.value(state.t("sessionDate"),log.date),y:.value("kg",kg)).foregroundStyle(.orange)
                            PointMark(x:.value(state.t("sessionDate"),log.date),y:.value("kg",kg)).foregroundStyle(.orange)
                        }.chartYAxisLabel("kg").frame(height:180)
                        Text(state.t("recordedLoadChart")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(state.t("measurementHistory")).font(.title2.bold())
                ForEach(measurements.reversed()) { record in
                    Card {
                        HStack {
                            Text(record.date,format:.dateTime.day().month().year());Spacer()
                            Button(role:.destructive) { state.removeBody(record.id) } label: { Image(systemName:"trash").accessibilityLabel(state.t("deleteLog")) }
                        }
                        Text("\(record.weight.formatted()) kg" + (record.waist.map { " · \($0.formatted()) cm" } ?? ""))
                        if let url = state.photoURL(record) { PrivateProgressPhoto(url:url) }
                    }
                }
                Text(state.t("workoutHistory")).font(.title2.bold())
                ForEach(state.workouts.sorted { $0.started > $1.started }) { workout in
                    Card {
                        Text(workout.started,format:.dateTime.day().month().year())
                        Text("\(workout.completedSets) / \(workout.plannedSets) " + state.t("setsRecorded"))
                        ForEach(workout.moves.filter { $0.sets.contains(where:\.complete) }) { move in Text(state.t(move.exerciseID)).font(.caption) }
                    }
                }
            }.padding(20)
        }.navigationTitle(state.t("progressDashboard"))
            .sheet(isPresented:$adding) { BodyMeasurementView() }
    }
}

private enum ProgressPhotoCodec {
    static func jpeg(_ data: Data,maxPixel: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData,nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:maxPixel,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) else { return nil }
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result,UTType.jpeg.identifier as CFString,1,nil) else { return nil }
        CGImageDestinationAddImage(destination,image,[kCGImageDestinationLossyCompressionQuality:0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? result as Data:nil
    }
}
struct BodyMeasurementView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var weight = 75.0
    @State private var waist = 80.0
    @State private var includeWaist = false
    @State private var weightValid = true
    @State private var waistValid = true
    @State private var updateProfile = false
    @State private var item: PhotosPickerItem?
    @State private var photo: Data?
    @State private var loading = false
    @State private var failed = false
    var body: some View {
        NavigationStack {
            Form {
                Section(state.t("bodyMeasurements")) {
                    DatePicker(state.t("sessionDate"),selection:$date,in:...Date(),displayedComponents:.date)
                    MeasurementInput(title:state.t("weight"),unit:"kg",value:$weight,isValid:$weightValid,range:35...250,step:0.5)
                    Toggle(state.t("includeWaist"),isOn:$includeWaist)
                    if includeWaist { MeasurementInput(title:state.t("waist"),unit:"cm",value:$waist,isValid:$waistValid,range:35...200,step:0.5) }
                    Toggle(state.t("updateProfileWeight"),isOn:$updateProfile)
                    Text(state.t("profileWeightNote")).font(.footnote).foregroundStyle(.secondary)
                }
                Section(state.t("progressPhoto")) {
                    PhotosPicker(state.t("choosePhoto"),selection:$item,matching:.images)
                    if let photo,let image = UIImage(data:photo) { Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:220) }
                    if photo != nil { Button(state.t("removePhoto"),role:.destructive) { item = nil;photo = nil } }
                    if loading { ProgressView() }
                    if failed { Text(state.t("unavailable")).foregroundStyle(.secondary) }
                    Text(state.t("progressPhotoNote")).font(.footnote).foregroundStyle(.secondary)
                }
                Button(state.t("saveMeasurement")) {
                    var record = BodyRecord(date:date,weight:weight,waist:includeWaist ? waist:nil)
                    if photo != nil { record.photo = record.id.uuidString + ".jpg" }
                    state.addBody(record,photo:photo)
                    guard state.bodyRecords.contains(where:{ $0.id == record.id }) else { return }
                    if updateProfile, var profile = state.profile { profile.weight = weight;state.finish(profile) }
                    dismiss()
                }.disabled(!weightValid || (includeWaist && !waistValid) || loading || failed)
            }.navigationTitle(state.t("addMeasurement"))
                .toolbar { ToolbarItem(placement:.cancellationAction) { Button(state.t("cancel")) { dismiss() } } }
                .onAppear { weight = state.profile?.weight ?? 75 }
                .task(id:item) {
                    photo = nil;failed = false
                    guard let item else { loading = false;return }
                    loading = true
                    do {
                        if let data = try await item.loadTransferable(type:Data.self) {
                            let compressed = await Task.detached(priority:.utility) { ProgressPhotoCodec.jpeg(data,maxPixel:1600) }.value
                            guard !Task.isCancelled else { return }
                            photo = compressed;failed = compressed == nil
                        } else { failed = true }
                    } catch { if !Task.isCancelled { failed = true } }
                    if !Task.isCancelled { loading = false }
                }
        }
    }
}
struct PrivateProgressPhoto: View {
    @EnvironmentObject var state: AppState
    let url: URL
    @State private var viewing = false
    var body: some View {
        Button { viewing = true } label: { ProgressPhotoImage(url:url,maxPixel:600).frame(maxHeight:220) }.buttonStyle(.plain)
            .sheet(isPresented:$viewing) {
                NavigationStack { ProgressPhotoImage(url:url,maxPixel:1600).padding().toolbar { ToolbarItem(placement:.confirmationAction) { Button { viewing = false } label: { Image(systemName:"xmark").accessibilityLabel(state.t("cancel")) } } } }
            }
    }
}
private struct ProgressPhotoImage: View {
    let url: URL
    let maxPixel: Int
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage:image).resizable().scaledToFit() } }
            .task(id:url) {
                let data = await Task.detached(priority:.utility) {
                    guard let data = try? Data(contentsOf:url) else { return Data?.none }
                    return ProgressPhotoCodec.jpeg(data,maxPixel:maxPixel)
                }.value
                guard !Task.isCancelled else { return }
                image = data.flatMap { UIImage(data:$0) }
            }
    }
}
