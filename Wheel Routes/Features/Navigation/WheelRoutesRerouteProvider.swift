//
//  WheelRoutesRerouteProvider.swift
//  Wheel Routes
//

import CoreLocation
import FerrostarCore
import FerrostarCoreFFI

nonisolated enum WheelRoutesRerouteError: Error, Equatable {
    /// Ferrostar asked for a route with no remaining waypoints to head for.
    case noDestination
}

/// Ferrostar `CustomRouteProvider` used when the rider taps Re-plan after leaving the route:
/// re-plans from their current position to the final remaining waypoint with the same
/// `RoutePlan`, through the app's existing CycleStreets client. Only
/// `NavigationViewModel.replan()` calls it (through `FerrostarCore.getRoutes`), never
/// Ferrostar's automatic recalculation.
///
/// `nonisolated` because `FerrostarCore` calls `getRoutes` from an unstructured `Task`,
/// off the main actor.
nonisolated final class WheelRoutesRerouteProvider: CustomRouteProvider {
    private let apiClient: any APIClientProtocol
    private let plan: RoutePlan
    private let useMetric: Bool

    init(apiClient: any APIClientProtocol, plan: RoutePlan, useMetric: Bool) {
        self.apiClient = apiClient
        self.plan = plan
        self.useMetric = useMetric
    }

    func getRoutes(userLocation: UserLocation, waypoints: [Waypoint]) async throws -> [Route] {
        guard let destination = waypoints.last else { throw WheelRoutesRerouteError.noDestination }
        let journey = try await apiClient.planJourney(
            from: CLLocationCoordinate2D(latitude: userLocation.coordinates.lat, longitude: userLocation.coordinates.lng),
            to: CLLocationCoordinate2D(latitude: destination.coordinate.lat, longitude: destination.coordinate.lng),
            plan: plan
        )
        return [try JourneyRouteAdapter.route(from: journey, useMetric: useMetric)]
    }
}
