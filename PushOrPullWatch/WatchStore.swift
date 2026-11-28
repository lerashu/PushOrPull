import SwiftUI
import WatchConnectivity
import UserNotifications
import WatchKit

struct WatchLiftDraft: Codable {
    var exerciseID: String
    var sets: [LiftSet] = []
    var kg = 10.0
    var repetitions = 10
    var reserve = 2
    var goodTechnique = true
    var pain = false
}
@MainActor final class WatchStore: NSObject, ObservableObject, WCSessionDelegate, UNUserNotificationCenterDelegate {
    @Published private(set) var snapshot: WatchSnapshot?
    @Published private(set) var pending: [WatchAction] = []
    @Published var draft: WatchLiftDraft? { didSet { persist() } }
    @Published var restEnd: Date? { didSet { persist() } }
    @Published private(set) var reachable = false
    @Published var message = ""
    @Published private(set) var localMode = true
    @Published private(set) var localData = WatchLocalData()
    private var ready = false
    private var blocked = false
    private var restRevision = 0
    private var restWorking = false
    private var desiredRest: Date?
    private let strings: [String:[String:String]]
    private struct Cache: Codable { var snapshot: WatchSnapshot?; var pending: [WatchAction]; var draft: WatchLiftDraft?; var restEnd: Date?; var blocked: Bool; var localMode: Bool? = nil; var localData: WatchLocalData? = nil }
    private let url = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("PushOrPullWatch/cache.json")
    var language: String { (localMode ? nil:snapshot?.language) ?? Locale.preferredLanguages.map { String($0.prefix(2)) }.first { ["en","tr","ru","ar","es","it","az"].contains($0) } ?? "en" }
    var scheme: ColorScheme? { if localMode { return nil }; return snapshot?.theme == "dark" ? .dark : snapshot?.theme == "light" ? .light:nil }
    func t(_ key: String) -> String { strings[language]?[key] ?? strings["en"]?[key] ?? key }
    var today: WidgetDay? { snapshot?.summary?.day(at:Date()) }
    var waterGoal: Int { localMode ? localData.waterGoal:(today?.waterGoal ?? 0) }
    var canRecord: Bool { localMode || (snapshot?.active == true && today != nil) }
    var favoriteIDs: [String] { localMode ? localData.favorites.sorted():(snapshot?.favorites ?? []) }
    var records: [WatchRecord] { localMode ? PersonalRecord.records(localData.liftLogs).map { WatchRecord(id:$0.id,kg:$0.kg,repetitions:$0.repetitions,date:$0.date) }:(snapshot?.records ?? []) }
    var ingredientSwaps: [String:[String:String]] { localMode ? [:]:(snapshot?.ingredients ?? [:]) }
    var water: Int { if localMode { return localData.water() }; return (today?.water ?? 0) + pending.filter { $0.kind == .water && Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + ($1.ml ?? 0) } }
    override init() {
        if let resource = Bundle.main.url(forResource:"Translations",withExtension:"json"),let data = try? Data(contentsOf:resource) { strings = (try? JSONDecoder().decode([String:[String:String]].self,from:data)) ?? [:] } else { strings = [:] }
        super.init()
        if let data = try? Data(contentsOf:url),data.count < 8_000_000,let cache = try? JSONDecoder().decode(Cache.self,from:data),cache.snapshot?.valid ?? true {
            localMode = cache.localMode ?? (cache.snapshot == nil)
            localData = cache.localData.flatMap { $0.valid ? $0:nil } ?? WatchLocalData()
            snapshot = cache.snapshot; blocked = cache.blocked
            pending = cache.pending.filter { $0.valid() && $0.epoch == cache.snapshot?.epoch }
            if let draft = cache.draft,Exercise.all.contains(where:{ $0.id == draft.exerciseID && $0.weighted }),draft.sets.count <= 10,draft.sets.allSatisfy(\.valid),LiftSet(kg:draft.kg,repetitions:draft.repetitions,reserve:draft.reserve).valid { self.draft = draft }
            restEnd = cache.restEnd.flatMap { $0 > Date() && $0.timeIntervalSinceNow <= 300 ? $0:nil }
        }
        ready = true
        UNUserNotificationCenter.current().delegate = self
        if WCSession.isSupported() { WCSession.default.delegate = self; WCSession.default.activate() }
    }
    @discardableResult private func persist() -> Bool {
        guard ready else { return true }
        do {
            var folder = url.deletingLastPathComponent(); try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            var values = URLResourceValues(); values.isExcludedFromBackup = true; try folder.setResourceValues(values)
            try JSONEncoder().encode(Cache(snapshot:snapshot,pending:pending,draft:draft,restEnd:restEnd,blocked:blocked,localMode:localMode,localData:localData)).write(to:url,options:[.atomic,.completeFileProtection])
            return true
        } catch { message = t("unavailable"); return false }
    }
    private func apply(_ value: WatchSnapshot) {
        guard !blocked,value.valid,value.updatedAt <= Date().addingTimeInterval(120) else { return }
        if localMode {
            // Honor phone deletion/sharing changes without discarding an independent Watch session.
            if let previous = snapshot,value.updatedAt >= previous.updatedAt {
                if !value.active || value.epoch != previous.epoch {
                    snapshot = nil; pending = []
                    for transfer in WCSession.default.outstandingUserInfoTransfers { transfer.cancel() }
                } else {
                    snapshot = value
                    pending.removeAll { value.receipts.contains($0.id.uuidString) || !$0.valid() }
                }
                persist()
            }
            return
        }
        // Do not regress the cache if a delayed background acknowledgement arrives.
        if let snapshot,value.updatedAt < snapshot.updatedAt { return }
        if !value.active || value.epoch != snapshot?.epoch {
            pending = []; draft = nil; stopRest()
            for transfer in WCSession.default.outstandingUserInfoTransfers { transfer.cancel() }
        }
        snapshot = value.active ? value:nil
        pending.removeAll { value.receipts.contains($0.id.uuidString) || !$0.valid() || $0.epoch != value.epoch }
        persist()
    }
    private func process(_ dictionary: [String:Any]) {
        if let data = dictionary["snapshot"] as? Data,data.count <= 1_000_000,let value = try? JSONDecoder().decode(WatchSnapshot.self,from:data) { apply(value) }
        if let data = dictionary["reply"] as? Data,data.count <= 1_000_000,let reply = try? JSONDecoder().decode(WatchReply.self,from:data) {
            if pending.contains(where:{ $0.id == reply.id }),!reply.accepted { message = t("watchRejected") }
            pending.removeAll { $0.id == reply.id }; apply(reply.snapshot); persist()
        }
    }
    func useLocal() {
        guard draft == nil else { message = t("watchFinishDraft"); return }
        localMode = true; persist()
    }
    func setWaterGoal(_ value: Int) { let previous = localData; localData.waterGoal = min(6000,max(500,value)); if !persist() { localData = previous } }
    func toggleFavorite(_ id: String) {
        guard localMode,Recipe.all.contains(where:{ $0.id == id }) else { return }
        let previous = localData
        if localData.favorites.contains(id) { localData.favorites.remove(id) } else { localData.favorites.insert(id) }
        if !persist() { localData = previous }
    }
    func requestSync() {
        guard !localMode || draft == nil else { message = t("watchFinishDraft"); return }
        localMode = false
        blocked = false; persist(); sync()
        guard WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(["request":true],replyHandler:{ [weak self] reply in Task { @MainActor in self?.process(reply) } },errorHandler:{ _ in })
    }
    func sync() {
        let session = WCSession.default
        reachable = session.isReachable
        guard session.activationState == .activated,!blocked else { return }
        if !session.receivedApplicationContext.isEmpty { process(session.receivedApplicationContext) }
        guard !localMode else { return }
        let expired = pending.filter { !$0.valid() }
        if !expired.isEmpty { message = t("watchRejected"); pending.removeAll { !$0.valid() }; persist() }
        for action in pending {
            guard let data = try? JSONEncoder().encode(action) else { continue }
            if session.isReachable {
                session.sendMessage(["action":data],replyHandler:{ [weak self] reply in Task { @MainActor in self?.process(reply) } },errorHandler:{ [weak self] _ in Task { @MainActor in self?.queue(data) } })
            } else { queue(data) }
        }
    }
    private func queue(_ data: Data) {
        let session = WCSession.default
        guard !blocked,!localMode,session.activationState == .activated,!session.outstandingUserInfoTransfers.contains(where:{ ($0.userInfo["action"] as? Data) == data }) else { return }
        session.transferUserInfo(["action":data])
    }
    func addWater(_ ml: Int) {
        if localMode {
            let previous = localData
            guard localData.addWater(ml) else { message = t("unavailable"); return }
            if !persist() { localData = previous }; return
        }
        guard let snapshot,snapshot.active,today != nil,water + ml <= 10000 else { return }
        enqueue(WatchAction(epoch:snapshot.epoch,date:Date(),kind:.water,ml:ml))
    }
    func saveLift() {
        guard var draft,!draft.sets.isEmpty else { return }
        draft.sets = Array(draft.sets.prefix(10))
        let log = LiftSession(exerciseID:draft.exerciseID,sets:draft.sets,goodTechnique:draft.goodTechnique,pain:draft.pain)
        if localMode {
            let previous = localData
            guard localData.addLift(log) else { message = t("unavailable"); return }
            guard persist() else { localData = previous; return }
            self.draft = nil; stopRest(); message = t("watchLocalSaved"); return
        }
        guard let snapshot else { return }
        if enqueue(WatchAction(epoch:snapshot.epoch,date:log.date,kind:.lift,lift:log)) { self.draft = nil; stopRest(); message = t("watchSaved") }
    }
    @discardableResult private func enqueue(_ action: WatchAction) -> Bool {
        guard action.valid(),pending.count < 200 else { message = t("watchRejected"); return false }
        pending.append(action); guard persist() else { pending.removeAll { $0.id == action.id }; return false }; sync(); WKInterfaceDevice.current().play(.success); return true
    }
    func clear() {
        blocked = true; localMode = true; localData = WatchLocalData(); snapshot = nil; pending = []; draft = nil; stopRest()
        for transfer in WCSession.default.outstandingUserInfoTransfers { transfer.cancel() }
        persist()
    }
    func startRest(seconds: Int) async {
        stopRest(); let revision = restRevision
        restEnd = Date().addingTimeInterval(Double(min(300,max(15,seconds))))
        let end = restEnd!
        let center = UNUserNotificationCenter.current()
        let allowed = (try? await center.requestAuthorization(options:[.alert,.sound])) ?? false
        guard allowed,revision == restRevision,restEnd == end else { return }
        desiredRest = end
        guard !restWorking else { return }
        restWorking = true
        defer { restWorking = false }
        while let end = desiredRest {
            let revision = restRevision
            guard end > Date() else { return }
            let content = UNMutableNotificationContent(); content.title = t("restReady"); content.body = t("restReadyBody"); content.sound = .default
            let request = UNNotificationRequest(identifier:"pop.watchRest",content:content,trigger:UNTimeIntervalNotificationTrigger(timeInterval:max(1,end.timeIntervalSinceNow),repeats:false))
            try? await center.add(request)
            if revision == restRevision { return }
            center.removePendingNotificationRequests(withIdentifiers:["pop.watchRest"])
        }
    }
    func stopRest() {
        restRevision += 1; desiredRest = nil; restEnd = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:["pop.watchRest"])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers:["pop.watchRest"])
    }
    nonisolated func session(_ session: WCSession,activationDidCompleteWith activationState: WCSessionActivationState,error: Error?) { Task { @MainActor in self.sync(); if !self.localMode { self.requestSync() } } }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) { Task { @MainActor in self.sync(); if !self.localMode { self.requestSync() } } }
    nonisolated func session(_ session: WCSession,didReceiveApplicationContext applicationContext: [String:Any]) { Task { @MainActor in self.process(applicationContext); self.sync() } }
    nonisolated func session(_ session: WCSession,didReceiveUserInfo userInfo: [String:Any] = [:]) { Task { @MainActor in self.process(userInfo) } }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,willPresent notification: UNNotification,withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner,.sound]) }
}
