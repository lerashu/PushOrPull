import SwiftUI
import UniformTypeIdentifiers

extension UTType { static let pushOrPullGoal = UTType(exportedAs:"com.pushorpull.goal",conformingTo:.json) }
struct GoalShareDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pushOrPullGoal] }
    let data: Data
    init(_ value: GoalShareEnvelope) throws { data = try JSONEncoder().encode(value) }
    init(configuration: ReadConfiguration) throws { guard let data = configuration.file.regularFileContents,data.count <= 32768 else { throw GoalShareFailure.invalid }; self.data = data }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
    static func read(_ url: URL) throws -> Data {
        let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom:url); defer { try? handle.close() }
        let data = try handle.read(upToCount:32769) ?? Data(); guard data.count <= 32768 else { throw GoalShareFailure.invalid }; return data
    }
}
struct PartnerGoalsView: View {
    @EnvironmentObject var state: AppState
    @State private var importing = false
    @State private var preview: GoalShareEnvelope?
    var body: some View {
        List {
            Section {
                Text(state.t("partnerLocalNote")).font(.footnote)
                TextField(state.t("partnerAlias"),text:Binding(get:{ state.trainingTools.displayName },set:{ value in var tools = state.trainingTools; tools.displayName = String(value.prefix(40)); state.trainingTools = tools }))
                Button(state.t("partnerCreate")) { _ = state.createPartnerChallenge() }.disabled(state.trainingTools.displayName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || state.trainingTools.challenges.count >= 20)
                Button(state.t("partnerImport")) { importing = true }
            }
            ForEach(state.trainingTools.challenges) { challenge in
                NavigationLink { PartnerChallengeView(id:challenge.id) } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Text(challenge.partnerName ?? state.t("partnerWaiting")).font(.headline)
                        Text(challenge.start,style:.date).font(.caption)
                        Text(state.t(challenge.end > Date() ? "partnerActive":"partnerExpired")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.onDelete { offsets in var tools = state.trainingTools; tools.challenges.remove(atOffsets:offsets); state.trainingTools = tools }
            Section { Text(state.t("partnerPrivacy")).font(.footnote) }
        }.navigationTitle(state.t("partnerTitle"))
            .fileImporter(isPresented:$importing,allowedContentTypes:[.pushOrPullGoal],allowsMultipleSelection:false) { result in
                if case .success(let urls) = result,let url = urls.first {
                    Task {
                        do { let value = try await Task.detached { try GoalShareEnvelope.decode(GoalShareDocument.read(url)) }.value; preview = value }
                        catch { state.message = state.t(error is GoalShareFailure && (error as? GoalShareFailure) == .expired ? "partnerExpired":"partnerInvalid") }
                    }
                } else if case .failure = result { state.message = state.t("partnerInvalid") }
            }
            .sheet(item:$preview) { value in
                NavigationStack {
                    Form {
                        Text(value.displayName).font(.title2.bold())
                        Text(value.start,style:.date); Text(value.end,style:.date)
                        Text(state.t("partnerGoals") + ": \(value.targets.workoutDays) / \(value.targets.waterDays) / \(value.targets.mealDays)")
                        Text(state.t("partnerUnverified")).font(.footnote)
                        Button(state.t("partnerAccept")) {
                            do { try state.acceptPartnerEnvelope(value); preview = nil }
                            catch GoalShareFailure.outdated { state.message = state.t("partnerOutdated"); preview = nil }
                            catch { state.message = state.t("partnerInvalid"); preview = nil }
                        }
                    }.environment(\.timeZone,TimeZone(identifier:value.timeZone) ?? .current).navigationTitle(state.t("partnerImport")).toolbar { Button(state.t("cancel")) { preview = nil } }
                }
            }
    }
}
struct PartnerChallengeView: View {
    @EnvironmentObject var state: AppState
    let id: UUID
    @State private var includeProgress = false
    @State private var exporting = false
    @State private var document: GoalShareDocument?
    private var challenge: PartnerChallenge? { state.trainingTools.challenges.first { $0.id == id } }
    var body: some View {
        Form {
            if let challenge {
                Section { Text(challenge.start,style:.date); Text(challenge.end,style:.date); Text(state.t("partnerLocalNote")).font(.footnote) }.environment(\.timeZone,TimeZone(identifier:challenge.timeZone) ?? .current)
                Section(state.t("partnerYou")) { counts(state.partnerCounts(challenge),targets:challenge.targets) }
                Section(challenge.partnerName ?? state.t("partnerWaiting")) {
                    if let progress = challenge.partnerCounts { counts(progress,targets:challenge.targets) } else { Text(state.t("partnerNoUpdate")) }
                    if let date = challenge.partnerUpdatedAt { Text(date,style:.date); Text(date,style:.time) }
                    Text(state.t("partnerUnverified")).font(.footnote)
                }
                Section {
                    Toggle(state.t("partnerIncludeProgress"),isOn:$includeProgress)
                    Text(state.t("partnerShareContents")).font(.footnote)
                    Button(state.t("partnerExport")) {
                        do { document = try GoalShareDocument(state.partnerEnvelope(challenge,includeProgress:includeProgress)); exporting = true }
                        catch { state.message = state.t("partnerExpired") }
                    }.disabled(challenge.end <= Date() || state.trainingTools.displayName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            } else { Text(state.t("partnerInvalid")) }
        }.navigationTitle(state.t("partnerTitle"))
            .fileExporter(isPresented:$exporting,document:document,contentType:.pushOrPullGoal,defaultFilename:"PushOrPull-goal") { result in if case .failure = result { state.message = state.t("unavailable") }; document = nil }
    }
    private func counts(_ counts: SharedGoalCounts,targets: FlexibleGoals) -> some View {
        VStack(alignment:.leading,spacing:10) {
            row("goalWorkoutDays",counts.workouts,targets.workoutDays)
            row("goalWaterDays",counts.water,targets.waterDays)
            row("goalMealDays",counts.meals,targets.mealDays)
        }
    }
    private func row(_ key: String,_ count: Int,_ target: Int) -> some View { VStack(alignment:.leading) { Text(state.t(key)+" · \(count)/\(target)"); ProgressView(value:Double(min(count,target)),total:Double(target)).tint(.orange) } }
}
