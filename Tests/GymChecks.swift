import Foundation
import MapKit
import CoreLocation
@main struct GymChecks {
    static func main() {
        let origin = CLLocation(latitude:40.4093,longitude:49.8671)
        func gym(_ name: String,_ latitude: Double,_ longitude: Double) -> MKMapItem {
            let item = MKMapItem(placemark:MKPlacemark(coordinate:CLLocationCoordinate2D(latitude:latitude,longitude:longitude)))
            item.name = name
            return item
        }
        let near = gym("Near",40.4100,49.8671)
        let middle = gym("Middle",40.4200,49.8671)
        let far = gym("Outside",41,49.8671)
        let results = NearbyGym.ranked([far,middle,near,near],origin:origin,radius:5000)
        precondition(results.map { $0.item.name! } == ["Near","Middle"])
        precondition(results[0].meters < results[1].meters)
        precondition(results.allSatisfy { $0.meters <= 5000 })
        precondition(NearbyGym.ranked([near],origin:origin,radius:0).isEmpty)
        precondition(NearbyGym.ranked([near],origin:origin,radius:.nan).isEmpty)
        precondition(NearbyGym.ranked([],origin:origin,radius:5000).isEmpty)
        precondition(NearbyGym.ranked([near,middle],origin:origin,radius:100).count == 1)
        print("PASS: gym distance ordering, duplicates, radius boundaries, invalid radius and empty results")
    }
}
