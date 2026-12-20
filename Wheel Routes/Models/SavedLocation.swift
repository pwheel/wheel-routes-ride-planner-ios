//
//  SavedLocation.swift
//  Wheel Routes
//

import Foundation

struct SavedLocation: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    let coordinate: Coordinate
    var label: Label?

    enum Label: String, Codable {
        case home, work
    }

    init(id: UUID = UUID(), name: String, coordinate: Coordinate, label: Label? = nil) {
        self.id = id
        self.name = name
        self.coordinate = coordinate
        self.label = label
    }
}

extension SavedLocation {
    /// A `Place` for planning a trip to or from this saved place.
    var place: Place {
        Place(id: id.uuidString, name: name, near: nil, coordinate: coordinate)
    }
}
