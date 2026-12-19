//
//  MapViewModel.swift
//  Wheel Routes
//

import Foundation
import CoreLocation
import Observation

/// Which search pick the interim `MapView` From/To picker is filling. `MapViewModel` no longer
/// uses it; it's kept only so `RootView`, `SavedLocationsView` and `MapView` compile until the
/// home screen replaces them (Stage B Task 7).
enum WaypointRole: Equatable { case from, to }

/// A place selected outside `MapView`'s own search flow (e.g. from
/// Saved Locations), paired with which waypoint it should fill. Interim, like `WaypointRole`.
struct PendingPlaceSelection: Equatable {
    let place: Place
    let role: WaypointRole
}

/// One of the three concurrently-fetched route plans shown on the map at
/// once. `journey` is nil and `errorMessage` is set when that plan's
/// request failed.
struct RouteOption: Identifiable, Equatable {
    var id: RoutePlan { plan }
    let plan: RoutePlan
    var journey: Journey?
    var errorMessage: String?

    /// True when this plan's request failed (no journey to show).
    var failed: Bool { journey == nil }
}

@Observable
@MainActor
final class MapViewModel {
    var searchResults: [Place] = []
    var fromPlace: Place?
    var toPlace: Place?
    var routeOptions: [RouteOption] = []
    /// The legend chips write this directly, so the scrub reset lives here rather than in a setter method.
    var selectedPlan: RoutePlan {
        didSet { if oldValue != selectedPlan { scrubDistance = nil } }
    }
    /// Elevation scrubber position, in metres along `currentJourney` (GitHub #33). `nil` = no line.
    var scrubDistance: Double?
    var isLoading = false
    var errorMessage: String?
    var isPresentingLocationPermissionAlert = false
    var searchDebounceMilliseconds: UInt64 = 300

    /// The rider's chosen start. `nil` means "from the current location". Lasts until `clearRoute()`.
    private(set) var tripStart: Place?
    /// True when the trip needs the current location but it couldn't be had (denied, restricted or
    /// unavailable): no plan is made until the rider picks a start.
    private(set) var needsStartChoice = false

    var hasTrip: Bool { toPlace != nil }
    var startIsCurrentLocation: Bool { tripStart == nil }

    /// The route screen's Start row.
    var startRowTitle: String {
        if needsStartChoice { return "Choose a start" }
        return tripStart?.name ?? "Current location"
    }

    /// Bumped by every operation that replaces the shown route (`planRoute`, `planTrip` and
    /// friends, `loadJourney`, `loadFavourite`, `clearRoute`). Async work captures it before
    /// awaiting and drops its result if it changed meanwhile, so a late answer can't bring back a
    /// route the rider went back from.
    private var planGeneration = 0

    /// The active route among `routeOptions` — feeds `ItineraryView`, Save, and GPX export.
    var currentJourney: Journey? { routeOptions.first { $0.plan == selectedPlan }?.journey }

    /// Where the elevation scrubber sits on the map — read by both map engines and the card readout.
    var scrubPosition: RoutePosition? {
        scrubDistance.flatMap { currentJourney?.position(atDistance: $0) }
    }

    func dismissScrubber() {
        scrubDistance = nil
    }

    /// Non-prompting read of whether location access is already granted —
    /// used by `MapView` to gate passive map auto-centering so it never
    /// triggers the system permission prompt at launch.
    var isLocationAuthorized: Bool { locationService.isAuthorized }

    private let apiClient: any APIClientProtocol
    private let locationService: any LocationServiceProtocol
    private let searchProvider: any LocationSearchProviding
    /// The pending (or running) debounced search from `searchTextChanged(_:)`.
    /// Read-only outside so tests can await it rather than poll against a
    /// wall-clock deadline.
    private(set) var searchDebounceTask: Task<Void, Never>?

    /// Best-effort location bias for `search(query:)`, populated by
    /// `loadBiasCoordinateIfAuthorized()` if location access is already
    /// authorized (never prompts). Deliberately not `private` — tests poll
    /// it directly to know when the background fetch has completed.
    var biasCoordinate: CLLocationCoordinate2D?

    /// True while the one-time safety notice should be shown before navigation starts.
    var isPresentingSafetyNotice = false
    private let safetyNotice: SafetyNoticeAcceptance
    /// Where successful trip plans are recorded. `nil` records nothing.
    private let recentTrips: RecentTripsViewModel?

    init(apiClient: any APIClientProtocol, locationService: any LocationServiceProtocol, searchProvider: any LocationSearchProviding, initialSelectedPlan: RoutePlan = .balanced, safetyNotice: SafetyNoticeAcceptance = SafetyNoticeAcceptance(), recentTrips: RecentTripsViewModel? = nil) {
        self.apiClient = apiClient
        self.locationService = locationService
        self.searchProvider = searchProvider
        self.selectedPlan = initialSelectedPlan
        self.safetyNotice = safetyNotice
        self.recentTrips = recentTrips
    }

    /// Called when the rider taps Start. Returns `true` if navigation may go ahead. Until the
    /// rider has accepted `SafetyNotice`, it presents the notice instead and returns `false`;
    /// `acceptSafetyNotice()` then lets the caller continue.
    func requestNavigationStart() -> Bool {
        if safetyNotice.isAccepted { return true }
        isPresentingSafetyNotice = true
        return false
    }

    /// Records acceptance, so the notice never shows before navigation again.
    func acceptSafetyNotice() {
        safetyNotice.accept()
        isPresentingSafetyNotice = false
    }

    /// Dismisses the notice without accepting it: the next Start shows it again.
    func declineSafetyNotice() {
        isPresentingSafetyNotice = false
    }

    /// Best-effort, one-shot: bias search results toward the device's location
    /// if it's already authorized. Never triggers the permission prompt itself.
    /// Call this once from the owning view's lifecycle (not from init — init
    /// runs on every reconstruction of a throwaway MapViewModel value, even
    /// when @State discards it, so a side effect there would fire repeatedly).
    func loadBiasCoordinateIfAuthorized() {
        guard locationService.isAuthorized else { return }
        Task { [weak self] in
            guard let self else { return }
            guard let coordinate = try? await self.locationService.currentLocation() else { return }
            self.biasCoordinate = coordinate
        }
    }

    func search(query: String) async {
        guard !query.isEmpty else { searchResults = []; return }
        do {
            searchResults = try await searchProvider.search(query: query, near: biasCoordinate)
        } catch {
            // A newer keystroke may have cancelled this in-flight request via
            // searchTextChanged's debounce; that's not a user-facing error.
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Called as the user types in the search field to provide typeahead
    /// suggestions, debouncing so each keystroke doesn't fire its own
    /// network request.
    func searchTextChanged(_ text: String) {
        searchDebounceTask?.cancel()
        guard !text.isEmpty else { searchResults = []; return }
        let milliseconds = searchDebounceMilliseconds
        searchDebounceTask = Task {
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled else { return }
            await search(query: text)
        }
    }

    /// Fetches all 3 route plans concurrently and shows them together. If
    /// the currently selected plan's request fails but another succeeds,
    /// falls back to the first successful plan in quietest/balanced/fastest
    /// order, so a partially-successful fetch never leaves nothing selected.
    /// Results that arrive after the route was replaced or cleared are dropped.
    func planRoute(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async {
        _ = await fetchRoutes(from: from, to: to)
    }

    /// `planRoute(from:to:)`'s body. Returns `false` if the results were dropped as stale.
    private func fetchRoutes(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async -> Bool {
        planGeneration += 1
        let generation = planGeneration
        scrubDistance = nil
        isLoading = true
        async let quietest = fetchOption(.quietest, from: from, to: to)
        async let balanced = fetchOption(.balanced, from: from, to: to)
        async let fastest = fetchOption(.fastest, from: from, to: to)
        let options = [await quietest, await balanced, await fastest]
        // Superseded: whoever bumped the generation owns `isLoading` now.
        guard generation == planGeneration else { return false }
        routeOptions = options
        // Cleared again here: the old route's chart stays draggable while the fetch is in flight.
        scrubDistance = nil
        if routeOptions.first(where: { $0.plan == selectedPlan })?.journey == nil,
           let fallback = routeOptions.first(where: { $0.journey != nil }) {
            selectedPlan = fallback.plan
        }
        isLoading = false
        return true
    }

    private func fetchOption(_ plan: RoutePlan, from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) async -> RouteOption {
        do {
            let journey = try await apiClient.planJourney(from: from, to: to, plan: plan)
            return RouteOption(plan: plan, journey: journey, errorMessage: nil)
        } catch {
            return RouteOption(plan: plan, journey: nil, errorMessage: error.localizedDescription)
        }
    }

    /// Also resets the chosen start, and drops any plan or favourite reload still in flight.
    func clearRoute() {
        planGeneration += 1
        isLoading = false
        tripStart = nil
        needsStartChoice = false
        scrubDistance = nil
        routeOptions = []
        fromPlace = nil
        toPlace = nil
        searchResults = []
        errorMessage = nil
    }

    /// Populates the map from a journey obtained outside the normal
    /// search flow (a reloaded favourite), deriving from/to markers from the
    /// journey's own coordinates, named `startName ?? "Start"` and
    /// `endName ?? "End"`. The start marker becomes the trip's chosen start,
    /// so changing the destination keeps planning from it. Shows only that
    /// one journey — does not fetch comparison routes for the other two plans,
    /// since reloading a specific saved route is a distinct flow from fresh planning.
    func loadJourney(_ journey: Journey, startName: String? = nil, endName: String? = nil) {
        // Supersedes any plan, location fetch or reload in flight; those drop their results and
        // leave `isLoading` to this, so it must reset it.
        planGeneration += 1
        isLoading = false
        scrubDistance = nil
        routeOptions = [RouteOption(plan: journey.plan, journey: journey, errorMessage: nil)]
        selectedPlan = journey.plan
        searchResults = []
        errorMessage = nil
        let coordinates = journey.allCoordinates
        fromPlace = coordinates.first.map {
            Place(id: UUID().uuidString, name: startName ?? "Start", near: nil,
                  coordinate: Coordinate(longitude: $0.longitude, latitude: $0.latitude))
        }
        toPlace = coordinates.last.map {
            Place(id: UUID().uuidString, name: endName ?? "End", near: nil,
                  coordinate: Coordinate(longitude: $0.longitude, latitude: $0.latitude))
        }
        tripStart = fromPlace
        needsStartChoice = false
    }

    /// Reloads a favourite's exact route by its CycleStreets itinerary ID and shows it with the
    /// stored start and end names. Never records a recent trip. A failure goes to `errorMessage`;
    /// a result that arrives after the rider went back is dropped.
    func loadFavourite(_ route: SavedRoute) async {
        planGeneration += 1
        let generation = planGeneration
        isLoading = true
        do {
            let journey = try await apiClient.reloadJourney(itineraryID: route.journeyID, plan: route.plan)
            guard generation == planGeneration else { return }
            isLoading = false
            loadJourney(journey, startName: route.startName, endName: route.endName)
        } catch {
            guard generation == planGeneration else { return }
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    /// Plans all three route types to `destination`, from `start` or, when `start` is `nil`, from
    /// the current location (asking for permission in context the first time). Records a recent
    /// trip once at least one plan succeeds.
    func planTrip(to destination: Place, from start: Place? = nil) async {
        toPlace = destination
        tripStart = start
        needsStartChoice = false
        await planCurrentTrip()
    }

    /// Re-plans the current trip from `start` (`nil` = the current location), keeping the
    /// destination. Does nothing without a trip.
    func changeStart(to start: Place?) async {
        guard hasTrip else { return }
        tripStart = start
        needsStartChoice = false
        await planCurrentTrip()
    }

    /// Re-plans the current trip to `destination`, keeping the chosen start. While the trip is
    /// waiting for the rider to choose a start, it only records the destination: no location
    /// fetch, so the permission alert isn't shown again.
    func changeDestination(to destination: Place) async {
        toPlace = destination
        if needsStartChoice && tripStart == nil { return }
        await planCurrentTrip()
    }

    /// Shared by `planTrip`, `changeStart` and `changeDestination` once `toPlace`/`tripStart` are set.
    private func planCurrentTrip() async {
        guard let destination = toPlace else { return }
        planGeneration += 1
        let generation = planGeneration
        let start = tripStart
        let from: Place
        if let start {
            from = start
        } else {
            let here = await currentLocationPlace()
            guard generation == planGeneration else { return }
            guard let here else {
                fromPlace = nil
                routeOptions = []
                needsStartChoice = true
                return
            }
            from = here
        }
        fromPlace = from
        let isCurrent = await fetchRoutes(from: from.clCoordinate, to: destination.clCoordinate)
        if isCurrent && routeOptions.contains(where: { $0.journey != nil }) {
            recentTrips?.record(start: start, destination: destination)
        }
    }

    /// Fetches the device's current location as a `Place` named literally
    /// `Place.currentLocationName` (no reverse geocoding), or `nil` on failure. On
    /// `.permissionDenied`/`.restricted` it sets `isPresentingLocationPermissionAlert` instead of
    /// `errorMessage`, so `MapView` can offer a direct link to Settings; other failures set
    /// `errorMessage`. `isLoading` is always reset. The place is never added to `searchResults`,
    /// so it can't be bookmarked under a name that goes stale. Results that arrive after a newer
    /// plan or `clearRoute()` change nothing.
    private func currentLocationPlace() async -> Place? {
        let generation = planGeneration
        isLoading = true
        do {
            let coordinate = try await locationService.currentLocation()
            guard generation == planGeneration else { return nil }
            isLoading = false
            return Place(
                id: UUID().uuidString, name: Place.currentLocationName, near: nil,
                coordinate: Coordinate(longitude: coordinate.longitude, latitude: coordinate.latitude)
            )
        } catch LocationServiceError.permissionDenied, LocationServiceError.restricted {
            guard generation == planGeneration else { return nil }
            isLoading = false
            isPresentingLocationPermissionAlert = true
            return nil
        } catch {
            guard generation == planGeneration else { return nil }
            isLoading = false
            errorMessage = "Couldn't get your current location. Please try again."
            return nil
        }
    }

    /// Fetches the device's current location purely to recenter the map
    /// camera. Unlike `planTrip(to:from:)`, this never touches
    /// `fromPlace`/`toPlace` or triggers route planning. The caller doesn't
    /// need the coordinate itself: on success it switches the map camera
    /// into the frameworks' own follow-user-location tracking mode rather
    /// than centering on a point held here. Error handling is
    /// `confirmCurrentLocationAvailable()`'s.
    @discardableResult
    func centerOnCurrentLocation() async -> Bool {
        await confirmCurrentLocationAvailable()
    }

    /// Gate before presenting turn-by-turn navigation. Ferrostar's own location
    /// provider assumes permission is already granted, so this confirms a real fix
    /// through the app's service first. That way a denial surfaces through the same
    /// "Location Access Needed" alert as everywhere else, instead of navigation
    /// silently showing no position. Error handling is
    /// `confirmCurrentLocationAvailable()`'s.
    func prepareNavigation() async -> Bool {
        await confirmCurrentLocationAvailable()
    }

    /// One-shot location fetch used only to confirm access, with the Map screen's
    /// shared error handling: `.permissionDenied`/`.restricted` set
    /// `isPresentingLocationPermissionAlert`, and other failures set `errorMessage`.
    private func confirmCurrentLocationAvailable() async -> Bool {
        isLoading = true
        do {
            _ = try await locationService.currentLocation()
            isLoading = false
            return true
        } catch LocationServiceError.permissionDenied, LocationServiceError.restricted {
            isLoading = false
            isPresentingLocationPermissionAlert = true
            return false
        } catch {
            isLoading = false
            errorMessage = "Couldn't get your current location. Please try again."
            return false
        }
    }
}
