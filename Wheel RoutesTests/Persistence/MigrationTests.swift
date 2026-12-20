//
//  MigrationTests.swift
//  Wheel RoutesTests
//

import Testing
import Foundation
@testable import Wheel_Routes

/// Files written by the current release must load unchanged after new optional fields are added.
struct MigrationTests {
    private func tempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func oldSavedRoutesFileLoadsWithNilNames() throws {
        let dir = try tempDirectory()
        let json = """
        [{"id":"11111111-2222-3333-4444-555555555555","journeyID":42,"name":"My Commute","plan":"quietest","distanceMetres":3200,"timeSeconds":900,"savedAt":788918400.5}]
        """
        try json.write(to: dir.appendingPathComponent("saved_routes.json"), atomically: true, encoding: .utf8)

        let routes = try RouteStore(directory: dir).loadAll()
        #expect(routes.count == 1)
        let route = routes[0]
        #expect(route.id == UUID(uuidString: "11111111-2222-3333-4444-555555555555"))
        #expect(route.journeyID == 42)
        #expect(route.name == "My Commute")
        #expect(route.plan == .quietest)
        #expect(route.distanceMetres == 3200)
        #expect(route.timeSeconds == 900)
        #expect(route.savedAt == Date(timeIntervalSinceReferenceDate: 788918400.5))
        #expect(route.startName == nil)
        #expect(route.endName == nil)
    }

    @Test func oldSavedLocationsFileLoadsWithNilLabel() throws {
        let dir = try tempDirectory()
        let json = """
        [{"id":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE","name":"Mill Road Cafe","coordinate":{"longitude":0.1357,"latitude":52.2001}}]
        """
        try json.write(to: dir.appendingPathComponent("saved_locations.json"), atomically: true, encoding: .utf8)

        let locations = try LocationStore(directory: dir).loadAll()
        #expect(locations.count == 1)
        let location = locations[0]
        #expect(location.id == UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"))
        #expect(location.name == "Mill Road Cafe")
        #expect(location.coordinate == Coordinate(longitude: 0.1357, latitude: 52.2001))
        #expect(location.label == nil)
    }

    @Test func newFieldsRoundTrip() throws {
        let dir = try tempDirectory()
        let route = SavedRoute(journeyID: 7, name: "To Grantchester", plan: .balanced,
                               distanceMetres: 5000, timeSeconds: 1200, savedAt: Date(),
                               startName: "Station", endName: "Grantchester")
        let routeStore = RouteStore(directory: dir)
        try routeStore.save(route)
        #expect(try routeStore.loadAll() == [route])

        let home = SavedLocation(name: "Home", coordinate: Coordinate(longitude: 0.1, latitude: 52.2),
                                 label: .home)
        let locationStore = LocationStore(directory: dir)
        try locationStore.save(home)
        let loaded = try locationStore.loadAll()
        #expect(loaded == [home])
        #expect(loaded[0].label == .home)
    }
}
