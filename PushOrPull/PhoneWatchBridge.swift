import Foundation
import WatchConnectivity

@MainActor final class PhoneWatchBridge: NSObject, WCSessionDelegate, ObservableObject {
    static let shared = PhoneWatchBridge()
    @Published var paired = false
    @Published var installed = false
    @Published var reachable = false
    private weak var state: AppState?
    private var publishTask: Task<Void,Never>?
    func start(_ state: AppState) {
        guard WCSession.isSupported() else { return }
        self.state = state
        state.onSaved = { [weak self] in self?.schedulePublish() }
        WCSession.default.delegate = self
        WCSession.default.activate()
        publish()
    }
    private func schedulePublish() {
        publishTask?.cancel()
        publishTask = Task { try? await Task.sleep(for:.milliseconds(150)); guard !Task.isCancelled else { return }; publish() }
    }
    func publish() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        paired = session.isPaired; installed = session.isWatchAppInstalled; reachable = session.isReachable
        guard session.activationState == .activated,let state,let data = try? JSONEncoder().encode(state.watchSnapshot()) else { return }
        do { try session.updateApplicationContext(["snapshot":data]) } catch { /* Retry on next activation/save. */ }
    }
    private func receive(_ message: [String:Any],reply: (([String:Any]) -> Void)? = nil) {
        if message["request"] as? Bool == true,let state,let encoded = try? JSONEncoder().encode(state.watchSnapshot()) { reply?(["snapshot":encoded]); publish(); return }
        guard let state,let data = message["action"] as? Data,data.count <= 20000,let action = try? JSONDecoder().decode(WatchAction.self,from:data) else { reply?(["error":true]); return }
        let accepted = state.acceptWatch(action)
        guard let encoded = try? JSONEncoder().encode(WatchReply(id:action.id,accepted:accepted,snapshot:state.watchSnapshot())) else { reply?(["error":true]); return }
        if let reply { reply(["reply":encoded]) } else { WCSession.default.transferUserInfo(["reply":encoded]) }
        publish()
    }
    nonisolated func session(_ session: WCSession,activationDidCompleteWith activationState: WCSessionActivationState,error: Error?) { Task { @MainActor in self.publish() } }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) { }
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) { Task { @MainActor in self.publish() } }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) { Task { @MainActor in self.publish() } }
    nonisolated func session(_ session: WCSession,didReceiveMessage message: [String:Any],replyHandler: @escaping ([String:Any]) -> Void) {
        Task { @MainActor in self.receive(message,reply:replyHandler) }
    }
    nonisolated func session(_ session: WCSession,didReceiveUserInfo userInfo: [String:Any] = [:]) { Task { @MainActor in self.receive(userInfo) } }
}

@MainActor extension AppState {
    func watchSnapshot(now: Date = Date()) -> WatchSnapshot {
        let active = watchSharingEnabled && profile?.valid == true
        let profile = active ? profile:nil
        let calories = profile?.calories ?? 0
        return WatchSnapshot(version:1,epoch:watchEpoch,active:active,updatedAt:now,language:resolvedLanguage,theme:theme,
            summary:active ? dailySummary(now:now):nil,calories:calories,protein:profile?.protein ?? 0,carbs:profile?.carbs ?? 0,fat:profile?.fat ?? 0,
            meals:profile.map { p in (0..<7).flatMap { day in NutritionTools.meals(profile:p,day:day,swaps:mealSwaps,ingredients:ingredientSwaps).enumerated().map { WatchMeal(day:day,slot:$0.offset,recipeID:$0.element.0.id,scale:$0.element.1) } } } ?? [],
            favorites:active ? favoriteRecipes.sorted():[],ingredients:active ? ingredientSwaps:[:],
            records:active ? PersonalRecord.records(liftLogs,now:now).map { WatchRecord(id:$0.id,kg:$0.kg,repetitions:$0.repetitions,date:$0.date) }:[],
            receipts:active ? watchReceipts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(512).map(\.key):[])
    }
    func acceptWatch(_ action: WatchAction,now: Date = Date()) -> Bool {
        guard watchSharingEnabled,profile?.valid == true,action.epoch == watchEpoch,action.valid(now:now) else { return false }
        if watchReceipts[action.id.uuidString] != nil { return true }
        watchReceipts = watchReceipts.filter { now.timeIntervalSince($0.value) < 7*86400 }
        guard watchReceipts.count < 2000 else { return false }
        let previousReceipts = watchReceipts,previousWater = waterEntries,previousLifts = liftLogs
        switch action.kind {
        case .water:
            guard let ml = action.ml,waterTotal(on:min(action.date,now)) + ml <= 10000 else { return false }
            watchReceipts[action.id.uuidString] = now
            waterEntries.append(WaterEntry(date:min(action.date,now),ml:ml))
        case .lift:
            guard var log = action.lift else { return false }
            log.date = min(log.date,now)
            watchReceipts[action.id.uuidString] = now
            if !liftLogs.contains(where:{ $0.id == log.id }) { liftLogs.append(log) } else { save() }
        }
        guard lastSaveSucceeded else { rollbackWatch(receipts:previousReceipts,water:previousWater,lifts:previousLifts); return false }
        return true
    }
}
