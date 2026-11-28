import SwiftUI
import UniformTypeIdentifiers

struct IngredientSwapView: View {
    @EnvironmentObject var state: AppState
    let recipeID: String
    private var original: Recipe? { Recipe.all.first { $0.id == recipeID } }
    var body: some View {
        Form {
            if let original {
                Section { Text(state.t("swapNote")).font(.footnote) }
                ForEach(original.ingredients) { ingredient in
                    let options = IngredientOptions.alternatives(ingredient.foodID)
                    if !options.isEmpty {
                        Section(state.t(ingredient.foodID)) {
                            Picker(state.t("swapIngredients"),selection:Binding(get:{ state.ingredientSwaps[recipeID]?[ingredient.foodID] ?? ingredient.foodID },set:{ value in
                                var swaps = state.ingredientSwaps[recipeID] ?? [:]
                                if value == ingredient.foodID { swaps.removeValue(forKey:ingredient.foodID) } else { swaps[ingredient.foodID] = value }
                                if swaps.isEmpty { state.ingredientSwaps.removeValue(forKey:recipeID) } else { state.ingredientSwaps[recipeID] = swaps }
                            })) {
                                Text(state.t("originalIngredient") + " · " + state.t(ingredient.foodID)).tag(ingredient.foodID)
                                ForEach(options) { Text(state.t($0.id)).tag($0.id) }
                            }
                        }
                    }
                }
                let recipe = state.adapted(original)
                Section { Text("\(Int(recipe.nutrition.calories)) kcal"); MacroView(protein:recipe.nutrition.protein,carbs:recipe.nutrition.carbs,fat:recipe.nutrition.fat) }
            }
        }.navigationTitle(state.t("swapIngredients")).navigationBarTitleDisplayMode(.inline)
    }
}
struct RecordsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Text(state.t("recordsNote")).font(.footnote).foregroundStyle(.secondary)
                let records = PersonalRecord.records(state.liftLogs)
                if records.isEmpty { Text(state.t("noRecords")) }
                ForEach(records) { record in
                    if let exercise = Exercise.all.first(where:{ $0.id == record.id }) {
                        NavigationLink { ExerciseDetailView(exercise:exercise) } label: {
                            Card {
                                HStack(spacing:12) {
                                    Image("exercise_" + exercise.id).resizable().scaledToFill().frame(width:64,height:64).clipped().clipShape(RoundedRectangle(cornerRadius:12))
                                    VStack(alignment:.leading,spacing:4) {
                                        Text(state.t(exercise.id)).font(.headline)
                                        Text("\(record.kg.formatted(.number.precision(.fractionLength(0...2)))) kg × \(record.repetitions)").foregroundStyle(.orange)
                                        Text(record.date,style:.date).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(20)
        }.navigationTitle(state.t("personalRecords"))
    }
}
struct OfflineView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            Text(state.t("offlineNote")).font(.footnote)
            NavigationLink { RecipesView() } label: { Label("\(Recipe.all.count) · " + state.t("recipes"),systemImage:"fork.knife") }
            NavigationLink { ExerciseLibraryView() } label: { Label("\(Exercise.all.count) · " + state.t("library"),systemImage:"dumbbell.fill") }
            NavigationLink { RecipesView(favoritesOnly:true) } label: { Label(state.t("favorites"),systemImage:"heart.fill") }
        }.navigationTitle(state.t("offlineTitle"))
    }
}
struct WatchSettingsView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var bridge = PhoneWatchBridge.shared
    var body: some View {
        Form {
            Section {
                Toggle(state.t("watchSharing"),isOn:$state.watchSharingEnabled)
                Label(state.t(bridge.paired ? "watchPaired":"watchNotPaired"),systemImage:"applewatch")
                Label(state.t(bridge.installed ? "watchInstalled":"watchNotInstalled"),systemImage:bridge.installed ? "checkmark.circle":"arrow.down.circle")
                Text(state.t(bridge.reachable ? "watchConnected":"watchWaiting")).font(.footnote)
            }
            Section { Text(state.t("watchLocalNote")); Text(state.t("watchSetup")); Text(state.t("watchPrivacy")).foregroundStyle(.secondary) }
        }.navigationTitle(state.t("watchTitle")).task { bridge.publish() }
    }
}
extension UTType { static let pushOrPullBackup = UTType(exportedAs:"com.pushorpull.backup",conformingTo:.data) }
struct EncryptedBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pushOrPullBackup] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,data.count <= BackupCodec.maxSize else { throw BackupFailure.invalid }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
}
struct BackupView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var reminders: ReminderService
    @State private var password = ""
    @State private var busy = false
    @State private var importing = false
    @State private var exporting = false
    @State private var replacing = false
    @State private var document: EncryptedBackupDocument?
    @State private var candidate: BackupCandidate?
    var body: some View {
        Form {
            Section { Text(state.t("backupNote")).font(.footnote) }
            Section {
                SecureField(state.t("backupPassword"),text:$password).textContentType(.password).autocorrectionDisabled()
                Button(state.t("backupExport")) {
                    busy = true
                    Task {
                        defer { busy = false }
                        do { document = EncryptedBackupDocument(data:try await state.exportBackup(password:password)); exporting = true }
                        catch { state.message = state.t("backupFailed") }
                    }
                }.disabled(busy || password.count < 10)
                Button(state.t("backupImport")) { importing = true }.disabled(busy || password.count < 10)
                if busy { ProgressView() }
            }
            if let candidate {
                Section(state.t("backupReview")) {
                    Text(candidate.archive.createdAt,style:.date)
                    LabeledContent(state.t("backupRecords"),value:"\(candidate.records)")
                    LabeledContent(state.t("favorites"),value:"\(candidate.favorites)")
                    LabeledContent(state.t("backupPhotos"),value:"\(candidate.archive.photos.count)")
                    Button(state.t("backupReplace"),role:.destructive) { replacing = true }.disabled(busy)
                }
            }
        }.navigationTitle(state.t("backupTitle"))
            .fileExporter(isPresented:$exporting,document:document,contentType:.pushOrPullBackup,defaultFilename:"PushOrPull-\(Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))).popbackup") { result in
                if case .failure = result { state.message = state.t("backupFailed") }
                document = nil
            }
            .fileImporter(isPresented:$importing,allowedContentTypes:[.pushOrPullBackup],allowsMultipleSelection:false) { result in
                guard case .success(let urls) = result,let url = urls.first else { return }
                busy = true; candidate = nil
                let pass = password
                Task {
                    defer { busy = false }
                    do {
                        let archive = try await Task.detached(priority:.userInitiated) { try BackupCodec.decrypt(BackupCodec.read(url),password:pass) }.value
                        candidate = try state.reviewBackup(archive)
                    } catch { state.message = state.t("backupFailed") }
                }
            }
            .confirmationDialog(state.t("backupReplace"),isPresented:$replacing,titleVisibility:.visible) {
                Button(state.t("backupReplace"),role:.destructive) {
                    guard let value = candidate else { return }
                    busy = true
                    Task {
                        defer { busy = false }
                        do { try await state.restoreBackup(value); reminders.cancel(); RestNotifier.shared.cancel(); candidate = nil; password = ""; state.message = state.t("backupRestored") }
                        catch { state.message = state.t("backupFailed") }
                    }
                }
                Button(state.t("cancel"),role:.cancel) { }
            } message: { Text(state.t("backupNote")) }
    }
}
