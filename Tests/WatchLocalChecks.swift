import Foundation
@main struct LocalChecks {
    static func main() throws {
        var local = WatchLocalData()
        precondition(local.valid && local.water() == 0 && local.liftLogs.isEmpty && local.favorites.isEmpty)
        precondition(local.addWater(250) && local.addWater(500) && local.water() == 750)
        precondition(!local.addWater(-1) && !local.addWater(3001) && !local.addWater(250,now:Date().addingTimeInterval(60)))
        for _ in 0..<3 { precondition(local.addWater(3000)) }
        precondition(local.water() == 9750 && !local.addWater(500))
        var calendar = Calendar(identifier:.gregorian); calendar.timeZone = TimeZone(secondsFromGMT:0)!
        let tomorrow = calendar.date(byAdding:.day,value:1,to:Date())!
        precondition(local.water(on:tomorrow,calendar:calendar) == 0)
        let log = LiftSession(exerciseID:"benchPress",sets:[LiftSet(kg:20,repetitions:10)])
        precondition(local.addLift(log) && local.addLift(log) && local.liftLogs.count == 1)
        precondition(!local.addLift(LiftSession(exerciseID:"unknown",sets:[LiftSet()])))
        precondition(!local.addLift(LiftSession(exerciseID:"pushup",sets:[LiftSet()])))
        precondition(!local.addLift(LiftSession(exerciseID:"benchPress",date:Date().addingTimeInterval(60),sets:[LiftSet()])))
        local.favorites = ["chickenBowl"]
        let data = try JSONEncoder().encode(local)
        let restored = try JSONDecoder().decode(WatchLocalData.self,from:data)
        precondition(restored.valid && restored.water() == 9750 && restored.liftLogs == [log] && restored.favorites == ["chickenBowl"])
        precondition(PersonalRecord.records(restored.liftLogs).first?.kg == 20)
        local.waterGoal = 6001; precondition(!local.valid)
        local.waterGoal = 2000; local.favorites.insert("unknown"); precondition(!local.valid)
        print("PASS: standalone Watch starts empty without a phone, water/day/limits, weighted-set deduplication, favorites, records and Codable restart")
    }
}
