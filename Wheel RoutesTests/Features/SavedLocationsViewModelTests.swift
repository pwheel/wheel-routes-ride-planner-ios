//
//  SavedLocationsViewModelTests.swift
//  Wheel RoutesTests
//

import Testing
import Foundation
@testable import Wheel_Routes

@MainActor
final class SavedLocationsViewModelTests {
    let store: LocationStore
    let vm: SavedLocationsViewModel
    let a = Coordinate(longitude: 0.1, latitude: 52.2)
    let b = Coordinate(longitude: 0.2, latitude: 52.3)

    init() {
        store = LocationStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString))
        vm = SavedLocationsViewModel(store: store)
    }

    @Test func setHomeCreatesLabelledPlace() {
        vm.setLabel(.home, name: "Flat", coordinate: a)
        #expect(vm.home?.name == "Flat")
        #expect(vm.home?.coordinate == a)
        #expect(vm.work == nil)
    }

    @Test func setHomeOnExistingPlaceLabelsIt() {
        let saved = vm.save(name: "Flat", coordinate: a)
        vm.setLabel(.home, name: "Other name", coordinate: a)
        #expect(vm.locations.count == 1)
        #expect(vm.home?.id == saved.id)
        #expect(vm.home?.name == "Flat")
    }

    @Test func setHomeAgainMovesLabel() {
        vm.setLabel(.home, name: "Flat", coordinate: a)
        let first = vm.home
        vm.setLabel(.home, name: "House", coordinate: b)
        #expect(vm.home?.name == "House")
        #expect(vm.locations.count == 2)
        #expect(vm.locations.first { $0.id == first?.id }?.label == nil)
    }

    @Test func settingHomeOnWorkPlaceMovesLabel() {
        vm.setLabel(.work, name: "Office", coordinate: a)
        vm.setLabel(.home, name: "Office", coordinate: a)
        #expect(vm.work == nil)
        #expect(vm.home?.name == "Office")
        #expect(vm.locations.count == 1)
    }

    @Test func removeLabelKeepsPlace() {
        vm.setLabel(.home, name: "Flat", coordinate: a)
        vm.removeLabel(.home)
        #expect(vm.home == nil)
        #expect(vm.locations.count == 1)
    }

    @Test func renameLocationPersists() {
        let saved = vm.save(name: "A", coordinate: a)
        vm.rename(saved, to: " Renamed ")
        let reloaded = SavedLocationsViewModel(store: store)
        reloaded.load()
        #expect(reloaded.locations.first?.name == "Renamed")
    }

    @Test func renamingStaleCopyKeepsLabel() {
        let stale = vm.save(name: "Flat", coordinate: a)
        vm.setLabel(.home, name: "Flat", coordinate: a)
        vm.rename(stale, to: "My flat")
        #expect(vm.home?.name == "My flat")
        #expect(vm.locations.count == 1)
    }

    @Test func labelSurvivesReload() {
        vm.setLabel(.work, name: "Office", coordinate: b)
        let reloaded = SavedLocationsViewModel(store: store)
        reloaded.load()
        #expect(reloaded.work?.name == "Office")
    }
}
