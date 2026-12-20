//
//  MapViewModelTests.swift
//  Wheel RoutesTests
//

import Testing
import Foundation
import CoreLocation
@testable import Wheel_Routes

@MainActor
final class MapViewModelTests {
    let client: MockAPIClient
    let locationService: MockLocationService
    let searchProvider: MockLocationSearchProvider
    let recents: RecentTripsViewModel
    let vm: MapViewModel

    init() {
        client = MockAPIClient()
        locationService = MockLocationService()
        searchProvider = MockLocationSearchProvider()
        recents = Self.makeRecents()
        vm = MapViewModel(apiClient: client, locationService: locationService, searchProvider: searchProvider,
                          recentTrips: recents)
    }

    /// Recent trips stored in a fresh temporary directory, so tests never touch real `Documents/`.
    private static func makeRecents() -> RecentTripsViewModel {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return RecentTripsViewModel(store: RecentTripStore(directory: directory))
    }

    /// A second view model with its own client and recents, sharing `locationService`.
    private func makeTripVM() -> (MapViewModel, RecentTripsViewModel, MockAPIClient) {
        let client = MockAPIClient()
        let recents = Self.makeRecents()
        let vm = MapViewModel(apiClient: client, locationService: locationService, searchProvider: searchProvider,
                              recentTrips: recents)
        return (vm, recents, client)
    }

    @Test func testSearchUpdatesPlaces() async throws {
        searchProvider.resultsToReturn = [
            Place(id: "1", name: "Cambridge", near: "Cambridgeshire",
                  coordinate: Coordinate(longitude: 0.1218, latitude: 52.2053))
        ]
        await vm.search(query: "Cambridge")
        #expect(vm.searchResults.count == 1)
        #expect(vm.searchResults[0].name == "Cambridge")
    }

    @Test func testPlanRoutePopulatesJourney() async throws {
        let journey = client.makeJourney()
        client.journeyToReturn = journey
        let from = CLLocationCoordinate2D(latitude: 52.2054, longitude: 0.1132)
        let to   = CLLocationCoordinate2D(latitude: 52.1952, longitude: 0.1201)
        await vm.planRoute(from: from, to: to)
        #expect(vm.currentJourney != nil)
        #expect(vm.currentJourney?.number == journey.number)
    }

    @Test func testPlanRouteAllPlansFailLeavesCurrentJourneyNil() async {
        client.shouldThrow = URLError(.notConnectedToInternet)
        let from = CLLocationCoordinate2D(latitude: 52.2054, longitude: 0.1132)
        let to   = CLLocationCoordinate2D(latitude: 52.1952, longitude: 0.1201)
        await vm.planRoute(from: from, to: to)
        #expect(vm.currentJourney == nil)
        #expect(vm.routeOptions.count == 3)
        #expect(vm.routeOptions.allSatisfy { $0.journey == nil && $0.errorMessage != nil })
        #expect(vm.errorMessage == nil)
    }

    @Test func testClearRouteResetsState() async {
        client.journeyToReturn = client.makeJourney()
        let c = CLLocationCoordinate2D(latitude: 52.2054, longitude: 0.1132)
        await vm.planRoute(from: c, to: c)
        vm.clearRoute()
        #expect(vm.currentJourney == nil)
        #expect(vm.routeOptions.isEmpty)
        #expect(vm.fromPlace == nil)
        #expect(vm.toPlace == nil)
    }

    @Test func testLoadJourneySetsCurrentJourney() {
        let journey = client.makeJourney()
        vm.loadJourney(journey)
        #expect(vm.currentJourney == journey)
    }

    @Test func testLoadJourneyDerivesFromAndToPlacesFromCoordinates() {
        let journey = client.makeJourney()
        let first = journey.allCoordinates.first!
        let last = journey.allCoordinates.last!
        vm.loadJourney(journey)
        #expect(vm.fromPlace?.coordinate.longitude == first.longitude)
        #expect(vm.fromPlace?.coordinate.latitude == first.latitude)
        #expect(vm.toPlace?.coordinate.longitude == last.longitude)
        #expect(vm.toPlace?.coordinate.latitude == last.latitude)
    }

    @Test func testLoadJourneyClearsSearchResultsAndError() {
        vm.searchResults = [
            Place(id: "1", name: "Cambridge", near: nil, coordinate: Coordinate(longitude: 0, latitude: 0))
        ]
        vm.errorMessage = "stale error"
        vm.loadJourney(client.makeJourney())
        #expect(vm.searchResults.isEmpty)
        #expect(vm.errorMessage == nil)
    }

    // MARK: - Trip planning (Stage B)

    private func place(_ name: String, latitude: Double, longitude: Double) -> Place {
        Place(id: UUID().uuidString, name: name, near: nil,
              coordinate: Coordinate(longitude: longitude, latitude: latitude))
    }

    private var station: Place { place("Station", latitude: 52.1940, longitude: 0.1370) }
    private var cafe: Place { place("Mill Road Cafe", latitude: 52.1990, longitude: 0.1400) }
    private var grantchester: Place { place("Grantchester", latitude: 52.1780, longitude: 0.0950) }

    /// True when every recorded `planJourney` call in `calls` starts at `start` and ends at `end`.
    private func calls(_ calls: ArraySlice<(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D, plan: RoutePlan)>,
                       from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> Bool {
        !calls.isEmpty && calls.allSatisfy {
            $0.from.latitude == start.latitude && $0.from.longitude == start.longitude
                && $0.to.latitude == end.latitude && $0.to.longitude == end.longitude
        }
    }

    @Test func planTripFromCurrentLocationPlansAllThreeAndRecordsRecent() async {
        let here = locationService.coordinateToReturn
        let destination = cafe
        await vm.planTrip(to: destination)
        #expect(client.planJourneyCalls.count == 3)
        #expect(Set(client.planJourneyCalls.map(\.plan)) == [.quietest, .balanced, .fastest])
        #expect(calls(client.planJourneyCalls[...], from: here, to: destination.clCoordinate))
        #expect(vm.fromPlace?.name == "Current Location")
        #expect(vm.toPlace == destination)
        #expect(vm.startRowTitle == "Current location")
        #expect(vm.startIsCurrentLocation)
        #expect(vm.hasTrip)
        #expect(!vm.needsStartChoice)
        #expect(!vm.isLoading)
        #expect(vm.searchResults.isEmpty)
        #expect(recents.trips.count == 1)
        #expect(recents.trips.first?.start == nil)
        #expect(recents.trips.first?.destination.name == destination.name)
    }

    @Test func planTripWithStartPlansFromIt() async {
        let start = station
        let destination = cafe
        await vm.planTrip(to: destination, from: start)
        #expect(client.planJourneyCalls.count == 3)
        #expect(calls(client.planJourneyCalls[...], from: start.clCoordinate, to: destination.clCoordinate))
        #expect(vm.fromPlace == start)
        #expect(vm.tripStart == start)
        #expect(vm.startRowTitle == start.name)
        #expect(!vm.startIsCurrentLocation)
        #expect(recents.trips.count == 1)
        #expect(recents.trips.first?.start?.name == start.name)
    }

    @Test func planTripPermissionDeniedNeedsStartChoice() async {
        for error in [LocationServiceError.permissionDenied, .restricted] {
            let (vm, recents, client) = makeTripVM()
            locationService.errorToThrow = error
            await vm.planTrip(to: cafe)
            #expect(vm.isPresentingLocationPermissionAlert)
            #expect(vm.errorMessage == nil)
            #expect(vm.needsStartChoice)
            #expect(vm.startRowTitle == "Choose a start")
            #expect(client.planJourneyCalls.isEmpty)
            #expect(vm.hasTrip)
            #expect(vm.fromPlace == nil)
            #expect(vm.routeOptions.isEmpty)
            #expect(!vm.isLoading)
            #expect(recents.trips.isEmpty)
        }
    }

    @Test func planTripUnavailableSetsErrorAndNeedsStart() async {
        locationService.errorToThrow = LocationServiceError.unavailable
        await vm.planTrip(to: cafe)
        #expect(vm.errorMessage == "Couldn't get your current location. Please try again.")
        #expect(!vm.isPresentingLocationPermissionAlert)
        #expect(vm.needsStartChoice)
        #expect(vm.startRowTitle == "Choose a start")
        #expect(client.planJourneyCalls.isEmpty)
        #expect(vm.hasTrip)
        #expect(!vm.isLoading)
        #expect(recents.trips.isEmpty)
    }

    @Test func choosingAStartAfterDenialPlansFromIt() async {
        locationService.errorToThrow = LocationServiceError.permissionDenied
        let start = station
        let destination = cafe
        await vm.planTrip(to: destination)
        await vm.changeStart(to: start)
        #expect(!vm.needsStartChoice)
        #expect(vm.startRowTitle == start.name)
        #expect(calls(client.planJourneyCalls[...], from: start.clCoordinate, to: destination.clCoordinate))
        #expect(vm.currentJourney != nil)
        #expect(recents.trips.count == 1)
    }

    @Test func changeStartReplansAndKeepsDestination() async {
        let start = station
        let destination = cafe
        await vm.planTrip(to: destination)
        await vm.changeStart(to: start)
        #expect(client.planJourneyCalls.count == 6)
        #expect(calls(client.planJourneyCalls.suffix(3), from: start.clCoordinate, to: destination.clCoordinate))
        #expect(vm.toPlace == destination)
        #expect(vm.fromPlace == start)
        #expect(vm.startRowTitle == start.name)
        #expect(recents.trips.count == 2)
        #expect(recents.trips.first?.start?.name == start.name)
    }

    @Test func changeStartToNilReturnsToCurrentLocation() async {
        let here = locationService.coordinateToReturn
        let destination = cafe
        await vm.planTrip(to: destination, from: station)
        await vm.changeStart(to: nil)
        #expect(vm.tripStart == nil)
        #expect(vm.startIsCurrentLocation)
        #expect(vm.startRowTitle == "Current location")
        #expect(vm.fromPlace?.name == "Current Location")
        #expect(client.planJourneyCalls.count == 6)
        #expect(calls(client.planJourneyCalls.suffix(3), from: here, to: destination.clCoordinate))
    }

    @Test func changeStartWithoutTripDoesNothing() async {
        await vm.changeStart(to: station)
        #expect(vm.tripStart == nil)
        #expect(!vm.hasTrip)
        #expect(client.planJourneyCalls.isEmpty)
        #expect(recents.trips.isEmpty)
    }

    @Test func changeDestinationKeepsChosenStart() async {
        let start = station
        let second = grantchester
        await vm.planTrip(to: cafe, from: start)
        await vm.changeDestination(to: second)
        #expect(vm.tripStart == start)
        #expect(vm.toPlace == second)
        #expect(client.planJourneyCalls.count == 6)
        #expect(calls(client.planJourneyCalls.suffix(3), from: start.clCoordinate, to: second.clCoordinate))
        #expect(recents.trips.first?.destination.name == second.name)
    }

    @Test func chosenStartSurvivesPlanSwitch() async {
        client.journeysByPlan = [
            .quietest: client.makeJourney(plan: .quietest),
            .balanced: client.makeJourney(plan: .balanced),
            .fastest: client.makeJourney(plan: .fastest)
        ]
        let start = station
        await vm.planTrip(to: cafe, from: start)
        vm.selectedPlan = .fastest
        #expect(vm.tripStart == start)
        #expect(vm.startRowTitle == start.name)
        #expect(vm.currentJourney?.plan == .fastest)
    }

    @Test func clearRouteResetsStart() async {
        await vm.planTrip(to: cafe, from: station)
        vm.clearRoute()
        #expect(vm.tripStart == nil)
        #expect(!vm.needsStartChoice)
        #expect(!vm.hasTrip)
    }

    @Test func clearRouteResetsNeedsStartChoice() async {
        locationService.errorToThrow = LocationServiceError.permissionDenied
        await vm.planTrip(to: cafe)
        vm.clearRoute()
        #expect(!vm.needsStartChoice)
        #expect(vm.startRowTitle == "Current location")
    }

    @Test func changeDestinationWhileStartNeededDoesNotPlanOrAlert() async {
        locationService.errorToThrow = LocationServiceError.permissionDenied
        await vm.planTrip(to: cafe)
        vm.isPresentingLocationPermissionAlert = false
        let second = grantchester
        await vm.changeDestination(to: second)
        #expect(client.planJourneyCalls.isEmpty)
        #expect(!vm.isPresentingLocationPermissionAlert)
        #expect(vm.toPlace == second)
        #expect(vm.needsStartChoice)
        #expect(!vm.isLoading)
    }

    @Test func allPlansFailingRecordsNoRecent() async {
        client.shouldThrow = URLError(.notConnectedToInternet)
        await vm.planTrip(to: cafe)
        #expect(vm.routeOptions.count == 3)
        #expect(vm.currentJourney == nil)
        #expect(recents.trips.isEmpty)
        #expect(!vm.isLoading)
    }

    @Test func onePlanSucceedingRecordsRecent() async {
        client.errorsByPlan = [.quietest: URLError(.timedOut), .balanced: URLError(.timedOut)]
        await vm.planTrip(to: cafe)
        #expect(recents.trips.count == 1)
    }

    // MARK: - Favourites

    private func favourite(journeyID: Int = 42, plan: RoutePlan = .quietest,
                           startName: String? = "Station", endName: String? = "Mill Road Cafe") -> SavedRoute {
        SavedRoute(journeyID: journeyID, name: "Commute", plan: plan, distanceMetres: 4200,
                   timeSeconds: 1080, savedAt: Date(), startName: startName, endName: endName)
    }

    @Test func loadFavouriteShowsRouteWithStoredNames() async {
        let route = favourite()
        var loadingDuringFetch = false
        client.onReloadJourney = { [vm] in loadingDuringFetch = vm.isLoading }
        await vm.loadFavourite(route)
        #expect(loadingDuringFetch)
        #expect(!vm.isLoading)
        #expect(vm.currentJourney?.number == route.journeyID)
        #expect(vm.selectedPlan == route.plan)
        #expect(vm.fromPlace?.name == "Station")
        #expect(vm.toPlace?.name == "Mill Road Cafe")
        #expect(vm.startRowTitle == "Station")
        #expect(vm.hasTrip)
        #expect(!vm.needsStartChoice)
        #expect(vm.errorMessage == nil)
        #expect(recents.trips.isEmpty)
        #expect(client.planJourneyCalls.isEmpty)
    }

    @Test func loadFavouriteWithoutNamesUsesStartEnd() async {
        await vm.loadFavourite(favourite(startName: nil, endName: nil))
        #expect(vm.fromPlace?.name == "Start")
        #expect(vm.toPlace?.name == "End")
        #expect(vm.startRowTitle == "Start")
    }

    @Test func loadFavouriteFailureSetsError() async {
        client.shouldThrow = URLError(.notConnectedToInternet)
        await vm.loadFavourite(favourite())
        #expect(vm.errorMessage != nil)
        #expect(!vm.isLoading)
        #expect(vm.currentJourney == nil)
        #expect(!vm.hasTrip)
    }

    @Test func loadJourneyUsesGivenNamesAndAdoptsStart() {
        vm.loadJourney(client.makeJourney(), startName: "Home", endName: "Work")
        #expect(vm.fromPlace?.name == "Home")
        #expect(vm.toPlace?.name == "Work")
        #expect(vm.tripStart == vm.fromPlace)
        #expect(vm.startRowTitle == "Home")
    }

    // MARK: - Stale results

    @Test func lateResultAfterClearRouteIsIgnored() async {
        client.onPlanJourney = { [vm] in vm.clearRoute() }
        await vm.planTrip(to: cafe)
        #expect(vm.routeOptions.isEmpty)
        #expect(!vm.hasTrip)
        #expect(!vm.isLoading)
        #expect(vm.fromPlace == nil)
        #expect(recents.trips.isEmpty)
    }

    @Test func lateFavouriteAfterClearRouteIsIgnored() async {
        client.onReloadJourney = { [vm] in vm.clearRoute() }
        await vm.loadFavourite(favourite())
        #expect(vm.routeOptions.isEmpty)
        #expect(vm.currentJourney == nil)
        #expect(!vm.hasTrip)
        #expect(!vm.isLoading)
        #expect(vm.fromPlace == nil)
    }

    @Test func newerPlanTripWinsOverAnOlderOneStillInFlight() async {
        let newer = grantchester
        let start = station
        let hasStartedNewer = OneShot()
        client.onPlanJourney = { [vm] in
            guard !hasStartedNewer.fired else { return }
            hasStartedNewer.fired = true
            await vm.planTrip(to: newer, from: start)
        }
        await vm.planTrip(to: cafe, from: start)
        #expect(vm.toPlace?.name == "Grantchester")
        #expect(vm.fromPlace?.name == "Station")
        #expect(!vm.isLoading)
        #expect(recents.trips.map(\.destination.name) == ["Grantchester"])
    }

    @Test func loadJourneyDuringPlanResetsLoadingAndWins() async {
        let loaded = client.makeJourney(id: 99, plan: .fastest)
        client.onPlanJourney = { [vm] in vm.loadJourney(loaded) }
        await vm.planTrip(to: cafe)
        #expect(!vm.isLoading)
        #expect(vm.currentJourney?.number == 99)
        #expect(vm.routeOptions.count == 1)
        #expect(recents.trips.isEmpty)
    }

    @Test func clearRouteDuringLocationFetchStopsThePlan() async {
        locationService.onCurrentLocation = { [vm] in vm.clearRoute() }
        await vm.planTrip(to: cafe)
        #expect(client.planJourneyCalls.isEmpty)
        #expect(!vm.hasTrip)
        #expect(!vm.isLoading)
        #expect(vm.fromPlace == nil)
        #expect(!vm.needsStartChoice)
        #expect(recents.trips.isEmpty)
    }

    @Test func staleLocationDenialShowsNoAlertOrError() async {
        locationService.errorToThrow = LocationServiceError.permissionDenied
        locationService.onCurrentLocation = { [vm] in vm.clearRoute() }
        await vm.planTrip(to: cafe)
        #expect(!vm.isPresentingLocationPermissionAlert)
        #expect(vm.errorMessage == nil)
        #expect(!vm.needsStartChoice)
        #expect(!vm.isLoading)
    }

    @Test func lateFavouriteFailureAfterClearRouteSetsNoError() async {
        client.shouldThrow = URLError(.notConnectedToInternet)
        client.onReloadJourney = { [vm] in vm.clearRoute() }
        await vm.loadFavourite(favourite())
        #expect(vm.errorMessage == nil)
        #expect(!vm.isLoading)
    }

    @Test func testIsLocationAuthorizedReflectsLocationService() {
        locationService.isAuthorized = false
        #expect(!vm.isLocationAuthorized)
        locationService.isAuthorized = true
        #expect(vm.isLocationAuthorized)
    }

    @Test func testCenterOnCurrentLocationSucceedsWithoutTouchingWaypointsOrRoute() async {
        locationService.coordinateToReturn = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1)
        let fix = await vm.centerOnCurrentLocation()
        #expect(fix?.latitude == 51.5)
        #expect(fix?.longitude == -0.1)
        #expect(vm.fromPlace == nil)
        #expect(vm.toPlace == nil)
        #expect(vm.routeOptions.isEmpty)
        #expect(!vm.isLoading)
    }

    @Test func testCenterOnCurrentLocationPermissionDeniedPresentsAlert() async {
        locationService.errorToThrow = LocationServiceError.permissionDenied
        let fix = await vm.centerOnCurrentLocation()
        #expect(fix == nil)
        #expect(vm.isPresentingLocationPermissionAlert)
        #expect(vm.errorMessage == nil)
        #expect(!vm.isLoading)
    }

    @Test func testCenterOnCurrentLocationRestrictedPresentsAlert() async {
        locationService.errorToThrow = LocationServiceError.restricted
        let fix = await vm.centerOnCurrentLocation()
        #expect(fix == nil)
        #expect(vm.isPresentingLocationPermissionAlert)
        #expect(!vm.isLoading)
    }

    @Test func testCenterOnCurrentLocationUnavailableSetsErrorMessage() async {
        locationService.errorToThrow = LocationServiceError.unavailable
        let fix = await vm.centerOnCurrentLocation()
        #expect(fix == nil)
        #expect(vm.errorMessage != nil)
        #expect(!vm.isPresentingLocationPermissionAlert)
        #expect(!vm.isLoading)
    }

    @Test func testSearchTextChangedWithEmptyQueryClearsResultsImmediately() {
        vm.searchResults = [
            Place(id: "1", name: "Cambridge", near: nil, coordinate: Coordinate(longitude: 0, latitude: 0))
        ]
        vm.searchTextChanged("")
        #expect(vm.searchResults.isEmpty)
    }

    // The debounce tests await `searchDebounceTask` itself rather than polling with
    // `waitUntil`: CI clones can stall the main actor for longer than any wall-clock
    // deadline, and the debounce timer, the search and the poll all need it. Keystrokes
    // are sent back-to-back (not separated by real sleeps) so a stall can't let an
    // earlier debounce fire before the next keystroke arrives.

    @Test func testSearchTextChangedDebouncesAndSearches() async throws {
        vm.searchDebounceMilliseconds = 100
        searchProvider.resultsToReturn = [
            Place(id: "1", name: "Cambridge", near: "Cambridgeshire",
                  coordinate: Coordinate(longitude: 0.1218, latitude: 52.2053))
        ]
        vm.searchTextChanged("Cambridge")
        #expect(searchProvider.queriesReceived.isEmpty)
        await vm.searchDebounceTask?.value
        #expect(vm.searchResults.count == 1)
        #expect(searchProvider.queriesReceived.map(\.query) == ["Cambridge"])
    }

    @Test func testSearchTextChangedCancelsPendingSearchOnRapidTyping() async throws {
        vm.searchDebounceMilliseconds = 150
        searchProvider.resultsToReturn = [
            Place(id: "1", name: "Cambridge", near: nil, coordinate: Coordinate(longitude: 0, latitude: 0))
        ]
        vm.searchTextChanged("Ca")
        let supersededDebounce = try #require(vm.searchDebounceTask)
        vm.searchTextChanged("Cambridge")
        await supersededDebounce.value
        await vm.searchDebounceTask?.value
        #expect(searchProvider.queriesReceived.map(\.query) == ["Cambridge"])
    }

    @Test func testSearchTextChangedDoesNotSetErrorMessageWhenDebounceFires() async throws {
        vm.searchDebounceMilliseconds = 10
        searchProvider.resultsToReturn = [
            Place(id: "1", name: "Cambridge", near: nil, coordinate: Coordinate(longitude: 0, latitude: 0))
        ]
        vm.searchTextChanged("Cambridge")
        await vm.searchDebounceTask?.value
        #expect(vm.errorMessage == nil)
        #expect(vm.searchResults.count == 1)
    }

    @Test func testSearchTextChangedDoesNotSetErrorMessageWhenInFlightSearchIsSuperseded() async throws {
        vm.searchDebounceMilliseconds = 10
        // "Ca"'s request stays in flight until it's cancelled, so the next keystroke is
        // guaranteed to supersede an in-flight search rather than a pending debounce.
        searchProvider.queriesHeldUntilCancelled = ["Ca"]
        searchProvider.resultsToReturn = [
            Place(id: "1", name: "Cambridge", near: nil, coordinate: Coordinate(longitude: 0, latitude: 0))
        ]
        await withCheckedContinuation { started in
            searchProvider.onSearchStarted = { query in
                if query == "Ca" { started.resume() }
            }
            vm.searchTextChanged("Ca")
        }
        let supersededSearch = try #require(vm.searchDebounceTask)
        vm.searchTextChanged("Cambridge")
        await supersededSearch.value
        await vm.searchDebounceTask?.value
        #expect(vm.errorMessage == nil)
        #expect(vm.searchResults.count == 1)
        #expect(searchProvider.queriesReceived.map(\.query) == ["Cambridge"])
    }

    @Test func testInitSetsSelectedPlanFromInitialValue() {
        let vm2 = MapViewModel(apiClient: client, locationService: locationService, searchProvider: searchProvider, initialSelectedPlan: .fastest)
        #expect(vm2.selectedPlan == .fastest)
    }

    @Test func testPlanRouteAllPlansSucceedPopulatesRouteOptions() async {
        client.journeysByPlan = [
            .quietest: client.makeJourney(plan: .quietest),
            .balanced: client.makeJourney(plan: .balanced),
            .fastest: client.makeJourney(plan: .fastest)
        ]
        let from = CLLocationCoordinate2D(latitude: 52.2054, longitude: 0.1132)
        let to   = CLLocationCoordinate2D(latitude: 52.1952, longitude: 0.1201)
        await vm.planRoute(from: from, to: to)
        #expect(vm.routeOptions.count == 3)
        #expect(vm.routeOptions.allSatisfy { $0.journey != nil })
        #expect(vm.currentJourney?.plan == .balanced)
    }

    @Test func testPlanRoutePartialFailureOnSelectedPlanFallsBackToFirstSuccess() async {
        client.journeysByPlan = [
            .quietest: client.makeJourney(plan: .quietest),
            .fastest: client.makeJourney(plan: .fastest)
        ]
        client.errorsByPlan = [.balanced: NSError(domain: "Test", code: 1)]
        let c = CLLocationCoordinate2D(latitude: 52.2054, longitude: 0.1132)
        await vm.planRoute(from: c, to: c)
        #expect(vm.selectedPlan == .quietest)
        #expect(vm.currentJourney?.plan == .quietest)
    }

    @Test func testPlanRoutePartialFailureOnNonSelectedPlanKeepsSelection() async {
        client.journeysByPlan = [
            .balanced: client.makeJourney(plan: .balanced),
            .quietest: client.makeJourney(plan: .quietest)
        ]
        client.errorsByPlan = [.fastest: NSError(domain: "Test", code: 1)]
        let c = CLLocationCoordinate2D(latitude: 52.2054, longitude: 0.1132)
        await vm.planRoute(from: c, to: c)
        #expect(vm.selectedPlan == .balanced)
        #expect(vm.currentJourney?.plan == .balanced)
        let fastestOption = vm.routeOptions.first { $0.plan == .fastest }
        #expect(fastestOption?.journey == nil)
        #expect(fastestOption?.errorMessage != nil)
    }

    @Test func testSelectingDifferentPlanUpdatesCurrentJourney() async {
        client.journeysByPlan = [
            .quietest: client.makeJourney(plan: .quietest),
            .balanced: client.makeJourney(plan: .balanced),
            .fastest: client.makeJourney(plan: .fastest)
        ]
        let c = CLLocationCoordinate2D(latitude: 52.2054, longitude: 0.1132)
        await vm.planRoute(from: c, to: c)
        vm.selectedPlan = .fastest
        #expect(vm.currentJourney?.plan == .fastest)
    }

    @Test func testLoadJourneySetsSelectedPlanToJourneysPlan() {
        let journey = client.makeJourney(plan: .fastest)
        vm.loadJourney(journey)
        #expect(vm.selectedPlan == .fastest)
        #expect(vm.currentJourney == journey)
    }

    @Test func testBiasCoordinateSetWhenLocationAuthorized() async throws {
        locationService.isAuthorized = true
        locationService.coordinateToReturn = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1)
        let vm2 = MapViewModel(apiClient: client, locationService: locationService, searchProvider: searchProvider)
        vm2.loadBiasCoordinateIfAuthorized()
        try await waitUntil { vm2.biasCoordinate != nil }
        #expect(vm2.biasCoordinate?.latitude == 51.5)
        #expect(vm2.biasCoordinate?.longitude == -0.1)
    }

    @Test func testBiasCoordinateNotSetWhenLocationUnauthorized() async throws {
        locationService.isAuthorized = false
        let vm2 = MapViewModel(apiClient: client, locationService: locationService, searchProvider: searchProvider)
        vm2.loadBiasCoordinateIfAuthorized()
        try await Task.sleep(for: .milliseconds(50))
        #expect(vm2.biasCoordinate == nil)
    }

    @Test func testSearchPassesBiasCoordinateToProvider() async throws {
        locationService.isAuthorized = true
        locationService.coordinateToReturn = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1)
        let vm2 = MapViewModel(apiClient: client, locationService: locationService, searchProvider: searchProvider)
        vm2.loadBiasCoordinateIfAuthorized()
        try await waitUntil { vm2.biasCoordinate != nil }
        await vm2.search(query: "Cambridge")
        #expect(searchProvider.queriesReceived.last?.near?.latitude == 51.5)
        #expect(searchProvider.queriesReceived.last?.near?.longitude == -0.1)
    }

    /// Proves the side effect moved out of `init`: constructing a
    /// `MapViewModel` with an already-authorized location service must not,
    /// on its own, populate `biasCoordinate` — only an explicit
    /// `loadBiasCoordinateIfAuthorized()` call should trigger the fetch.
    /// This guards against the GPS-fetch-on-every-discarded-reconstruction
    /// bug `MapView` previously had via `@State(initialValue:)`.
    @Test func testInitAloneDoesNotPopulateBiasCoordinateEvenWhenAuthorized() async throws {
        locationService.isAuthorized = true
        locationService.coordinateToReturn = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1)
        let vm2 = MapViewModel(apiClient: client, locationService: locationService, searchProvider: searchProvider)
        // Give any errant background work a chance to run before asserting.
        try await Task.sleep(for: .milliseconds(50))
        #expect(vm2.biasCoordinate == nil)
    }

    @Test func testSearchPassesNilNearWhenNoBiasCoordinate() async throws {
        await vm.search(query: "Cambridge")
        #expect(searchProvider.queriesReceived.last?.near == nil)
    }

    // MARK: - prepareNavigation

    @Test func prepareNavigationSucceedsWhenALocationFixIsAvailable() async {
        let ready = await vm.prepareNavigation()
        #expect(ready)
        #expect(!vm.isLoading)
        #expect(vm.errorMessage == nil)
        #expect(!vm.isPresentingLocationPermissionAlert)
    }

    @Test func prepareNavigationOffersSettingsWhenPermissionIsDeniedOrRestricted() async {
        for error in [LocationServiceError.permissionDenied, .restricted] {
            vm.isPresentingLocationPermissionAlert = false
            locationService.errorToThrow = error
            let ready = await vm.prepareNavigation()
            #expect(!ready)
            #expect(vm.isPresentingLocationPermissionAlert)
            #expect(!vm.isLoading)
        }
    }

    @Test func prepareNavigationShowsAGenericErrorWhenLocationIsUnavailable() async {
        locationService.errorToThrow = LocationServiceError.unavailable
        let ready = await vm.prepareNavigation()
        #expect(!ready)
        #expect(vm.errorMessage == "Couldn't get your current location. Please try again.")
        #expect(!vm.isPresentingLocationPermissionAlert)
    }

    @Test func prepareNavigationNeverTouchesWaypointsOrRoutes() async {
        _ = await vm.prepareNavigation()
        #expect(vm.fromPlace == nil)
        #expect(vm.toPlace == nil)
        #expect(vm.routeOptions.isEmpty)
    }

    // MARK: - Elevation scrubber (GitHub #33)

    private func elevatedJourney(plan: RoutePlan = .balanced) -> Journey {
        Journey(
            number: 1, plan: plan, lengthMetres: 100, timeSeconds: 60,
            segments: [
                Segment(number: 1, name: "Hill", distanceMetres: 100, timeSeconds: 60, turn: nil,
                        points: [Coordinate(longitude: 0.1132, latitude: 52.2054),
                                 Coordinate(longitude: 0.1140, latitude: 52.2060)],
                        elevations: [10, 20], pointDistances: [0, 100])
            ]
        )
    }

    @Test func scrubPositionFollowsScrubDistance() {
        vm.loadJourney(elevatedJourney())
        vm.scrubDistance = 50
        #expect(vm.scrubPosition?.elevationMetres == 15)
    }

    @Test func scrubPositionNilWithoutElevationData() {
        vm.loadJourney(client.makeJourney())
        vm.scrubDistance = 50
        #expect(vm.scrubPosition == nil)
    }

    @Test func dismissScrubberClearsIt() {
        vm.loadJourney(elevatedJourney())
        vm.scrubDistance = 50
        vm.dismissScrubber()
        #expect(vm.scrubDistance == nil)
    }

    @Test func changingPlanClearsScrub() {
        vm.loadJourney(elevatedJourney(plan: .balanced))
        vm.scrubDistance = 50
        vm.selectedPlan = .quietest
        #expect(vm.scrubDistance == nil)
    }

    @Test func reselectingSamePlanKeepsScrub() {
        vm.loadJourney(elevatedJourney(plan: .balanced))
        vm.scrubDistance = 50
        vm.selectedPlan = .balanced
        #expect(vm.scrubDistance == 50)
    }

    @Test func clearRouteClearsScrub() {
        vm.loadJourney(elevatedJourney())
        vm.scrubDistance = 50
        vm.clearRoute()
        #expect(vm.scrubDistance == nil)
    }

    @Test func loadJourneyClearsScrub() {
        vm.loadJourney(elevatedJourney())
        vm.scrubDistance = 50
        vm.loadJourney(elevatedJourney(plan: .balanced))
        #expect(vm.scrubDistance == nil)
    }

    @Test func planRouteClearsScrub() async {
        client.journeyToReturn = elevatedJourney()
        vm.loadJourney(elevatedJourney())
        vm.scrubDistance = 50
        let c = CLLocationCoordinate2D(latitude: 52.2, longitude: 0.11)
        await vm.planRoute(from: c, to: c)
        #expect(vm.scrubDistance == nil)
    }

    @Test func dragDuringPlanRouteDoesNotCarryOntoNewRoute() async {
        // The old route's chart stays on screen while the new one loads, so it can still be dragged.
        client.journeyToReturn = elevatedJourney()
        vm.loadJourney(elevatedJourney())
        client.onPlanJourney = { [vm] in vm.scrubDistance = 50 }
        let c = CLLocationCoordinate2D(latitude: 52.2, longitude: 0.11)
        await vm.planRoute(from: c, to: c)
        #expect(vm.scrubDistance == nil)
    }

    // MARK: - Safety notice (release step A5)

    private func makeVMWithFreshSafetyNotice() -> MapViewModel {
        let defaults = UserDefaults(suiteName: "MapViewModelTests-\(UUID().uuidString)")!
        return MapViewModel(apiClient: client, locationService: locationService, searchProvider: searchProvider,
                            safetyNotice: SafetyNoticeAcceptance(defaults: defaults))
    }

    @Test func startRequiresSafetyNoticeFirstTime() {
        let vm2 = makeVMWithFreshSafetyNotice()
        #expect(vm2.requestNavigationStart() == false)
        #expect(vm2.isPresentingSafetyNotice)
    }

    @Test func acceptingNoticeAllowsLaterStarts() {
        let vm2 = makeVMWithFreshSafetyNotice()
        _ = vm2.requestNavigationStart()
        vm2.acceptSafetyNotice()
        #expect(vm2.isPresentingSafetyNotice == false)
        #expect(vm2.requestNavigationStart())
        #expect(vm2.isPresentingSafetyNotice == false)
    }

    @Test func decliningNoticeDoesNotAccept() {
        let vm2 = makeVMWithFreshSafetyNotice()
        _ = vm2.requestNavigationStart()
        vm2.declineSafetyNotice()
        #expect(vm2.isPresentingSafetyNotice == false)
        #expect(vm2.requestNavigationStart() == false)
        #expect(vm2.isPresentingSafetyNotice)
    }
}

/// A flag a mock hook can flip once, so the hook acts only on the first call.
@MainActor
final class OneShot {
    var fired = false
}
