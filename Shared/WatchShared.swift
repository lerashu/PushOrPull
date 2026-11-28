import Foundation

struct WatchMeal: Codable, Identifiable {
    var id: String { "\(day)-\(slot)" }
    let day: Int
    let slot: Int
    let recipeID: String
    let scale: Double
    var valid: Bool { (0..<7).contains(day) && (0..<4).contains(slot) && Recipe.all.contains { $0.id == recipeID } && scale.isFinite && scale > 0 && scale <= 20 }
}
struct WatchRecord: Codable, Identifiable {
    let id: String
    let kg: Double
    let repetitions: Int
    let date: Date
}
struct WatchSnapshot: Codable {
    let version: Int
    let epoch: UUID
    let active: Bool
    let updatedAt: Date
    let language: String
    let theme: String
    let summary: WidgetSnapshot?
    let calories: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let meals: [WatchMeal]
    let favorites: [String]
    let ingredients: [String:[String:String]]
    let records: [WatchRecord]
    let receipts: [String]
    var valid: Bool {
        version == 1 && ["en","tr","ru","ar","es","it","az"].contains(language) && ["system","light","dark"].contains(theme) &&
        [calories,protein,carbs,fat].allSatisfy { $0.isFinite && $0 >= 0 && $0 < 10000 } &&
        meals.count <= 28 && meals.allSatisfy(\.valid) && favorites.count <= Recipe.all.count &&
        favorites.allSatisfy { id in Recipe.all.contains { $0.id == id } } && IngredientOptions.valid(ingredients) &&
        records.count <= Exercise.all.count && records.allSatisfy { record in record.kg.isFinite && record.kg > 0 && record.kg <= 500 && (1...50).contains(record.repetitions) && Exercise.all.contains { exercise in exercise.id == record.id && exercise.weighted } } &&
        receipts.count <= 2000 && (summary?.valid ?? !active)
    }
}
struct WatchAction: Codable, Identifiable {
    enum Kind: String, Codable { case water, lift }
    var id = UUID()
    let epoch: UUID
    let date: Date
    let kind: Kind
    var ml: Int? = nil
    var lift: LiftSession? = nil
    func valid(now: Date = Date()) -> Bool {
        guard date <= now.addingTimeInterval(60), now.timeIntervalSince(date) <= 7*86400 else { return false }
        switch kind {
        case .water: return lift == nil && (1...3000).contains(ml ?? 0)
        case .lift:
            guard ml == nil,let lift, lift.valid, abs(lift.date.timeIntervalSince(date)) < 1 else { return false }
            return Exercise.all.contains { $0.id == lift.exerciseID && $0.weighted }
        }
    }
}
struct WatchReply: Codable {
    let id: UUID
    let accepted: Bool
    let snapshot: WatchSnapshot
}

// Standalone Watch records remain local; connecting a phone never silently merges profiles.
struct WatchLocalData: Codable {
    var waterGoal = 2000
    var waterEntries: [WaterEntry] = []
    var liftLogs: [LiftSession] = []
    var favorites: Set<String> = []
    var valid: Bool {
        (500...6000).contains(waterGoal) && waterEntries.count <= 5000 && waterEntries.allSatisfy(\.valid) && liftLogs.count <= 2000 &&
        liftLogs.allSatisfy { log in log.valid && Exercise.all.contains { $0.id == log.exerciseID && $0.weighted } } &&
        favorites.count <= Recipe.all.count && favorites.allSatisfy { id in Recipe.all.contains { $0.id == id } }
    }
    func water(on date: Date = Date(),calendar: Calendar = .current) -> Int { waterEntries.filter { calendar.isDate($0.date,inSameDayAs:date) }.reduce(0) { $0 + $1.ml } }
    mutating func addWater(_ ml: Int,now: Date = Date()) -> Bool {
        let entry = WaterEntry(date:now,ml:ml)
        guard entry.valid,now <= Date(),water(on:now)+ml <= 10000 else { return false }
        waterEntries.removeAll { now.timeIntervalSince($0.date) > 365*86400 }
        guard waterEntries.count < 5000 else { return false }
        waterEntries.append(entry); return true
    }
    mutating func addLift(_ log: LiftSession,now: Date = Date()) -> Bool {
        guard log.valid,log.date <= now,Exercise.all.contains(where:{ $0.id == log.exerciseID && $0.weighted }) else { return false }
        if liftLogs.contains(where:{ $0.id == log.id }) { return true }
        guard liftLogs.count < 2000 else { return false }
        liftLogs.append(log); return true
    }
}
