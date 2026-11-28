import SwiftUI
import CoreLocation
import MapKit

struct NearbyGym: Identifiable {
    let item: MKMapItem
    let meters: CLLocationDistance
    var id: String { "\(item.name ?? "")|\(item.placemark.coordinate.latitude)|\(item.placemark.coordinate.longitude)" }
    static func ranked(_ items: [MKMapItem],origin: CLLocation,radius: Double) -> [NearbyGym] {
        guard radius.isFinite, radius > 0, CLLocationCoordinate2DIsValid(origin.coordinate) else { return [] }
        var seen = Set<String>()
        return items.compactMap { item -> NearbyGym? in
            guard let location = item.placemark.location, CLLocationCoordinate2DIsValid(location.coordinate) else { return nil }
            let gym = NearbyGym(item:item,meters:origin.distance(from:location))
            guard gym.meters.isFinite, gym.meters <= radius, seen.insert(gym.id).inserted else { return nil }
            return gym
        }.sorted { $0.meters == $1.meters ? $0.id < $1.id : $0.meters < $1.meters }
    }
    var address: String { [item.placemark.thoroughfare,item.placemark.subThoroughfare,item.placemark.locality].compactMap { $0 }.joined(separator:", ") }
}

@MainActor final class GymFinder: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var gyms: [NearbyGym] = []
    @Published private(set) var locating = false
    @Published private(set) var searching = false
    @Published private(set) var statusKey = "gymIntro"
    @Published private(set) var denied = false
    @Published private(set) var origin: CLLocation?
    @Published var radius = 5000.0
    private let manager = CLLocationManager()
    private var activeSearch: MKLocalSearch?
    private var work: Task<Void,Never>?
    private var timeout: Task<Void,Never>?
    private var requestID = UUID()
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }
    func locate() {
        stop()
        origin = nil; gyms = []
        denied = false
        guard CLLocationManager.locationServicesEnabled() else { statusKey = "locationDisabled"; denied = true; return }
        locating = true; statusKey = "locating"
        timeout = Task { [weak self] in
            try? await Task.sleep(for:.seconds(30))
            guard !Task.isCancelled, let self, self.locating else { return }
            self.locating = false; self.statusKey = "locationError"
        }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .denied, .restricted: locating = false; denied = true; statusKey = "locationDenied"; timeout?.cancel()
        @unknown default: locating = false; statusKey = "locationError"; timeout?.cancel()
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            stop(); origin = nil; gyms = []; denied = true; statusKey = "locationDenied"
        } else if locating && (manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways) {
            manager.requestLocation()
        }
    }
    func locationManager(_ manager: CLLocationManager,didUpdateLocations locations: [CLLocation]) {
        guard locating, let location = locations.last,
              location.horizontalAccuracy >= 0, abs(location.timestamp.timeIntervalSinceNow) < 60 else { return }
        timeout?.cancel(); locating = false; denied = false; origin = location
        searchNearby()
    }
    func locationManager(_ manager: CLLocationManager,didFailWithError error: Error) {
        guard locating else { return }
        timeout?.cancel(); locating = false; statusKey = "locationError"
    }
    func searchNearby() {
        guard let origin else { return }
        stop(); searching = true; statusKey = "searchingGyms"; gyms = []
        let token = UUID(); requestID = token
        let selectedRadius = radius
        let request = MKLocalPointsOfInterestRequest(center:origin.coordinate,radius:selectedRadius)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including:[.fitnessCenter])
        let search = MKLocalSearch(request:request); activeSearch = search
        work = Task { [weak self] in
            do {
                let response = try await search.start()
                guard let self, !Task.isCancelled, self.requestID == token else { return }
                self.gyms = NearbyGym.ranked(response.mapItems,origin:origin,radius:selectedRadius)
                self.searching = false; self.activeSearch = nil
                self.statusKey = self.gyms.isEmpty ? "noGyms" : "nearestFirst"
            } catch {
                guard let self, !Task.isCancelled, self.requestID == token else { return }
                self.searching = false; self.activeSearch = nil; self.statusKey = "gymSearchError"
            }
        }
    }
    func stop() {
        if locating || searching { statusKey = gyms.isEmpty ? "gymIntro" : "nearestFirst" }
        requestID = UUID(); work?.cancel(); activeSearch?.cancel(); timeout?.cancel()
        manager.stopUpdatingLocation(); locating = false; searching = false
    }
}

struct GymsView: View {
    @EnvironmentObject var state: AppState
    @StateObject private var finder = GymFinder()
    @State private var selected: MKMapItem?
    var body: some View {
        if #available(iOS 18.0,*) {
            content.mapItemDetailSheet(item:$selected,displaysMap:true)
        } else { content }
    }
    private var content: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Card {
                    HStack { AppSymbol(name:"location.fill",size:24,canvas:44); Text(state.t("nearbyGyms")).font(.title2.bold()) }
                    Text(state.t("gymLocationNote")).font(.footnote).foregroundStyle(.secondary)
                    PrimaryButton(title:state.t("findGyms")) { finder.locate() }.disabled(finder.locating || finder.searching)
                    Picker(state.t("searchRadius"),selection:$finder.radius) {
                        Text("5 km").tag(5000.0); Text("10 km").tag(10000.0); Text("25 km").tag(25000.0)
                    }.pickerStyle(.segmented).disabled(finder.locating)
                    if finder.denied {
                        Button(state.t("openSettings")) {
                            if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }.buttonStyle(.bordered)
                    }
                }
                if finder.locating || finder.searching { ProgressView(state.t(finder.statusKey)).frame(maxWidth:.infinity) }
                else { Text(state.t(finder.statusKey)).font(.subheadline).foregroundStyle(.secondary) }
                ForEach(finder.gyms) { gym in
                    Card {
                        HStack(alignment:.top,spacing:14) {
                            AppSymbol(name:"dumbbell.fill")
                            VStack(alignment:.leading,spacing:6) {
                                Text(gym.item.name ?? state.t("gym")).font(.headline)
                                Text(gym.address).font(.subheadline).foregroundStyle(.secondary)
                                Text(distance(gym.meters)).font(.subheadline.bold()).foregroundStyle(.orange)
                            }
                        }
                        Button(state.t("gymDetails")) { showDetails(gym.item) }.buttonStyle(.borderedProminent)
                        Button(state.t("directions")) { gym.item.openInMaps(launchOptions:[MKLaunchOptionsDirectionsModeKey:MKLaunchOptionsDirectionsModeWalking]) }.buttonStyle(.bordered)
                        if let url = gym.item.url, ["https","http"].contains(url.scheme?.lowercased() ?? "") { Link(state.t("website"),destination:url) }
                    }
                }
                Text(state.t("gymReviewsNote")).font(.footnote).foregroundStyle(.secondary)
                Text(state.t("gymDistanceNote")).font(.footnote).foregroundStyle(.secondary)
            }.padding(20)
        }.navigationTitle(state.t("nearbyGyms")).navigationBarTitleDisplayMode(.inline)
            .onChange(of:finder.radius) { _, _ in finder.searchNearby() }
            .onDisappear { finder.stop() }
    }
    private func showDetails(_ item: MKMapItem) {
        if #available(iOS 18.0,*) { selected = item }
        else { item.openInMaps() }
    }
    private func distance(_ meters: Double) -> String {
        let formatter = MeasurementFormatter()
        formatter.locale = Locale(identifier:state.resolvedLanguage)
        formatter.unitStyle = .short; formatter.unitOptions = .providedUnit
        formatter.numberFormatter.maximumFractionDigits = meters < 1000 ? 0 : 1
        return formatter.string(from:Measurement(value:meters < 1000 ? meters : meters/1000,unit:meters < 1000 ? UnitLength.meters : .kilometers))
    }
}
