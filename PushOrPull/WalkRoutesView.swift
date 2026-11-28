import SwiftUI
import CoreLocation
import MapKit

@MainActor final class WalkRouteTracker: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var points: [WalkPoint] = []
    @Published private(set) var running = false
    @Published private(set) var meters = 0.0
    @Published private(set) var statusKey = "routePrivacy"
    @Published private(set) var elapsed = 0.0
    private let manager = CLLocationManager()
    private var segment = UUID()
    private var since: Date?
    private var accumulated = 0.0
    private var lastFix: Date?
    private var requestStart = Date()
    override init() {
        super.init(); manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5; manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = true
    }
    func start() {
        guard !running else { return }
        guard points.count < 5000 else { statusKey = "routeLimit"; return }
        guard CLLocationManager.locationServicesEnabled() else { statusKey = "locationDisabled"; return }
        switch manager.authorizationStatus {
        case .denied,.restricted: statusKey = "locationDenied"; return
        default: break
        }
        running = true; segment = UUID(); lastFix = nil; requestStart = Date(); statusKey = "routeWaiting"
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        else { manager.startUpdatingLocation() }
    }
    func tick(now: Date = Date()) {
        elapsed = accumulated + (since.map { max(0,now.timeIntervalSince($0)) } ?? 0)
        if running, now.timeIntervalSince(lastFix ?? requestStart) > 20 { statusKey = "routeGPSHint" }
    }
    func pause() {
        tick(); accumulated = elapsed; since = nil; running = false
        manager.stopUpdatingLocation(); segment = UUID(); lastFix = nil
        statusKey = "routePaused"
    }
    func discard() { pause(); points = []; meters = 0; elapsed = 0; accumulated = 0; statusKey = "routePrivacy" }
    func snapshot() -> WalkRoute? {
        tick(); let route = WalkRoute(date:points.first?.date ?? Date(),seconds:elapsed,points:points)
        return route.valid ? route : nil
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard running else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways,.authorizedWhenInUse: manager.startUpdatingLocation()
        case .denied,.restricted: pause(); statusKey = "locationDenied"
        default: break
        }
    }
    func locationManager(_ manager: CLLocationManager,didUpdateLocations locations: [CLLocation]) {
        guard running else { return }
        for location in locations {
            guard location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 25,
                  location.timestamp >= requestStart, location.timestamp <= Date(),
                  Date().timeIntervalSince(location.timestamp) <= 10 else { continue }
            if let lastFix, location.timestamp <= lastFix { continue }
            if let lastFix, location.timestamp.timeIntervalSince(lastFix) > 20 { segment = UUID() }
            var point = WalkPoint(latitude:location.coordinate.latitude,longitude:location.coordinate.longitude,date:location.timestamp,segment:segment)
            guard point.valid else { continue }
            // Never draw a straight line across pauses, missing GPS, or implausible jumps.
            if let last = points.last, last.segment == segment {
                if point.date.timeIntervalSince(last.date) > 20 { segment = UUID(); point.segment = segment }
                else if !point.follows(last) { continue }
            }
            lastFix = point.date
            if since == nil { since = Date() }
            if let previous = points.last, point.follows(previous) { meters += previous.distance(to:point) }
            points.append(point); statusKey = "routeRecording"; tick()
            if points.count >= 5000 { pause(); statusKey = "routeLimit"; return }
        }
    }
    func locationManager(_ manager: CLLocationManager,didFailWithError error: Error) {
        guard running else { return }
        segment = UUID(); lastFix = nil; statusKey = "routeGPSHint"
        if (error as? CLError)?.code == .denied { pause(); statusKey = "locationDenied" }
    }
    func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        guard running else { return }; pause()
    }
}
struct WalkRouteMap: View, Equatable {
    let points: [WalkPoint]
    var body: some View {
        let segments = WalkRoute(date:Date(),seconds:1,points:points).segments
        Map {
            ForEach(Array(segments.enumerated()),id:\.offset) { _, segment in
                if segment.count > 1 {
                    MapPolyline(coordinates:segment.map { CLLocationCoordinate2D(latitude:$0.latitude,longitude:$0.longitude) }).stroke(.orange,lineWidth:5)
                }
            }
            if let first = points.first { Annotation("",coordinate:CLLocationCoordinate2D(latitude:first.latitude,longitude:first.longitude)) { Image(systemName:"flag.circle.fill").foregroundStyle(.orange).font(.title2) } }
            if let last = points.last { Annotation("",coordinate:CLLocationCoordinate2D(latitude:last.latitude,longitude:last.longitude)) { Image(systemName:"figure.walk.circle.fill").foregroundStyle(.orange).font(.title2) } }
        }.mapStyle(.standard(elevation:.flat)).frame(height:260).clipShape(RoundedRectangle(cornerRadius:18))
    }
}
struct WalkRouteMetrics: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dynamicTypeSize) private var textSize
    let meters: Double
    let seconds: Double
    var body: some View {
        Group {
            if textSize >= .xxxLarge { VStack(alignment:.leading,spacing:12) { metrics } }
            else { HStack { metrics } }
        }.accessibilityElement(children:.combine)
    }
    @ViewBuilder var metrics: some View {
        Group {
            metric(state.t("routeDistance"),(meters/1000).formatted(.number.precision(.fractionLength(2)))+" km")
            metric(state.t("routeTime"),String(format:"%02d:%02d",Int(seconds)/60,Int(seconds)%60))
            let pace = meters >= 50 ? seconds/(meters/1000) : nil
            metric(state.t("routePace"),pace.map { String(format:"%d:%02d / km",Int($0)/60,Int($0)%60) } ?? "—")
        }
    }
    func metric(_ title: String,_ value: String) -> some View {
        VStack(alignment:.leading,spacing:5) { Text(title).font(.caption).foregroundStyle(.secondary);Text(value).font(.headline.monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1) }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct WalkRoutesView: View {
    @EnvironmentObject var state: AppState
    @StateObject private var tracker = WalkRouteTracker()
    @Environment(\.scenePhase) private var phase
    @State private var discardConfirmation = false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                Text(state.t("routePrivacy")).font(.footnote).foregroundStyle(.secondary)
                if !tracker.points.isEmpty { WalkRouteMap(points:tracker.points).equatable() }
                Card {
                    WalkRouteMetrics(meters:tracker.meters,seconds:tracker.elapsed)
                    Text(state.t(tracker.statusKey)).font(.footnote)
                    HStack {
                        Button(state.t(tracker.running ? "routePause" : "routeStart")) { if tracker.running { tracker.pause() } else { tracker.start() } }.buttonStyle(.borderedProminent)
                        Button(state.t("routeSave")) {
                            tracker.pause()
                            guard let route = tracker.snapshot() else { state.message = state.t("routeTooShort"); return }
                            var tools = state.personalTools; tools.routes.append(route)
                            if state.savePersonalTools(tools) { tracker.discard() }
                            else { state.message = state.t(tools.routes.count > 100 ? "routeHistoryLimit" : "saveFailed") }
                        }.buttonStyle(.bordered).disabled(tracker.points.count < 2)
                    }
                    if !tracker.points.isEmpty || tracker.running {
                        Button(state.t("routeDiscard"),role:.destructive) { discardConfirmation = true }
                    }
                }
                Text(state.t("routeGPSHint")).font(.footnote).foregroundStyle(.secondary)
                Text(state.t("routeHistory")).font(.title3.bold())
                if state.personalTools.routes.isEmpty { Text(state.t("routeNoHistory")).foregroundStyle(.secondary) }
                ForEach(state.personalTools.routes.sorted { $0.date > $1.date }) { route in
                    NavigationLink { WalkRouteDetailView(routeID:route.id) } label: {
                        Card { Label(route.date.formatted(date:.abbreviated,time:.shortened),systemImage:"map.fill"); WalkRouteMetrics(meters:route.meters,seconds:route.seconds) }
                    }.buttonStyle(.plain)
                }
            }.padding(20)
        }.navigationTitle(state.t("walkRoutes"))
            .navigationBarBackButtonHidden(tracker.running || !tracker.points.isEmpty)
            .onReceive(Timer.publish(every:1,on:.main,in:.common).autoconnect()) { _ in if tracker.running { tracker.tick() } }
            .onChange(of:phase) { _, phase in if phase != .active { tracker.pause() } }
            .onDisappear { tracker.pause() }
            .confirmationDialog(state.t("routeDiscard"),isPresented:$discardConfirmation,titleVisibility:.visible) {
                Button(state.t("routeDiscard"),role:.destructive) { tracker.discard() }
            }
    }
}
struct WalkRouteDetailView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    let routeID: UUID
    @State private var deleting = false
    var body: some View {
        ScrollView {
            if let route = state.personalTools.routes.first(where:{ $0.id == routeID }) {
                VStack(alignment:.leading,spacing:20) {
                    Text(route.date,format:.dateTime.day().month().year().hour().minute())
                    WalkRouteMap(points:route.points).equatable()
                    WalkRouteMetrics(meters:route.meters,seconds:route.seconds)
                    Text(state.t("routePrivacy")).font(.footnote).foregroundStyle(.secondary)
                    Button(state.t("removeItem"),role:.destructive) { deleting = true }
                }.padding(20)
            }
        }.navigationTitle(state.t("walkRoutes"))
            .confirmationDialog(state.t("removeItem"),isPresented:$deleting,titleVisibility:.visible) {
                Button(state.t("removeItem"),role:.destructive) {
                    var tools = state.personalTools; tools.routes.removeAll { $0.id == routeID }
                    if state.savePersonalTools(tools) { dismiss() } else { state.message = state.t("saveFailed") }
                }
            }
    }
}
