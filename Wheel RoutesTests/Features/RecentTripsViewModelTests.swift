//
//  RecentTripsViewModelTests.swift
//  Wheel RoutesTests
//

import Testing
import Foundation
@testable import Wheel_Routes

@MainActor
struct RecentTripsViewModelTests {
    /// Advances one minute on every read, so each recorded trip has a later `plannedAt`.
    final class Clock {
        var current = Date(timeIntervalSinceReferenceDate: 1_000_000)
        func tick() -> Date {
            current = current.addingTimeInterval(60)
            return current
        }
    }

    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let clock = Clock()

    func makeViewModel() -> RecentTripsViewModel {
        let clock = self.clock
        return RecentTripsViewModel(store: RecentTripStore(directory: directory), now: { clock.tick() })
    }

    /// Roughly 111 km per degree of latitude: 0.0002703° is about 30 m.
    func place(_ name: String, latitude: Double = 52.2, longitude: Double = 0.1) -> Place {
        Place(id: UUID().uuidString, name: name, near: nil,
              coordinate: Coordinate(longitude: longitude, latitude: latitude))
    }

    @Test func recordInsertsNewestFirst() {
        let vm = makeViewModel()
        vm.record(start: nil, destination: place("A", latitude: 52.0))
        vm.record(start: nil, destination: place("B", latitude: 52.5))
        #expect(vm.trips.map(\.destination.name) == ["B", "A"])
    }

    @Test func repeatFromCurrentLocationMovesToTopWithoutDuplicating() {
        let vm = makeViewModel()
        vm.record(start: nil, destination: place("X", latitude: 52.2))
        vm.record(start: nil, destination: place("Y", latitude: 52.5))
        vm.record(start: nil, destination: place("X", latitude: 52.2 + 0.0002703))
        #expect(vm.trips.count == 2)
        #expect(vm.trips[0].destination.name == "X")
        #expect(vm.trips[0].plannedAt == clock.current)
    }

    @Test func recentDestinationsAreNewestFirstWithoutRepeats() {
        let vm = makeViewModel()
        vm.record(start: nil, destination: place("X", latitude: 52.2))
        vm.record(start: nil, destination: place("Y", latitude: 52.5))
        vm.record(start: place("S", latitude: 52.4), destination: place("X again", latitude: 52.2 + 0.0002703))
        #expect(vm.recentDestinations.map(\.name) == ["X again", "Y"])
    }

    @Test func sameDestinationDifferentStartKeepsBoth() {
        let vm = makeViewModel()
        vm.record(start: nil, destination: place("X"))
        vm.record(start: place("S", latitude: 52.4), destination: place("X"))
        #expect(vm.trips.count == 2)
    }

    @Test func sameChosenStartWithin50mIsDuplicate() {
        let vm = makeViewModel()
        vm.record(start: place("S", latitude: 52.4), destination: place("X"))
        vm.record(start: place("S", latitude: 52.4 + 0.0002703), destination: place("X"))
        #expect(vm.trips.count == 1)
    }

    @Test func chosenStartsOver50mApartAreNotDuplicates() {
        let vm = makeViewModel()
        vm.record(start: place("S", latitude: 52.4), destination: place("X"))
        vm.record(start: place("S", latitude: 52.4 + 0.00072), destination: place("X"))
        #expect(vm.trips.count == 2)
    }

    @Test func destinationOver50mAwayIsNotDuplicate() {
        let vm = makeViewModel()
        vm.record(start: nil, destination: place("X", latitude: 52.2))
        vm.record(start: nil, destination: place("X", latitude: 52.2 + 0.00072))
        #expect(vm.trips.count == 2)
    }

    @Test func keepsOnlyNewest10() {
        let vm = makeViewModel()
        for i in 0..<12 {
            vm.record(start: nil, destination: place("P\(i)", latitude: 52.0 + Double(i) * 0.01))
        }
        #expect(vm.trips.count == 10)
        #expect(vm.trips.first?.destination.name == "P11")
        #expect(!vm.trips.map(\.destination.name).contains("P0"))
        #expect(!vm.trips.map(\.destination.name).contains("P1"))
        #expect(vm.homeTrips.count == 3)
        #expect(vm.homeTrips.map(\.destination.name) == ["P11", "P10", "P9"])
    }

    @Test func deleteAndClearAllPersist() {
        let vm = makeViewModel()
        vm.record(start: nil, destination: place("A", latitude: 52.0))
        vm.record(start: nil, destination: place("B", latitude: 52.1))
        vm.record(start: nil, destination: place("C", latitude: 52.2))
        vm.delete(vm.trips[0])
        #expect(makeViewModel().trips.map(\.destination.name) == ["B", "A"])
        vm.delete(at: IndexSet(integer: 0))
        #expect(makeViewModel().trips.map(\.destination.name) == ["A"])
        vm.clearAll()
        #expect(vm.trips.isEmpty)
        #expect(makeViewModel().trips.isEmpty)
    }

    @Test func tripsSurviveReload() {
        let vm = makeViewModel()
        vm.record(start: place("S", latitude: 52.4), destination: place("X"))
        let reloaded = makeViewModel()
        #expect(reloaded.trips == vm.trips)
        #expect(reloaded.trips.count == 1)
    }

    @Test func titleFormats() {
        let vm = makeViewModel()
        vm.record(start: nil, destination: place("X", latitude: 52.0))
        vm.record(start: place("S", latitude: 52.4), destination: place("X", latitude: 52.0))
        #expect(vm.trips[1].title == "To X")
        #expect(vm.trips[0].title == "S → X")
    }
}
