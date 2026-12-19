//
//  MockLocationService.swift
//  Wheel RoutesTests
//

import CoreLocation
@testable import Wheel_Routes

final class MockLocationService: LocationServiceProtocol {
    var coordinateToReturn = CLLocationCoordinate2D(latitude: 52.2053, longitude: 0.1218)
    var errorToThrow: Error?
    var isAuthorized = false
    /// Runs inside each `currentLocation()` call, before it returns or throws — lets a test act while a fetch is in flight.
    var onCurrentLocation: (@MainActor () -> Void)?

    func currentLocation() async throws -> CLLocationCoordinate2D {
        if let onCurrentLocation { await onCurrentLocation() }
        if let errorToThrow { throw errorToThrow }
        return coordinateToReturn
    }
}
