//
//  SavedRoutesViewModelTests.swift
//  Wheel RoutesTests
//

import Testing
import Foundation
@testable import Wheel_Routes

@MainActor
final class SavedRoutesViewModelTests {
    let store: RouteStore
    let vm: SavedRoutesViewModel
    let client = MockAPIClient()

    init() {
        store = RouteStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString))
        vm = SavedRoutesViewModel(store: store)
    }

    private func route(_ name: String, savedAt: TimeInterval) -> SavedRoute {
        SavedRoute(journeyID: 1, name: name, plan: .quietest, distanceMetres: 1000,
                   timeSeconds: 300, savedAt: Date(timeIntervalSince1970: savedAt))
    }

    @Test func favouritesNewestFirst() throws {
        try store.save(route("old", savedAt: 100))
        try store.save(route("new", savedAt: 300))
        try store.save(route("mid", savedAt: 200))
        vm.load()
        #expect(vm.routes.map(\.name) == ["new", "mid", "old"])
    }

    @Test func homeRoutesIsFirstThree() throws {
        for i in 1...5 { try store.save(route("r\(i)", savedAt: Double(i))) }
        vm.load()
        #expect(vm.homeRoutes.map(\.name) == ["r5", "r4", "r3"])
    }

    @Test func saveStoresNamesAndFindsFavourite() {
        let journey = client.makeJourney(id: 42, plan: .quietest)
        let saved = vm.save(journey: journey, name: "Station → Cafe",
                            startName: "Station", endName: "Cafe")
        #expect(saved.startName == "Station")
        #expect(saved.endName == "Cafe")
        #expect(vm.routes.count == 1)
        #expect(vm.favourite(matching: journey)?.id == saved.id)
        #expect(vm.favourite(matching: client.makeJourney(id: 42, plan: .fastest)) == nil)
        #expect(vm.favourite(matching: client.makeJourney(id: 43, plan: .quietest)) == nil)
    }

    @Test func renameTrimsAndPersists() {
        let saved = vm.save(journey: client.makeJourney(id: 1), name: "A", startName: nil, endName: nil)
        vm.rename(saved, to: "  Commute  ")
        #expect(vm.routes.first?.name == "Commute")
        let reloaded = SavedRoutesViewModel(store: store)
        reloaded.load()
        #expect(reloaded.routes.first?.name == "Commute")
    }

    @Test func renamingStaleCopyKeepsNewerFields() throws {
        let stale = vm.save(journey: client.makeJourney(id: 1), name: "A", startName: nil, endName: nil)
        var newer = stale
        newer.startName = "Station"
        newer.endName = "Cafe"
        try store.save(newer)
        vm.load()
        vm.rename(stale, to: "Commute")
        #expect(vm.routes.first?.name == "Commute")
        #expect(vm.routes.first?.startName == "Station")
        #expect(vm.routes.first?.endName == "Cafe")
    }

    @Test func renameToBlankIsIgnored() {
        let saved = vm.save(journey: client.makeJourney(id: 1), name: "A", startName: nil, endName: nil)
        vm.rename(saved, to: "   ")
        #expect(vm.routes.first?.name == "A")
    }

    @Test func deleteRemovesFavourite() {
        let journey = client.makeJourney(id: 1)
        let saved = vm.save(journey: journey, name: "A", startName: nil, endName: nil)
        vm.delete(saved)
        #expect(vm.routes.isEmpty)
        #expect(vm.favourite(matching: journey) == nil)
    }

    @Test func defaultNameFromCurrentLocation() {
        #expect(SavedRoutesViewModel.defaultName(startName: nil, endName: "Cafe") == "To Cafe")
    }

    @Test func defaultNameWithStart() {
        #expect(SavedRoutesViewModel.defaultName(startName: "Station", endName: "Cafe") == "Station → Cafe")
    }
}
