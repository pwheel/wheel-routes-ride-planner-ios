//
//  PlaceSearchModeTests.swift
//  Wheel RoutesTests
//

import Testing
@testable import Wheel_Routes

struct PlaceSearchModeTests {
    @Test func addPlaceShowsRecentDestinationsWithoutTabs() {
        let mode = PlaceSearchMode.addPlace
        #expect(mode.title == "Add place")
        #expect(mode.beforeTyping == .recentOnly)
        #expect(!mode.offersCurrentLocation)
        // Every result is saved when tapped, so a separate save button would do the same thing.
        #expect(!mode.offersSaveButton)
    }

    @Test func destinationAndStartOfferBothTabs() {
        #expect(PlaceSearchMode.destination.beforeTyping == .recentAndPlaces)
        #expect(PlaceSearchMode.start.beforeTyping == .recentAndPlaces)
        #expect(PlaceSearchMode.destination.offersSaveButton)
        #expect(PlaceSearchMode.start.offersCurrentLocation)
        #expect(!PlaceSearchMode.destination.offersCurrentLocation)
    }

    @Test func setLabelShowsPlacesOnly() {
        #expect(PlaceSearchMode.setLabel(.home).beforeTyping == .placesOnly)
        #expect(PlaceSearchMode.setLabel(.home).title == "Set home")
        #expect(PlaceSearchMode.setLabel(.work).title == "Set work")
    }
}
