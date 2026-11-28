import Foundation

enum WidgetRoute: String, Identifiable { case water, training, workout; var id: String { rawValue } }
struct WidgetDay: Codable, Equatable {
    let date: Date
    let water: Int
    let waterGoal: Int
    let exerciseIDs: [String]
    let completed: Bool
    var valid: Bool { date.timeIntervalSince1970.isFinite && (0...10000).contains(water) && (500...6000).contains(waterGoal) && exerciseIDs.count <= 50 && exerciseIDs.allSatisfy { !$0.isEmpty && $0.count < 80 } }
}
struct WidgetSnapshot: Codable, Equatable {
    let updatedAt: Date
    let language: String
    let theme: String
    let timeZone: String
    let days: [WidgetDay]
    var valid: Bool { updatedAt.timeIntervalSince1970.isFinite && ["en","tr","ru","ar","es","it","az"].contains(language) && ["system","dark","light"].contains(theme) && TimeZone(identifier:timeZone) != nil && (1...7).contains(days.count) && days.allSatisfy(\.valid) }
    func day(at date: Date,calendar: Calendar = .current) -> WidgetDay? {
        guard valid, calendar.timeZone.identifier == timeZone else { return nil }
        return days.first { calendar.isDate($0.date,inSameDayAs:date) }
    }
}
enum SharedWidgetStore {
    static let kind = "PushOrPullDailyWidget"
    static var group: String { Bundle.main.object(forInfoDictionaryKey:"PushOrPullAppGroup") as? String ?? "group.com.pushorpull.app" }
    static var fileURL: URL? {
        #if os(iOS)
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:group)?.appendingPathComponent("Widget/daily.json")
        #else
        return nil
        #endif
    }
    static func read(from url: URL?) -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf:url),data.count < 100_000,
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self,from:data),snapshot.valid else { return nil }
        return snapshot
    }
    @discardableResult static func write(_ snapshot: WidgetSnapshot,to url: URL?) -> Bool {
        guard let url,snapshot.valid else { return false }
        do {
            try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            var folder = url.deletingLastPathComponent();var values = URLResourceValues();values.isExcludedFromBackup = true;try folder.setResourceValues(values)
            try JSONEncoder().encode(snapshot).write(to:url,options:[.atomic,.completeFileProtection])
            return true
        } catch { return false }
    }
    static func clear(at url: URL?) { if let url { try? FileManager.default.removeItem(at:url) } }
}
