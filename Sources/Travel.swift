import CoreLocation
import MapKit

/// How long it takes to drive from here to a place, for the "Time to leave" reminder.
@MainActor final class Travel: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocation, Error>?
    private var question = 0

    static func fail(_ text: String) -> NSError {
        NSError(domain: "SergeoWidget", code: 2, userInfo: [NSLocalizedDescriptionKey: text])
    }

    func seconds(to place: String, arriving: Date) async throws -> TimeInterval {
        let here = try await location()
        let search = MKLocalSearch.Request()
        search.naturalLanguageQuery = place
        search.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 100_000, longitudinalMeters: 100_000)
        guard let found = try await MKLocalSearch(request: search).start().mapItems.first else {
            throw Self.fail("The place was not found on the map.")
        }
        let route = MKDirections.Request()
        route.source = MKMapItem(placemark: MKPlacemark(coordinate: here.coordinate))
        route.destination = found
        route.transportType = .automobile
        route.arrivalDate = arriving
        return try await MKDirections(request: route).calculateETA().expectedTravelTime
    }

    private func location() async throws -> CLLocation {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        return try await withCheckedThrowingContinuation { c in
            finish(.failure(CancellationError()))   // a newer question replaces the older one
            waiting = c
            question += 1
            let asked = question
            // Never leave the form waiting, e.g. when the permission question is left unanswered.
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
                guard let self, self.question == asked else { return }
                self.finish(.failure(Self.fail("Your location is not available.")))
            }
            ask()
        }
    }

    private func ask() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()   // answered in the delegate
        case .denied, .restricted:
            finish(.failure(Self.fail("Allow location in System Settings → Privacy → Location Services.")))
        default: manager.requestLocation()
        }
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        let c = waiting
        waiting = nil
        c?.resume(with: result)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            if self.waiting != nil && self.manager.authorizationStatus != .notDetermined { self.ask() }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in self.finish(.success(last)) }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(.failure(Self.fail("Your location is not available."))) }
    }
}
