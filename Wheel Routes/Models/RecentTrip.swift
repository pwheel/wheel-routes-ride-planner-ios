//
//  RecentTrip.swift
//  Wheel Routes
//

import Foundation
import CoreLocation

/// A named position: where a recent trip started or ended.
struct TripEndpoint: Codable, Equatable {
    let name: String
    let coordinate: Coordinate

    /// A `Place` for re-planning the trip. The id is fresh each time.
    var place: Place {
        Place(id: UUID().uuidString, name: name, near: nil, coordinate: coordinate)
    }

    fileprivate var location: CLLocation {
        CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    /// Within `RecentTrip.matchRadiusMetres` of `other`.
    func isNear(_ other: TripEndpoint) -> Bool {
        location.distance(from: other.location) <= RecentTrip.matchRadiusMetres
    }
}

/// A route the user planned recently. `start == nil` means it began at their current location.
struct RecentTrip: Codable, Identifiable, Equatable {
    static let matchRadiusMetres = 50.0
    static let limit = 10
    static let homeCount = 3

    let id: UUID
    let plannedAt: Date
    let destination: TripEndpoint
    let start: TripEndpoint?

    init(id: UUID = UUID(), plannedAt: Date, destination: TripEndpoint, start: TripEndpoint?) {
        self.id = id
        self.plannedAt = plannedAt
        self.destination = destination
        self.start = start
    }

    var title: String {
        TripNaming.title(startName: start?.name, endName: destination.name)
    }

    /// Same destination (within 50 m) and either both from current location, or both from
    /// chosen starts within 50 m of each other.
    func isSameTrip(as other: RecentTrip) -> Bool {
        guard destination.isNear(other.destination) else { return false }
        switch (start, other.start) {
        case (nil, nil): return true
        case let (a?, b?): return a.isNear(b)
        default: return false
        }
    }
}
