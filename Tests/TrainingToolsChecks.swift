import Foundation

@main @MainActor struct TrainingToolsChecks {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1]),strings = URL(fileURLWithPath:CommandLine.arguments[2])
        let state = AppState(storageURL:root.appendingPathComponent("tools/state.json"),translationsURL:strings)
        var profile = Profile(); profile.eligible = true; profile.trainingPlace = 1; state.finish(profile)
        let routine = CustomRoutine(name:"Push & pull",moves:[RoutineMove(exerciseID:"dbBench",sets:2,amount:10,pairNext:true),RoutineMove(exerciseID:"dbRow",sets:2,amount:12),RoutineMove(exerciseID:"gobletSquat",sets:1,amount:8)],restSeconds:90)
        precondition(routine.valid && routine.available(profile))
        var home = profile; home.trainingPlace = 0; home.homeDumbbells = false; precondition(!routine.available(home))
        var bad = routine; bad.moves[1].sets = 3; precondition(!bad.valid); bad = routine; bad.moves[2].pairNext = true; precondition(!bad.valid)
        bad = routine; bad.moves[1].exerciseID = "dbBench"; precondition(!bad.valid)
        bad = routine; bad.moves[1].pairNext = true; precondition(!bad.valid)
        bad = routine; bad.moves[0].amount = 0; precondition(!bad.valid)
        let now = Date()
        let previous = LiftSession(exerciseID:"dbBench",date:now.addingTimeInterval(-100),sets:[LiftSet(kg:20,repetitions:8),LiftSet(kg:22,repetitions:8)])
        var workout = GuidedWorkout(profile:profile,routine:routine,day:0,logs:[previous],now:now)
        precondition(workout.valid && workout.routineID == routine.id && workout.moves[0].sets[0].kg == 20 && workout.moves[0].sets[0].amount == 10 && workout.moves[1].sets[0].kg == 0)
        workout.moves[1].sets.forEach { precondition(!$0.complete) }
        for i in workout.moves.indices { for j in workout.moves[i].sets.indices { workout.moves[i].sets[j].kg = 10 } }
        precondition(workout.canConfigureSuperset && workout.configureSuperset(false) && workout.pairIndices.isEmpty)
        precondition(workout.configureSuperset(true) && workout.pairIndices == [0,1] && workout.upcomingExerciseIndex == 1)
        precondition(!workout.toggleSet(1,at:now))
        precondition(workout.toggleSet(0,at:now) && workout.index == 1 && workout.restEnd == nil)
        precondition(!workout.configureSuperset(false))
        precondition(workout.undoLatestSupersetRound() && workout.index == 0 && workout.completedSets == 0)
        precondition(workout.toggleSet(0,at:now) && workout.toggleSet(0,at:now) && workout.index == 0 && workout.restEnd == now.addingTimeInterval(90))
        precondition(!workout.canToggleSet(0) || workout.moves[0].sets[0].complete)
        precondition(workout.toggleSet(1,at:now) && workout.index == 1 && workout.restEnd == nil && workout.upcomingExerciseIndex == 2)
        precondition(!workout.canToggleSet(0))
        precondition(workout.toggleSet(1,at:now) && workout.index == 1 && workout.groupComplete && workout.nextExerciseIndex == 2)
        precondition(workout.undoLatestSupersetRound() && workout.index == 0 && workout.completedSets == 2 && workout.restEnd == nil)
        precondition(workout.toggleSet(1,at:now) && workout.toggleSet(1,at:now)); workout.index = 2
        precondition(workout.toggleSet(0,at:now) && workout.allComplete && workout.upcomingExerciseIndex == nil)
        var broken = workout; broken.moves[1].supersetGroup = nil; precondition(!broken.valid)
        let redecoded = try JSONDecoder().decode(GuidedWorkout.self,from:JSONEncoder().encode(workout)); precondition(redecoded == workout && redecoded.valid)
        print("PASS: custom routine bounds/equipment, independent prior loads, superset A/B/rest rounds, undo, invalid pairing and Codable restart")

        precondition(state.saveRoutine(routine)); precondition(state.startRoutine(routine)); precondition(!state.startRoutine(routine))
        let originalPlan = state.trainingPlan(profile,day:0).map(\.id)
        var editedTemplate = routine; editedTemplate.moves[0].amount = 15; precondition(state.saveRoutine(editedTemplate))
        precondition(state.workoutDraft!.moves[0].sets[0].amount == 10 && state.trainingPlan(profile,day:0).map(\.id) == originalPlan)
        let source = routine.moves[0].id
        let alternative = Exercise.all.first { $0.id == source }!.replacements(profile:profile,excluding:Set(routine.moves.map(\.id)))[0]
        precondition(state.replaceExercise(source:source,target:alternative.id,day:0) && state.workoutDraft!.valid && state.workoutDraft!.pairIndices == [0,1] && state.workoutDraft!.moves[0].sets.count == 2 && state.features.exerciseSwaps.isEmpty)
        state.workoutDraft = workout; state.finishWorkout()
        precondition(state.workouts.last!.allComplete && state.completions.isEmpty && state.liftLogs.count == 3)
        print("PASS: template edits preserve active snapshots, custom alternatives preserve pairs, and custom completion does not mark the default plan complete")
        let blocked = root.appendingPathComponent("blocked-tools-directory")
        try Data("file".utf8).write(to:blocked)
        let failing = AppState(storageURL:blocked.appendingPathComponent("state.json"),translationsURL:strings)
        failing.finish(profile); failing.workoutDraft = workout
        precondition(!failing.finishWorkout() && failing.workoutDraft == workout && failing.workouts.isEmpty && failing.liftLogs.isEmpty && failing.completions.isEmpty)
        precondition(!failing.lastSaveSucceeded)
        print("PASS: failed workout persistence keeps the active draft and rolls back history/completion instead of reporting success")
        let warmLegs = Preparation.steps(exerciseIDs:["gobletSquat"],coolDown:false),warmUpper = Preparation.steps(exerciseIDs:["dbBench"],coolDown:false)
        precondition(warmLegs.contains { $0.key == "prepHipHinge" } && !warmLegs.contains { $0.key == "prepShoulders" })
        precondition(warmUpper.contains { $0.key == "prepShoulders" } && !warmUpper.contains { $0.key == "prepHipHinge" })
        let cool = Preparation.steps(exerciseIDs:["dbBench","gobletSquat"],coolDown:true)
        precondition(cool.contains { $0.key == "prepLegStretch" } && cool.contains { $0.key == "prepUpperStretch" })
        let translations = try JSONDecoder().decode([String:[String:String]].self,from:Data(contentsOf:strings))
        for step in warmLegs+warmUpper+cool { precondition(step.seconds > 0 && step.seconds <= 300); for values in translations.values { precondition(values[step.key] != nil && values[step.key+"Text"] != nil) } }
        print("PASS: muscle-specific preparation, cooldown choices and every instruction in all seven languages")

        var calendar = Calendar(identifier:.gregorian); calendar.timeZone = TimeZone(identifier:"America/New_York")!
        let start = calendar.date(from:DateComponents(year:2026,month:3,day:2))!
        let day1 = calendar.date(byAdding:.day,value:1,to:start)!,day8 = calendar.date(byAdding:.day,value:8,to:start)!,day57 = calendar.date(byAdding:.day,value:57,to:start)!
        let body = [BodyRecord(date:day1,weight:80,waist:90),BodyRecord(date:day8,weight:79,waist:nil),BodyRecord(date:day57,weight:70,waist:80)]
        let firstLift = LiftSession(exerciseID:"dbBench",date:day1,sets:[LiftSet(kg:20,repetitions:8)])
        let lastLift = LiftSession(exerciseID:"dbBench",date:day8,sets:[LiftSet(kg:20,repetitions:10)])
        let painful = LiftSession(exerciseID:"dbBench",date:day8.addingTimeInterval(600),sets:[LiftSet(kg:50,repetitions:10)],pain:true)
        let report = EightWeekReport.build(start:start,exerciseID:"dbBench",body:body,lifts:[firstLift,lastLift,painful],workouts:[],now:day57,calendar:calendar)
        precondition(report.weeks.count == 8 && report.weeks[0].weight == 80 && report.weeks[1].weight == 79 && report.weeks[1].waist == nil && report.weeks[2].load == nil)
        precondition(report.firstBody!.weight == 80 && report.lastBody!.weight == 79 && report.lastLift!.sets[0].kg == 20 && report.weeks[1].repetitions == 10)
        precondition(calendar.component(.hour,from:report.weeks[1].start) == 0)
        let before = EightWeekReport.build(start:start,exerciseID:"dbBench",body:body,lifts:[firstLift,lastLift],workouts:[],now:day1,calendar:calendar)
        precondition(before.lastBody!.weight == 80 && before.weeks[1].weight == nil)
        print("PASS: 56-day reporting, DST weeks, missing metrics, future/out-of-window exclusion and painful-set filtering")

        var tools = state.trainingTools; tools.displayName = "Alice"; tools.progressStart = Calendar.current.startOfDay(for:now); state.trainingTools = tools
        precondition(state.createPartnerChallenge(now:now)); let challenge = state.trainingTools.challenges[0]
        let invite = try state.partnerEnvelope(challenge,includeProgress:false,now:now)
        precondition(invite.counts == nil && invite.valid)
        let encoded = try JSONEncoder().encode(invite),text = String(decoding:encoded,as:UTF8.self)
        for excluded in ["weight","photo","calories","foodID","profile","coordinate"] { precondition(!text.contains(excluded)) }
        let receiver = AppState(storageURL:root.appendingPathComponent("partner/state.json"),translationsURL:strings); receiver.finish(profile)
        var recipientTools = receiver.trainingTools; recipientTools.displayName = "Bob"; receiver.trainingTools = recipientTools
        try receiver.acceptPartnerEnvelope(GoalShareEnvelope.decode(encoded,now:now),now:now)
        precondition(receiver.trainingTools.challenges.count == 1 && receiver.trainingTools.challenges[0].partnerName == "Alice" && receiver.trainingTools.challenges[0].partnerCounts == nil)
        let replyTime = now.addingTimeInterval(1)
        let reply = try receiver.partnerEnvelope(receiver.trainingTools.challenges[0],includeProgress:true,now:replyTime)
        try state.acceptPartnerEnvelope(reply,now:replyTime)
        precondition(state.trainingTools.challenges[0].partnerName == "Bob" && state.trainingTools.challenges[0].partnerCounts != nil)
        do { try state.acceptPartnerEnvelope(reply,now:replyTime); preconditionFailure("duplicate update accepted") } catch GoalShareFailure.outdated { }
        do { try state.acceptPartnerEnvelope(invite,now:now); preconditionFailure("self import accepted") } catch GoalShareFailure.selfImport { }
        let wrong = GoalShareEnvelope(challengeID:challenge.id,participantID:UUID(),displayName:"Mallory",start:challenge.start,end:challenge.end,timeZone:challenge.timeZone,targets:challenge.targets,counts:nil,generatedAt:replyTime)
        do { try state.acceptPartnerEnvelope(wrong,now:replyTime); preconditionFailure("third participant replaced friend") } catch GoalShareFailure.conflict { }
        do { _ = try GoalShareEnvelope.decode(encoded,now:challenge.end); preconditionFailure("expired invitation accepted") } catch GoalShareFailure.expired { }
        do { _ = try GoalShareEnvelope.decode(Data(repeating:65,count:32769),now:now); preconditionFailure("oversize file accepted") } catch GoalShareFailure.invalid { }
        let future = GoalShareEnvelope(challengeID:challenge.id,participantID:UUID(),displayName:"Future",start:challenge.start,end:challenge.end,timeZone:challenge.timeZone,targets:challenge.targets,counts:nil,generatedAt:now.addingTimeInterval(1000))
        do { _ = try GoalShareEnvelope.decode(JSONEncoder().encode(future),now:now); preconditionFailure("future update accepted") } catch GoalShareFailure.invalid { }
        print("PASS: optional minimal friend payloads, invitation/reply, deduplication, self/third-participant rejection, expiry and bounded import")
        let reload = AppState(storageURL:root.appendingPathComponent("tools/state.json"),translationsURL:strings)
        precondition(reload.trainingTools.routines.count == 1 && reload.trainingTools.routines[0].moves[0].amount == 15 && reload.trainingTools.challenges[0].partnerName == "Bob" && reload.trainingTools.progressStart != nil)
        let password = "Training-tools-backup-42"
        let encrypted = try await state.exportBackup(password:password)
        let archive = try BackupCodec.decrypt(encrypted,password:password)
        let restored = AppState(storageURL:root.appendingPathComponent("tools-restored/state.json"),translationsURL:strings)
        try await restored.restoreBackup(restored.reviewBackup(archive))
        precondition(restored.trainingTools.valid && restored.trainingTools.routines.count == 1 && restored.trainingTools.challenges[0].partnerName == "Bob")
        restored.deleteData(); precondition(restored.trainingTools.routines.isEmpty && restored.trainingTools.challenges.isEmpty && restored.trainingTools.progressStart == nil)
        print("PASS: custom programs, progress window and friend goals persist, restore in encrypted backup and erase with local data")
    }
}
