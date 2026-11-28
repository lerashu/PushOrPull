import Foundation
@main struct PlusChecks {
    static func main() {
        let now = Date(),id = PlusPolicy.productID
        precondition(PlusPolicy.threeMonthTrial(free:true,months:3,count:1))
        precondition(!PlusPolicy.threeMonthTrial(free:true,months:1,count:1))
        precondition(!PlusPolicy.threeMonthTrial(free:false,months:3,count:1))
        precondition(!PlusPolicy.threeMonthTrial(free:true,months:3,count:2))
        precondition(!PlusPolicy.threeMonthTrial(free:true,months:0,count:1))
        precondition(PlusPolicy.grantsAccess(verified:true,id:id,expiration:now.addingTimeInterval(1),revoked:false,upgraded:false,now:now))
        for verified in [false,true] { for revoked in [false,true] { for upgraded in [false,true] {
            let allowed = PlusPolicy.grantsAccess(verified:verified,id:id,expiration:now.addingTimeInterval(60),revoked:revoked,upgraded:upgraded,now:now)
            precondition(allowed == (verified && !revoked && !upgraded))
        } } }
        precondition(!PlusPolicy.grantsAccess(verified:true,id:"another.product",expiration:now.addingTimeInterval(60),revoked:false,upgraded:false,now:now))
        for expiration in [nil,Optional(now),Optional(now.addingTimeInterval(-1)),Optional(Date(timeIntervalSince1970:.infinity))] {
            precondition(!PlusPolicy.grantsAccess(verified:true,id:id,expiration:expiration,revoked:false,upgraded:false,now:now))
        }
        print("PASS: exact three-month trial policy and verified product/expiry/revocation/upgrade entitlement boundaries")
    }
}
