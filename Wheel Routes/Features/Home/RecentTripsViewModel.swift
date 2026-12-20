//
//  RecentTripsViewModel.swift
//  Wheel Routes
//

import Foundation
import Observation

@Observable
@MainActor
final class RecentTripsViewModel {
    /// Newest first, at most `RecentTrip.limit`.
    private(set) var trips: [RecentTrip] = []

    var homeTrips: [RecentTrip] { Array(trips.prefix(RecentTrip.homeCount)) }

    /// The trips' destinations, newest first, dropping any within 50 m of a newer one. Feeds the
    /// search screen's Recent tab.
    var recentDestinations: [TripEndpoint] {
        trips.map(\.destination).reduce(into: []) { kept, destination in
            if !kept.contains(where: { $0.isNear(destination) }) { kept.append(destination) }
        }
    }

    private let store: RecentTripStore
    private let now: () -> Date

    init(store: RecentTripStore = RecentTripStore(), now: @escaping () -> Date = Date.init) {
        self.store = store
        self.now = now
        load()
    }

    func load() {
        trips = (try? store.loadAll()) ?? []
    }

    /// `start == nil` means the trip began at the user's current location.
    func record(start: Place?, destination: Place) {
        let trip = RecentTrip(
            plannedAt: now(),
            destination: TripEndpoint(name: destination.name, coordinate: destination.coordinate),
            start: start.map { TripEndpoint(name: $0.name, coordinate: $0.coordinate) })
        trips.removeAll { $0.isSameTrip(as: trip) }
        trips.insert(trip, at: 0)
        if trips.count > RecentTrip.limit { trips.removeLast(trips.count - RecentTrip.limit) }
        persist()
    }

    func delete(_ trip: RecentTrip) {
        trips.removeAll { $0.id == trip.id }
        persist()
    }

    func delete(at offsets: IndexSet) {
        trips = trips.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        persist()
    }

    func clearAll() {
        trips = []
        persist()
    }

    private func persist() {
        try? store.saveAll(trips)
    }
}
