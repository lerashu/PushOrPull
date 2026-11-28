import SwiftUI
import HealthKit
import WatchKit

@MainActor final class LiveWorkout: NSObject, ObservableObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    static let shared = LiveWorkout()
    @Published var status = "liveIdle"
    @Published var heartRate: Double?
    @Published var energy: Double?
    @Published var elapsed: TimeInterval = 0
    private let health = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var finishing = false
    private var collecting = false
    private var timer: Timer?
    var active: Bool { session != nil || status == "liveStarting" || status == "liveSaving" }
    func start(_ type: HKWorkoutActivityType) async {
        guard !active else { return }; guard HKHealthStore.isHealthDataAvailable() else { status = "liveError"; return }
        status = "liveStarting"; heartRate = nil; energy = nil; elapsed = 0
        let energyType = HKQuantityType(.activeEnergyBurned), pulseType = HKQuantityType(.heartRate)
        do {
            try await health.requestAuthorization(toShare:[HKObjectType.workoutType(),energyType],read:[pulseType,energyType])
            guard health.authorizationStatus(for:HKObjectType.workoutType()) == .sharingAuthorized else { status = "livePermission"; return }
            let configuration = HKWorkoutConfiguration(); configuration.activityType = type
            configuration.locationType = type == .walking || type == .running ? .outdoor:.indoor
            let created = try HKWorkoutSession(healthStore:health,configuration:configuration)
            let live = created.associatedWorkoutBuilder()
            live.dataSource = HKLiveWorkoutDataSource(healthStore:health,workoutConfiguration:configuration)
            attach(created,live)
            let now = Date(); created.startActivity(with:now)
            try await live.beginCollection(at:now)
            collecting = true; status = created.state == .paused ? "livePaused":"liveRunning"
        } catch { status = "liveError"; session?.end(); cleanup() }
    }
    private func attach(_ created: HKWorkoutSession,_ live: HKLiveWorkoutBuilder) {
        session = created; builder = live; finishing = false; collecting = false
        created.delegate = self; live.delegate = self
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] _ in Task { @MainActor in guard let self else { return }; self.elapsed = self.builder?.elapsedTime ?? self.elapsed } }
    }
    func recover() async {
        guard session == nil else { return }
        do {
            let recovered: HKWorkoutSession = try await withCheckedThrowingContinuation { continuation in
                health.recoverActiveWorkoutSession { session,error in
                    if let session { continuation.resume(returning:session) }
                    else { continuation.resume(throwing:error ?? CocoaError(.coderReadCorrupt)) }
                }
            }
            let live = recovered.associatedWorkoutBuilder(); attach(recovered,live); collecting = true
            status = recovered.state == .paused ? "livePaused":"liveRunning"
            elapsed = live.elapsedTime; collect(live)
        } catch { status = "liveError" }
    }
    func pauseOrResume() { guard collecting,let session else { return }; if session.state == .paused { session.resume() } else if session.state == .running { session.pause() } }
    func finish() { guard collecting,let session,!finishing else { return }; status = "liveSaving"; session.end() }
    private func cleanup() { timer?.invalidate(); timer = nil; collecting = false; session?.delegate = nil; builder?.delegate = nil; session = nil; builder = nil }
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,didChangeTo toState: HKWorkoutSessionState,from fromState: HKWorkoutSessionState,date: Date) {
        Task { @MainActor in
            guard self.session === workoutSession else { return }
            switch toState {
            case .running: if self.collecting { self.status = "liveRunning" }
            case .paused: if self.collecting { self.status = "livePaused" }
            case .ended:
                guard !self.finishing,let live = self.builder else { return }
                self.finishing = true; self.status = "liveSaving"
                do { try await live.endCollection(at:date); guard try await live.finishWorkout() != nil else { throw CocoaError(.fileWriteUnknown) }; self.elapsed = live.elapsedTime; self.status = "liveSaved" }
                catch { self.status = "liveError" }
                self.cleanup()
            default: break
            }
        }
    }
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,didFailWithError error: Error) {
        Task { @MainActor in guard self.session === workoutSession else { return }; self.status = "liveError"; self.cleanup() }
    }
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) { }
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder,didCollectDataOf collectedTypes: Set<HKSampleType>) {
        Task { @MainActor in guard self.builder === workoutBuilder else { return }; self.collect(workoutBuilder) }
    }
    private func collect(_ live: HKLiveWorkoutBuilder) {
        if let value = live.statistics(for:HKQuantityType(.heartRate))?.mostRecentQuantity()?.doubleValue(for:HKUnit.count().unitDivided(by:.minute())),value.isFinite,value > 0 { heartRate = value }
        if let value = live.statistics(for:HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for:.kilocalorie()),value.isFinite,value >= 0 { energy = value }
    }
}
final class WorkoutApplicationDelegate: NSObject, WKApplicationDelegate {
    func handleActiveWorkoutRecovery() { Task { @MainActor in await LiveWorkout.shared.recover() } }
}
struct LiveWorkoutView: View {
    @EnvironmentObject var store: WatchStore
    @EnvironmentObject var live: LiveWorkout
    @State private var activity = "strength"
    @State private var ending = false
    var body: some View {
        List {
            Text(store.t(live.status)).foregroundStyle(.orange)
            if !live.active {
                Picker(store.t("liveActivity"),selection:$activity) {
                    Text(store.t("liveStrength")).tag("strength"); Text(store.t("liveWalk")).tag("walk"); Text(store.t("liveRun")).tag("run"); Text(store.t("liveCardio")).tag("cardio")
                }
                Button(store.t("liveStart")) { Task { await live.start(activity == "strength" ? .traditionalStrengthTraining:activity == "walk" ? .walking:activity == "run" ? .running:.other) } }
            }
            Text(Duration.seconds(live.elapsed).formatted(.time(pattern:.minuteSecond))).font(.title3.monospacedDigit())
            Label(live.heartRate.map { "\(Int($0)) bpm" } ?? "—",systemImage:"heart.fill")
            Label(live.energy.map { "\(Int($0)) kcal" } ?? "—",systemImage:"flame.fill")
            if live.status == "liveRunning" || live.status == "livePaused" {
                Button(store.t(live.status == "livePaused" ? "liveResume":"livePause")) { live.pauseOrResume() }
                Button(store.t("liveFinish")) { ending = true }
            }
            Text(store.t("liveNote")).font(.caption)
        }.navigationTitle(store.t("liveWorkout"))
            .confirmationDialog(store.t("liveFinish"),isPresented:$ending) { Button(store.t("liveFinish")) { live.finish() }; Button(store.t("cancel"),role:.cancel) {} }
    }
}
