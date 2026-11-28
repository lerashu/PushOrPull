import Foundation

enum Movement: String, CaseIterable {
    case squat, lunge, push, wallPush, plank, sidePlank, bridge, calf, deadBug, birdDog, hinge, press, machinePress, row, overhead, raise, curl, tricepsExtend, legPress, legCurl, legExtension, pulldown, pushdown, facePull, walk, bike, elliptical
}
extension Exercise {
    var movement: Movement {
        switch id {
        case "squat","gobletSquat","barbellSquat": return .squat
        case "lunge","reverseLunge","dbLunge": return .lunge
        case "pushup": return .push
        case "wallPushup": return .wallPush
        case "plank": return .plank
        case "sidePlank": return .sidePlank
        case "gluteBridge": return .bridge
        case "calfRaise": return .calf
        case "deadBug": return .deadBug
        case "birdDog": return .birdDog
        case "dbRDL","barbellRDL": return .hinge
        case "chestPress": return .machinePress
        case "dbBench","floorPress","benchPress": return .press
        case "dbRow","seatedRow": return .row
        case "shoulderPress": return .overhead
        case "lateralRaise": return .raise
        case "bicepsCurl","hammerCurl": return .curl
        case "tricepsExtension": return .tricepsExtend
        case "legPress": return .legPress
        case "legCurl": return .legCurl
        case "legExtension": return .legExtension
        case "latPulldown": return .pulldown
        case "tricepsPushdown": return .pushdown
        case "facePull": return .facePull
        case "bike": return .bike
        case "elliptical": return .elliptical
        default: return .walk
        }
    }
    var variationKey: String? {
        switch id {
        case "floorPress": return "variationFloor"
        case "dbBench","benchPress": return "variationBench"
        case "gobletSquat": return "variationGoblet"
        case "barbellSquat": return "variationBarSquat"
        case "hammerCurl": return "variationHammer"
        case "reverseLunge": return "variationReverse"
        case "dbRow": return "variationDBRow"
        case "seatedRow": return "variationSeatedRow"
        default: return nil
        }
    }
}
struct SupplementInfo: Identifiable {
    let id: String
    let source: String
    static let all = [
        SupplementInfo(id:"proteinInfo",source:"https://ods.od.nih.gov/factsheets/ExerciseAndAthleticPerformance-Consumer/"),
        SupplementInfo(id:"creatineInfo",source:"https://pmc.ncbi.nlm.nih.gov/articles/PMC5469049/"),
        SupplementInfo(id:"caffeineInfo",source:"https://www.fda.gov/consumers/consumer-updates/spilling-beans-how-much-caffeine-too-much")
    ]
}

extension Exercise {
    var replacementPattern: String {
        switch movement {
        case .squat,.lunge,.legPress: return "knee"
        case .bridge,.hinge: return "hip"
        case .push,.wallPush,.press,.machinePress: return "chest"
        case .plank,.sidePlank: return "isometricCore"
        default: return movement.rawValue
        }
    }
    func replacements(profile: Profile,excluding: Set<String> = []) -> [Exercise] {
        Exercise.all.filter { $0.id != id && !excluding.contains($0.id) && $0.available(for:profile) && $0.muscle == muscle && $0.replacementPattern == replacementPattern && $0.timed == timed }
    }
}
