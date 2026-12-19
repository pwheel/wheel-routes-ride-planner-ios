//
//  Place.swift
//  Wheel Routes
//

import Foundation
import CoreLocation

struct Place: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let near: String?
    let coordinate: Coordinate

    var displayName: String {
        if let near { return "\(name), \(near)" }
        return name
    }

    var clCoordinate: CLLocationCoordinate2D { coordinate.clCoordinate }

    /// The literal display name `MapViewModel` gives the synthesized
    /// "Current Location" place when a trip starts from the current location —
    /// a single source of truth so code can detect it without duplicating the string.
    static let currentLocationName = "Current Location"

    var isCurrentLocation: Bool { name == Self.currentLocationName }
}
