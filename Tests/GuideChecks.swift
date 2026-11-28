import Foundation
@main struct GuideChecks {
    static func main() throws {
        var profile = Profile()
        profile.trainingPlace = 1
        let date = Date(timeIntervalSince1970:1_700_000_000)
        let draft = GuidedWorkout(profile:profile,day:0,logs:[],now:date)
        precondition(draft.valid && draft.completedSets == 0 && !draft.allComplete)
        var resting = draft;resting.restEnd = date.addingTimeInterval(60)
        precondition(resting.remainingRest(at:date) == 60)
        precondition(resting.remainingRest(at:date.addingTimeInterval(25)) == 35)
        precondition(resting.remainingRest(at:date.addingTimeInterval(90)) == 0)
        let decoded = try JSONDecoder().decode(GuidedWorkout.self,from:JSONEncoder().encode(resting))
        precondition(decoded == resting)
        precondition(Exercise.all.first { $0.id == "walk" }!.guidedAmount == 1200)
        precondition(Exercise.all.first { $0.id == "elliptical" }!.guidedAmount == 900)
        let weighted = Exercise.all.first { $0.weighted }!
        precondition(!GuidedSet(kg:0,amount:10).valid(for:weighted))
        precondition(GuidedSet(kg:20,amount:10).valid(for:weighted))
        var bad = draft;bad.index = 999;precondition(!bad.valid)
        bad = draft;bad.moves[0].sets[0].kg = .nan;precondition(!bad.valid)
        precondition(BodyRecord(weight:75,waist:80).valid)
        precondition(!BodyRecord(weight:75,waist:0).valid)
        precondition(!BodyRecord(weight:75,photo:"../private.jpg").valid)
        for location in 0...1 {
            for type in 0...2 {
                profile.trainingPlace = location;profile.training = type
                for day in Exercise.trainingDays(profile) {
                    let plan = GuidedWorkout(profile:profile,day:day,logs:[])
                    precondition(plan.valid && !plan.moves.isEmpty)
                    precondition(plan.moves.allSatisfy { move in Exercise.all.first { $0.id == move.exerciseID }!.available(for:profile) })
                }
            }
        }
        print("PASS: guided plans, set validation, rest deadlines, Codable resume, invalid indices and private photo path validation")
    }
}
