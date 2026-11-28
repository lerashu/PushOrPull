import Foundation
import UserNotifications

@MainActor final class RestNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RestNotifier()
    private let center = UNUserNotificationCenter.current()
    private var generation = 0
    private var working = false
    private var desired: (Date,String,String)?
    func install() { center.delegate = self }
    func authorize() async -> Bool { (try? await center.requestAuthorization(options:[.alert,.sound])) ?? false }
    func cancel() {
        generation += 1; desired = nil
        center.removePendingNotificationRequests(withIdentifiers:["pop.setRest"])
        center.removeDeliveredNotifications(withIdentifiers:["pop.setRest"])
    }
    func update(_ state: AppState) {
        cancel()
        if state.restAlerts,let end = state.workoutDraft?.restEnd,end > Date() { desired = (end,state.t("restReady"),state.t("restReadyBody")) }
        guard !working else { return }
        working = true
        Task {
            defer { working = false }
            while let (end,title,body) = desired {
                let revision = generation
                let settings = await center.notificationSettings()
                if revision != generation { continue }
                guard end > Date(),[.authorized,.provisional].contains(settings.authorizationStatus) else { return }
                let content = UNMutableNotificationContent(); content.title = title; content.body = body; content.sound = .default
                let request = UNNotificationRequest(identifier:"pop.setRest",content:content,trigger:UNTimeIntervalNotificationTrigger(timeInterval:max(1,end.timeIntervalSinceNow),repeats:false))
                try? await center.add(request)
                if revision == generation { return }
                // Scheduling is serialized, so this cleanup cannot remove a newer request.
                center.removePendingNotificationRequests(withIdentifiers:["pop.setRest"])
            }
        }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,willPresent notification: UNNotification,withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner,.sound]) }
}
