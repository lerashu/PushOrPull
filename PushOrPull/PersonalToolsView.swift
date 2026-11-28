import SwiftUI
import AppIntents

struct HomeLayoutEditor: View {
    @EnvironmentObject var state: AppState
    @State private var layout = HomeLayout()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List {
            Section(state.t("homeLayoutHint")) {
                ForEach(layout.order) { card in
                    Toggle(state.t(card.titleKey),isOn:Binding(get:{ !layout.hidden.contains(card) },set:{ show in
                        if show { layout.hidden.remove(card) }
                        else if layout.visible.count > 1 { layout.hidden.insert(card) }
                    }))
                }.onMove { layout.order.move(fromOffsets:$0,toOffset:$1) }
            }
            Button(state.t("restoreHomeLayout")) { layout = HomeLayout() }
            Button(state.t("save")) {
                var tools = state.personalTools; tools.home = layout
                if state.savePersonalTools(tools) { dismiss() } else { state.message = state.t("saveFailed") }
            }.buttonStyle(.borderedProminent)
        }.navigationTitle(state.t("editHomeLayout"))
            .environment(\.editMode,.constant(.active))
            .onAppear { layout = state.personalTools.home }
    }
}
struct ExerciseSetupNotesView: View {
    @EnvironmentObject var state: AppState
    let exercise: Exercise
    @State private var note = ExerciseSetupNote()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            Section(state.t(exercise.id)) {
                TextField(state.t("machineSeat"),text:$note.seat)
                TextField(state.t("gripNote"),text:$note.grip)
                TextField(state.t("benchAngle"),text:$note.angle)
                TextField(state.t("personalNote"),text:$note.text,axis:.vertical).lineLimit(3...8)
            }
            Text(state.t("setupNoteHint")).font(.footnote).foregroundStyle(.secondary)
            Button(state.t("save")) {
                var tools = state.personalTools
                if note.empty { tools.notes.removeValue(forKey:exercise.id) }
                else { tools.notes[exercise.id] = note }
                if state.savePersonalTools(tools) { dismiss() } else { state.message = state.t("saveFailed") }
            }.disabled(!note.valid)
            if state.personalTools.notes[exercise.id] != nil {
                Button(state.t("removeItem"),role:.destructive) {
                    var tools = state.personalTools; tools.notes.removeValue(forKey:exercise.id)
                    if state.savePersonalTools(tools) { dismiss() } else { state.message = state.t("saveFailed") }
                }
            }
        }.navigationTitle(state.t("exerciseSetupNotes"))
            .onAppear { note = state.personalTools.notes[exercise.id] ?? ExerciseSetupNote() }
    }
}
struct ShortcutsGuideView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                Card { Label(state.t("shortcutWaterTitle"),systemImage:"drop.fill"); Text(state.t("shortcutWaterHint")) }
                Card { Label(state.t("shortcutWorkoutTitle"),systemImage:"dumbbell.fill"); Text(state.t("shortcutWorkoutHint")) }
                Text(state.t("shortcutSystemHint")).foregroundStyle(.secondary)
                ShortcutsLink()
            }.padding(20)
        }.navigationTitle(state.t("siriShortcuts"))
    }
}
@MainActor final class ShortcutBridge {
    static let shared = ShortcutBridge()
    weak var state: AppState?
    var accessAllowed: (() -> Bool)?
    func run(_ action: ShortcutAction) throws {
        guard accessAllowed?() != false, let state, state.profile != nil else { throw ShortcutFailure.setup }
        guard state.executeShortcut(action) != nil else { throw ShortcutFailure.save }
    }
}
enum ShortcutFailure: LocalizedError {
    case setup, save
    var errorDescription: String? { NSLocalizedString(self == .setup ? "Set up your profile in PushOrPull first." : "Could not save. Please try again.",comment:"") }
}
struct LogWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Log 250 mL water"
    static var description = IntentDescription("Open PushOrPull and record 250 mL of water.")
    static var openAppWhenRun = true
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @MainActor func perform() async throws -> some IntentResult {
        try ShortcutBridge.shared.run(.logWater); return .result()
    }
}
struct StartWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "Start my workout"
    static var description = IntentDescription("Open PushOrPull and start or resume your planned workout.")
    static var openAppWhenRun = true
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @MainActor func perform() async throws -> some IntentResult {
        try ShortcutBridge.shared.run(.startWorkout); return .result()
    }
}
struct PushOrPullShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent:LogWaterIntent(),phrases:["Log water in \(.applicationName)"],shortTitle:"Log water",systemImageName:"drop.fill")
        AppShortcut(intent:StartWorkoutIntent(),phrases:["Start my workout in \(.applicationName)"],shortTitle:"Start workout",systemImageName:"dumbbell.fill")
    }
    static var shortcutTileColor: ShortcutTileColor = .orange
}
