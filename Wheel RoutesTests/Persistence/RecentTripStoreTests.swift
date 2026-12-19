//
//  RecentTripStoreTests.swift
//  Wheel RoutesTests
//

import Testing
import Foundation
@testable import Wheel_Routes

struct RecentTripStoreTests {
    @Test func missingFileLoadsEmpty() throws {
        let store = RecentTripStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString))
        #expect(try store.loadAll().isEmpty)
    }

    @Test func saveAllThenLoadAllRoundTrips() throws {
        let store = RecentTripStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString))
        let trip = RecentTrip(id: UUID(), plannedAt: Date(timeIntervalSinceReferenceDate: 1000),
                              destination: TripEndpoint(name: "X", coordinate: Coordinate(longitude: 0.1, latitude: 52.2)),
                              start: nil)
        try store.saveAll([trip])
        #expect(try store.loadAll() == [trip])
    }
}
