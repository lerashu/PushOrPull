import ActivityKit
import UIKit

@MainActor final class WorkoutLiveBridge {
    static let shared = WorkoutLiveBridge()
    private var desired: (UUID,WorkoutActivityAttributes.ContentState)?
    private var generation = 0
    private var working = false
    private func snapshot(_ state: AppState) -> (UUID,WorkoutActivityAttributes.ContentState)? {
        guard let draft = state.workoutDraft,draft.valid,draft.finished == nil,draft.moves.indices.contains(draft.index) else { return nil }
        let move = draft.moves[draft.index]
        let set = move.sets.firstIndex { !$0.complete }.map { $0+1 } ?? 0
        let pair = draft.pairIndices
        let next = draft.upcomingExerciseIndex
        let content = WorkoutActivityAttributes.ContentState(language:state.resolvedLanguage,moveName:state.t(move.exerciseID),nextName:next.map { state.t(draft.moves[$0].exerciseID) } ?? "",currentSet:set,setCount:move.sets.count,completed:draft.completedSets,total:draft.plannedSets,restEnd:draft.restEnd,superset:!pair.isEmpty)
        return (draft.id,content)
    }
    func start(_ state: AppState) {
        guard let (id,content) = snapshot(state) else { return }
        guard UIApplication.shared.applicationState == .active,ActivityAuthorizationInfo().areActivitiesEnabled else { state.message = state.t("lockWorkoutUnavailable"); return }
        if Activity<WorkoutActivityAttributes>.activities.contains(where:{ $0.attributes.sessionID == id && [.active,.stale].contains($0.activityState) }) { update(state); return }
        do { _ = try Activity.request(attributes:WorkoutActivityAttributes(sessionID:id),content:ActivityContent(state:content,staleDate:Date().addingTimeInterval(1800)),pushType:nil); update(state) }
        catch { state.message = state.t("lockWorkoutUnavailable") }
    }
    func stop() { desired = nil; generation += 1; drain() }
    func update(_ state: AppState,force: Bool = false) {
        let next = snapshot(state)
        guard force || desired?.0 != next?.0 || desired?.1 != next?.1 else { return }
        desired = next; generation += 1; drain()
    }
    private func drain() {
        guard !working else { return }; working = true
        Task {
            var revision: Int
            repeat {
                revision = generation
                let snapshot = desired
                for activity in Activity<WorkoutActivityAttributes>.activities {
                    if let (id,content) = snapshot,activity.attributes.sessionID == id,[.active,.stale].contains(activity.activityState) {
                        await activity.update(ActivityContent(state:content,staleDate:Date().addingTimeInterval(1800)))
                    } else { await activity.end(nil,dismissalPolicy:.immediate) }
                }
            } while revision != generation
            working = false
        }
    }
}
