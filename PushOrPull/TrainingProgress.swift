import Foundation

struct LiftSet: Codable, Identifiable, Equatable {
    var id = UUID()
    var kg: Double = 10
    var repetitions = 10
    var reserve = 2
    var valid: Bool { kg.isFinite && kg > 0 && kg <= 500 && (1...50).contains(repetitions) && (0...10).contains(reserve) }
}
struct LiftSession: Codable, Identifiable, Equatable {
    var id = UUID()
    var exerciseID: String
    var date = Date()
    var sets: [LiftSet]
    var goodTechnique = true
    var pain = false
    var loadIncrement = 0.5
    var valid: Bool { (1...10).contains(sets.count) && sets.allSatisfy(\.valid) && loadIncrement.isFinite && loadIncrement > 0 && loadIncrement <= 20 }
}
struct LoadReview {
    enum Action: String { case needLogs, holdLoad, increaseLoad, reduceLoad, stopForPain, restartLight, bodyweightOnly }
    let action: Action
    let reasonKey: String
    let suggestedKG: Double?
    let weekStart: Date
}
enum Progression {
    static func review(_ exercise: Exercise, logs: [LiftSession],now: Date = Date(),calendar: Calendar = .current) -> LoadReview {
        let week = calendar.dateInterval(of:.weekOfYear,for:now)?.start ?? calendar.startOfDay(for:now)
        func result(_ action: LoadReview.Action,_ reason: String,_ kg: Double? = nil) -> LoadReview { LoadReview(action:action,reasonKey:reason,suggestedKG:kg,weekStart:week) }
        guard exercise.weighted else { return result(.bodyweightOnly,"reasonBodyweight") }
        // Count at most one session per calendar day; partial/future/invalid logs never qualify for an increase.
        let all = logs.filter { $0.exerciseID == exercise.id && $0.valid && $0.date <= now }.sorted { $0.date > $1.date }
        guard let latest = all.first else { return result(.needLogs,"reasonNeedLogs") }
        if latest.pain { return result(.stopForPain,"reasonPain") }
        guard let cutoff = calendar.date(byAdding:.day,value:-21,to:now), latest.date >= cutoff else { return result(.restartLight,"reasonStale") }
        if all.contains(where:{ $0.pain && now.timeIntervalSince($0.date) < 7*86400 }) { return result(.stopForPain,"reasonPain") }
        let lower = exercise.repRange.lowerBound, upper = exercise.repRange.upperBound
        let base = latest.sets.map(\.kg).min() ?? 0
        func reduced() -> Double? {
            let next = floor(base * 0.95 / latest.loadIncrement) * latest.loadIncrement
            return next >= base * 0.90 && next < base ? next : nil
        }
        if !latest.goodTechnique || latest.sets.contains(where:{ $0.repetitions < lower || $0.reserve == 0 }) {
            return result(.reduceLoad,"reasonHard",reduced())
        }
        var days = Set<Date>()
        let recent = all.filter { $0.date >= cutoff && days.insert(calendar.startOfDay(for:$0.date)).inserted }
        guard recent.count >= 2 else { return result(.needLogs,"reasonNeedLogs") }
        let pair = Array(recent.prefix(2))
        guard !pair.contains(where: { $0.pain }) else { return result(.holdLoad,"reasonPreviousPain") }
        let sameLoad = pair.allSatisfy { session in
            session.sets.count >= exercise.sets && session.sets.allSatisfy { abs($0.kg - base) < 0.001 }
        }
        let ready = pair.allSatisfy { $0.goodTechnique && $0.sets.allSatisfy { $0.repetitions >= upper + 2 && $0.reserve >= 2 } }
        guard sameLoad && ready else { return result(.holdLoad,"reasonHold") }
        // Conservative double progression: only one available increment, bounded by 10%.
        let next = base + latest.loadIncrement
        guard next <= base * 1.10 + 0.0001 else { return result(.holdLoad,"reasonIncrement") }
        return result(.increaseLoad,"reasonIncrease",next)
    }
}
extension Exercise {
    var repRange: ClosedRange<Int> {
        let values = reps.components(separatedBy:CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        return (values.first ?? 8)...(values.last ?? 12)
    }
}

struct BodyRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var weight: Double
    var waist: Double?
    var photo: String?
    var valid: Bool {
        weight.isFinite && (35...250).contains(weight) &&
        (waist == nil || (waist!.isFinite && (35...200).contains(waist!))) &&
        (photo == nil || (photo! == id.uuidString + ".jpg"))
    }
}
struct GuidedSet: Codable, Identifiable, Equatable {
    var id = UUID()
    var kg = 0.0
    var amount = 10
    var reserve = 2
    var complete = false
    func valid(for exercise: Exercise) -> Bool {
        kg.isFinite && (0...500).contains(kg) && (!exercise.weighted || kg > 0) &&
        (1...(exercise.timed ? 7200:(exercise.weighted ? 50:200))).contains(amount) && (0...10).contains(reserve)
    }
}
extension Exercise {
    var timed: Bool { muscle == .cardio || ["plank","sidePlank"].contains(id) }
    var guidedAmount: Int {
        guard timed else { return repRange.lowerBound }
        let lower = Int(reps.prefix { $0.isNumber }) ?? 20
        return muscle == .cardio ? lower * 60:lower
    }
}
struct GuidedMove: Codable, Identifiable, Equatable {
    var id: String { exerciseID }
    let exerciseID: String
    var sets: [GuidedSet]
    var pain = false
    var goodTechnique = true
    var sourceID: String? = nil
    var supersetGroup: UUID? = nil
}
struct GuidedWorkout: Codable, Identifiable, Equatable {
    var budgetMinutes: Int? = nil
    var id = UUID()
    var routineID: UUID? = nil
    var routineName: String? = nil
    var started = Date()
    var finished: Date?
    let day: Int
    var moves: [GuidedMove]
    var index = 0
    var restSeconds = 60
    var restEnd: Date?
    var completedSets: Int { moves.reduce(0) { $0 + $1.sets.filter(\.complete).count } }
    var plannedSets: Int { moves.reduce(0) { $0 + $1.sets.count } }
    var allComplete: Bool { completedSets == plannedSets && plannedSets > 0 }
    var valid: Bool {
        (budgetMinutes == nil || [15,25,35,45,60].contains(budgetMinutes!)) && validSupersets && (routineName == nil || routineName!.count <= 80) && (0..<7).contains(day) && !moves.isEmpty && Set(moves.map(\.exerciseID)).count == moves.count &&
        moves.indices.contains(index) && (15...300).contains(restSeconds) && moves.allSatisfy { move in
            guard let exercise = Exercise.all.first(where:{ $0.id == move.exerciseID }), move.sourceID == nil || Exercise.all.contains(where:{ $0.id == move.sourceID }) else { return false }
            return (1...10).contains(move.sets.count) && move.sets.allSatisfy { $0.kg.isFinite && (0...500).contains($0.kg) && (1...(exercise.timed ? 7200:(exercise.weighted ? 50:200))).contains($0.amount) && (0...10).contains($0.reserve) && (!$0.complete || $0.valid(for:exercise)) }
        }
    }
    init(profile: Profile,day: Int,logs: [LiftSession],now: Date = Date(),exercises: [Exercise]? = nil) {
        self.day = day; started = now
        moves = (exercises ?? Exercise.plan(profile,day:day)).map { exercise in
            let previous = logs.filter { $0.exerciseID == exercise.id && $0.valid && $0.date <= now }.max { $0.date < $1.date }
            return GuidedMove(exerciseID:exercise.id,sets:(0..<exercise.sets).map { index in
                let last = previous?.sets.indices.contains(index) == true ? previous?.sets[index]:nil
                return GuidedSet(kg:last?.kg ?? 0,amount:exercise.guidedAmount)
            })
        }
    }
    func remainingRest(at date: Date) -> Int {
        let seconds = restEnd?.timeIntervalSince(date) ?? 0
        guard seconds.isFinite else { return 0 }
        return Int(max(0,min(300,ceil(seconds))))
    }
}


extension GuidedWorkout {
    func lighter() -> GuidedWorkout {
        var draft = self
        for index in draft.moves.indices {
            draft.moves[index].sets = Array(draft.moves[index].sets.prefix(max(1,draft.moves[index].sets.count / 2)))
            if let exercise = Exercise.all.first(where:{ $0.id == draft.moves[index].exerciseID }), exercise.timed {
                draft.moves[index].sets[0].amount = max(1,draft.moves[index].sets[0].amount / 2)
            }
        }
        return draft
    }
}


extension GuidedWorkout {
    var validSupersets: Bool {
        let groups = Set(moves.compactMap(\.supersetGroup))
        return groups.allSatisfy { group in
            let indices = moves.indices.filter { moves[$0].supersetGroup == group }
            guard indices.count == 2,indices[1] == indices[0]+1,moves[indices[0]].sets.count == moves[indices[1]].sets.count else { return false }
            return indices.allSatisfy { position in Exercise.all.contains { $0.id == moves[position].exerciseID && $0.muscle != .cardio } }
        }
    }
    var pairIndices: [Int] {
        guard moves.indices.contains(index),let group = moves[index].supersetGroup else { return [] }
        return moves.indices.filter { moves[$0].supersetGroup == group }
    }
    var nextExerciseIndex: Int? {
        let current = pairIndices.isEmpty ? index:(pairIndices.last ?? index)
        return current+1 < moves.count ? current+1:nil
    }
    var upcomingExerciseIndex: Int? {
        let pair = pairIndices
        guard pair.count == 2,!groupComplete else { return nextExerciseIndex }
        if index == pair[0] { return pair[1] }
        return moves[pair[0]].sets.allSatisfy(\.complete) ? nextExerciseIndex:pair[0]
    }
    var groupComplete: Bool {
        let indices = pairIndices.isEmpty ? [index]:pairIndices
        return indices.allSatisfy { moves[$0].sets.allSatisfy(\.complete) && !moves[$0].pain }
    }
    func canToggleSet(_ number: Int) -> Bool {
        guard validSupersets,moves.indices.contains(index),moves[index].sets.indices.contains(number),let exercise = Exercise.all.first(where:{ $0.id == moves[index].id }) else { return false }
        if pairIndices.isEmpty { return moves[index].sets[number].complete || (!moves[index].pain && moves[index].sets[number].valid(for:exercise)) }
        let pair = pairIndices; guard pair.count == 2,!pair.contains(where:{ moves[$0].pain }) else { return false }
        if moves[index].sets[number].complete { return !pair.contains { moves[$0].sets.dropFirst(number+1).contains(where: \.complete) } }
        guard moves[index].sets.firstIndex(where:{ !$0.complete }) == number else { return false }
        if index == pair[0] { return !moves[pair[1]].sets[number].complete }
        return moves[pair[0]].sets[number].complete
    }
    @discardableResult mutating func toggleSet(_ number: Int,at now: Date = Date()) -> Bool {
        guard valid,canToggleSet(number),let exercise = Exercise.all.first(where:{ $0.id == moves[index].id }) else { return false }
        let pair = pairIndices
        if moves[index].sets[number].complete {
            moves[index].sets[number].complete = false; restEnd = nil
            if !pair.isEmpty { for position in pair { moves[position].sets[number].complete = false }; index = pair[0] }
            return true
        }
        guard moves[index].sets[number].valid(for:exercise),!moves[index].pain else { return false }
        moves[index].sets[number].complete = true
        if pair.count == 2 {
            if index == pair[0] { index = pair[1]; restEnd = nil }
            else { restEnd = now.addingTimeInterval(Double(restSeconds)); if !moves[pair[0]].sets.allSatisfy(\.complete) { index = pair[0] } }
        } else { restEnd = now.addingTimeInterval(Double(restSeconds)) }
        return true
    }
    init(profile: Profile,routine: CustomRoutine,day: Int,logs: [LiftSession],now: Date = Date()) {
        self.init(profile:profile,day:day,logs:logs,now:now,exercises:routine.moves.compactMap { move in Exercise.all.first { $0.id == move.id } })
        routineID = routine.id; routineName = routine.name; restSeconds = routine.restSeconds
        for position in routine.moves.indices {
            let move = routine.moves[position],existing = moves[position].sets
            moves[position].sets = (0..<move.sets).map { i in GuidedSet(kg:existing.indices.contains(i) ? existing[i].kg:0,amount:move.amount) }
            if move.pairNext { let group = UUID(); moves[position].supersetGroup = group; moves[position+1].supersetGroup = group }
        }
    }
}


extension GuidedWorkout {
    var canConfigureSuperset: Bool {
        guard valid,moves.indices.contains(index) else { return false }
        let pair = pairIndices
        if !pair.isEmpty { return pair.count == 2 && pair.allSatisfy { !moves[$0].sets.contains(where: \.complete) } }
        guard index+1 < moves.count,moves[index+1].supersetGroup == nil,moves[index].sets.count == moves[index+1].sets.count else { return false }
        return [index,index+1].allSatisfy { position in !moves[position].sets.contains(where: \.complete) && Exercise.all.contains { $0.id == moves[position].id && $0.muscle != .cardio } }
    }
    @discardableResult mutating func configureSuperset(_ enabled: Bool) -> Bool {
        guard canConfigureSuperset else { return false }
        let pair = pairIndices
        if enabled {
            guard pair.isEmpty else { return true }; let group = UUID(); moves[index].supersetGroup = group; moves[index+1].supersetGroup = group
        } else { for position in pair { moves[position].supersetGroup = nil } }
        restEnd = nil; return true
    }
    @discardableResult mutating func undoLatestSupersetRound() -> Bool {
        let pair = pairIndices
        guard valid,pair.count == 2,let number = moves[pair[0]].sets.indices.last(where:{ moves[pair[0]].sets[$0].complete || moves[pair[1]].sets[$0].complete }) else { return false }
        for position in pair { moves[position].sets[number].complete = false }; index = pair[0]; restEnd = nil; return true
    }
}
