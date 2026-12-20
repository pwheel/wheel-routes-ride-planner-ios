import CoreLocation
import Foundation
import Observation

@Observable
@MainActor
final class SavedLocationsViewModel {
    var locations: [SavedLocation] = []

    private let store: LocationStore

    /// A saved place within this distance of a coordinate counts as the same place.
    static let matchRadiusMetres: Double = 1

    init(store: LocationStore = LocationStore()) {
        self.store = store
    }

    var home: SavedLocation? { location(labelled: .home) }
    var work: SavedLocation? { location(labelled: .work) }

    func location(labelled label: SavedLocation.Label) -> SavedLocation? {
        locations.first { $0.label == label }
    }

    func load() {
        locations = (try? store.loadAll()) ?? []
    }

    /// Adds a place from the Places screen's add button. A place already saved within
    /// `matchRadiusMetres` of `coordinate` is kept as it is and returned, rather than saved twice.
    @discardableResult
    func add(name: String, coordinate: Coordinate) -> SavedLocation {
        let target = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        if let existing = locations.first(where: {
            CLLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
                .distance(from: target) <= Self.matchRadiusMetres
        }) {
            return existing
        }
        return save(name: name, coordinate: coordinate)
    }

    @discardableResult
    func save(name: String, coordinate: Coordinate) -> SavedLocation {
        let loc = SavedLocation(name: name, coordinate: coordinate)
        try? store.save(loc)
        load()
        return loc
    }

    /// Gives the label to the saved place at `coordinate` (saving a new one if none),
    /// clearing it from whichever place held it before.
    func setLabel(_ label: SavedLocation.Label, name: String, coordinate: Coordinate) {
        let target = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let existing = locations.first {
            CLLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
                .distance(from: target) <= Self.matchRadiusMetres
        }
        for var holder in locations where holder.label == label && holder.id != existing?.id {
            holder.label = nil
            try? store.save(holder)
        }
        if var place = existing {
            place.label = label
            try? store.save(place)
        } else {
            try? store.save(SavedLocation(name: name, coordinate: coordinate, label: label))
        }
        load()
    }

    /// Clears the label but keeps the place.
    func removeLabel(_ label: SavedLocation.Label) {
        for var holder in locations where holder.label == label {
            holder.label = nil
            try? store.save(holder)
        }
        load()
    }

    /// Renames the stored place with `location`'s id, so a stale copy (say, one captured before
    /// `setLabel`) can't overwrite newer fields.
    func rename(_ location: SavedLocation, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var updated = locations.first(where: { $0.id == location.id }) else { return }
        updated.name = trimmed
        try? store.save(updated)
        load()
    }

    func delete(_ location: SavedLocation) {
        try? store.delete(id: location.id)
        load()
    }
}
