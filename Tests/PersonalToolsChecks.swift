import Foundation
@main @MainActor struct PersonalToolsChecks {
    static func main() async throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[1]), strings = URL(fileURLWithPath:CommandLine.arguments[2])
        var layout = HomeLayout(); precondition(layout.valid && layout.visible.count == 15)
        layout.order.reverse(); layout.hidden = [.plus,.partner]; precondition(layout.valid && !layout.visible.contains(.plus))
        var invalidLayout = layout; invalidLayout.order[0] = invalidLayout.order[1]; precondition(!invalidLayout.valid)
        invalidLayout = layout; invalidLayout.hidden = Set(HomeCard.allCases); precondition(!invalidLayout.valid)
        var note = ExerciseSetupNote(seat:"3",grip:"Neutral",angle:"30°",text:"Adjust before starting")
        precondition(note.valid && !note.empty && ExerciseSetupNote().empty)
        note.text = String(repeating:"A",count:1001); precondition(!note.valid)
        print("PASS: home card ordering/visibility constraints and exercise note limits")
        let now = Date().addingTimeInterval(-60), segment = UUID()
        let a = WalkPoint(latitude:40,longitude:49,date:now,segment:segment)
        let b = WalkPoint(latitude:40.0001,longitude:49,date:now.addingTimeInterval(10),segment:segment)
        precondition(b.follows(a) && abs(a.distance(to:b)-11.1195) < 0.1)
        var jump = b; jump.latitude += 1; precondition(!jump.follows(a))
        var duplicate = b; duplicate.date = a.date; precondition(!duplicate.follows(a))
        var gap = b; gap.date = now.addingTimeInterval(21); precondition(!gap.follows(a))
        var pause = b; pause.segment = UUID(); precondition(!pause.follows(a))
        var wrong = b; wrong.latitude = .nan; precondition(!wrong.valid)
        var route = WalkRoute(date:now,seconds:10,points:[a,b]); precondition(route.valid && route.pace != nil && route.segments.count == 1)
        let c = WalkPoint(latitude:40.001,longitude:49,date:now.addingTimeInterval(40),segment:UUID())
        let d = WalkPoint(latitude:40.0011,longitude:49,date:now.addingTimeInterval(50),segment:c.segment)
        route = WalkRoute(date:now,seconds:20,points:[a,b,c,d])
        precondition(route.valid && route.segments.count == 2 && abs(route.meters-22.239) < 0.1)
        let decoded = try JSONDecoder().decode(WalkRoute.self,from:JSONEncoder().encode(route)); precondition(decoded == route)
        var changed = decoded; changed.points.removeLast(); precondition(abs(changed.meters-11.1195)<0.1)
        var bad = route; bad.seconds = .infinity; precondition(!bad.valid)
        bad = route; bad.points[0] = wrong; precondition(!bad.valid)
        precondition(!WalkRoute(date:now,seconds:10,points:[a]).valid)
        print("PASS: GPS distance/pace, rejection of jumps/duplicates/gaps, pause segments and validated route decoding")
        let file = root.appendingPathComponent("personal/state.json")
        let state = AppState(storageURL:file,translationsURL:strings)
        precondition(state.executeShortcut(.logWater) == nil)
        var profile = Profile(); profile.eligible = true; profile.days = 7; state.finish(profile)
        var tools = state.personalTools; tools.home = layout
        tools.notes["dbBench"] = ExerciseSetupNote(seat:"3",grip:"Neutral",angle:"30°",text:"Saved setup")
        tools.routes = [route]; precondition(state.savePersonalTools(tools))
        var badTools = tools; badTools.notes["unknown"] = ExerciseSetupNote(); precondition(!state.savePersonalTools(badTools))
        badTools = tools; badTools.routes = [route,route]; precondition(!state.savePersonalTools(badTools))
        badTools = tools; badTools.routes = Array(repeating:route,count:101); precondition(!state.savePersonalTools(badTools))
        precondition(state.executeShortcut(.logWater) == .water && state.waterTotal() == 250)
        precondition(state.executeShortcut(.startWorkout) == .workout)
        let draftID = state.workoutDraft!.id
        precondition(state.executeShortcut(.startWorkout) == .workout && state.workoutDraft!.id == draftID)
        state.workoutDraft = nil
        profile.days = 1; state.profile = profile
        let calendar = Calendar.current
        let today = calendar.startOfDay(for:Date())
        let rest = (0..<7).map { calendar.date(byAdding:.day,value:-$0,to:today)! }.first { date in !state.trainingDays(profile,now:date).contains((calendar.component(.weekday,from:date)+5)%7) }!
        precondition(state.executeShortcut(.startWorkout,now:rest) == .training && state.workoutDraft == nil)
        let reload = AppState(storageURL:file,translationsURL:strings)
        precondition(reload.personalTools.home == layout && reload.personalTools.notes["dbBench"]?.seat == "3" && reload.personalTools.routes == [route])
        let data = try JSONSerialization.jsonObject(with:Data(contentsOf:file)) as! [String:Any]
        var old = data; var features = old["features"] as! [String:Any]; features.removeValue(forKey:"personalTools"); old["features"] = features
        let legacy = root.appendingPathComponent("personal/legacy.json"); try JSONSerialization.data(withJSONObject:old).write(to:legacy)
        let migrated = AppState(storageURL:legacy,translationsURL:strings); precondition(migrated.personalTools.home == HomeLayout() && migrated.profile != nil)
        let archive = try BackupCodec.decrypt(await state.exportBackup(password:"Personal-tools-backup-42"),password:"Personal-tools-backup-42")
        let restored = AppState(storageURL:root.appendingPathComponent("personal-restored/state.json"),translationsURL:strings)
        try await restored.restoreBackup(restored.reviewBackup(archive))
        precondition(restored.personalTools.routes == [route] && restored.personalTools.notes == tools.notes)
        restored.deleteData(); precondition(restored.personalTools.routes.isEmpty && restored.personalTools.notes.isEmpty && restored.personalTools.home == HomeLayout())
        print("PASS: personal layout/notes/routes persistence, legacy migration, encrypted backup/deletion and shortcut water/start/resume/rest-day behavior")
        let blocked = root.appendingPathComponent("blocked-personal"); try Data("file".utf8).write(to:blocked)
        let failing = AppState(storageURL:blocked.appendingPathComponent("state.json"),translationsURL:strings); failing.profile = profile
        precondition(!failing.savePersonalTools(tools) && failing.personalTools.routes.isEmpty)
        precondition(failing.executeShortcut(.logWater) == nil && failing.waterEntries.isEmpty)
        print("PASS: failed writes roll back personal data and shortcut water entries")
    }
}
