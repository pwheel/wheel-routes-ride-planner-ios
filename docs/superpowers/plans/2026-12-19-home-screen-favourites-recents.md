# Home Screen, Favourites and Recent Trips Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Stage B (coordination package 5): split the Map screen's map drawing into its own component with no visible change (Part 1), then replace the tab bar with a Citymapper-style home screen, recent trips and favourite trips (Part 2).

**Architecture:** `MapView` stays the one screen that owns `MapViewModel`. Its map drawing moves to a new stateless `RouteMapView`. Part 2 adds a `RecentTrip` model with its own JSON store, extends `SavedRoute`/`SavedLocation` with optional fields, moves trip planning ("from current location unless a start was chosen") into `MapViewModel`, and swaps the top search bar for a bottom home panel / route card inside a single `NavigationStack`.

**Tech Stack:** Swift 6, SwiftUI, Observation, Swift Testing, MapKit, MapLibre (`swiftui-dsl` 0.25.0), Ferrostar 0.57.0.

**Spec:** [`docs/superpowers/specs/2026-12-19-home-screen-favourites-recents-design.md`](../specs/2026-12-19-home-screen-favourites-recents-design.md). Read it alongside this plan; acceptance criteria live there.

## Global Constraints

- Keep the exact pins: swiftui-dsl `0.25.0`, Ferrostar `0.57.0`. Don't touch package references.
- Never hand-edit `project.pbxproj` to add or remove source files (synced folders).
- Every `xcodebuild` needs `-skipMacroValidation`. Test runs also need `-parallel-testing-enabled NO`, and nothing else may be running `xcodebuild` (check `pgrep -fl xcodebuild` first). Destination: `-destination "platform=iOS Simulator,id=4BC79ACC-CBA4-442F-BC64-F217D861FC80"` (there are two devices named iPhone 17).
- Swift Testing only (`import Testing`, `@Test`, `#expect`). `MemberImportVisibility` is on: import every module whose members you use.
- `@Observable @MainActor final class` for view models; `Codable, Equatable` structs for models.
- Persistence stays JSON files in `Documents/`. Files written by the current release must load unchanged; new fields are optional when decoding.
- Location permission is never requested at launch.
- Recent trips never leave the phone.
- `docs/SPEC.md` is updated **in the same commit** as each screen, view model contract or persistence change (see each task). `PRIVACY.md` changes with any change to what's stored.
- Never print or `git add` `Wheel Routes/Resources/APIKey_dev.txt`.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

Test command used below as `TEST`:

```
xcodebuild test -project "Wheel Routes.xcodeproj" -scheme "Wheel Routes" -destination "platform=iOS Simulator,id=4BC79ACC-CBA4-442F-BC64-F217D861FC80" -skipMacroValidation -parallel-testing-enabled NO
```

Add `-only-testing:"Wheel RoutesTests/<Suite>"` for a targeted run. Build-only tasks use the same command with `build` instead of `test`.

## Review Focus

1. **Back while a plan or favourite reload is in flight.** The late result must not bring the route back after the rider has returned home. Pinned in Task 5 (`lateResultAfterClearRouteIsIgnored`, `lateFavouriteAfterClearRouteIsIgnored`).
2. **Every route type fails.** No recent may be recorded for a trip that produced no route. Pinned in Task 5 (`allPlansFailingRecordsNoRecent`).
3. **Near-duplicates with different starts.** The same destination from a chosen start must not replace the same destination from the current location. Pinned in Task 3 (`sameDestinationDifferentStartKeepsBoth`).
4. **Giving a place a second label.** Setting Home on the place that is Work moves it: one place carries at most one label, and each label sits on at most one place. Pinned in Task 4 (`settingHomeOnWorkPlaceMovesLabel`).
5. **Changing the destination while location is denied.** It must not plan, and must not show the alert again. Pinned in Task 5 (`changeDestinationWhileStartNeededDoesNotPlanOrAlert`).

---

## Part 1: Split the Map screen (no visible change)

### Task 1: Extract `RouteMapView`

**Files:**
- Create: `Wheel Routes/Features/Map/RouteMapView.swift`
- Create: `Wheel Routes/Features/Map/RoutePlan+MapColor.swift`
- Modify: `Wheel Routes/Features/Map/MapView.swift` (remove `appleMap`, `osmMap`, `map`, `color(for:)`, `uiColor(for:)`, `nonSelectedRouteOptions`, `region(for:)`, `mapViewCamera(for:)`, `waypointSymbolImage`)
- Modify: `docs/SPEC.md` (Architecture bullet and Map section: say where map drawing now lives; update the "Last verified against" line)

**Interfaces:**
- Produces:
  - `extension RoutePlan { var mapColor: Color; var mapUIColor: UIColor }`: quietest green, balanced yellow, fastest red (system colours, as today).
  - `struct WaypointMarker: Equatable { let title: String; let coordinate: Coordinate }`
  - `struct ScrubMarker: Equatable { let position: RoutePosition; let plan: RoutePlan }` (add `Equatable` to `RoutePosition` if it lacks it)
  - `enum MapCameraConversion { static func mapViewCamera(for region: MKCoordinateRegion) -> MapViewCamera; static func region(for camera: MapViewCamera) -> MKCoordinateRegion? }`, moved verbatim with their comments.
  - `struct RouteMapView: View` with exactly these inputs:
    ```swift
    let style: MapStyleOption
    let osmStyleURL: URL?            // nil → falls back to Apple .standard, as today
    let routeOptions: [RouteOption]
    let selectedPlan: RoutePlan
    let startMarker: WaypointMarker?
    let endMarker: WaypointMarker?
    let scrubMarker: ScrubMarker?
    let showsHeadingIndicator: Bool  // today's vm.isLocationAuthorized
    let controlMargins: CGPoint      // today's mapControlMargins
    @Binding var position: MapCameraPosition
    @Binding var mapLibreCamera: MapViewCamera
    @Binding var currentHeading: Double
    @Binding var lastAppleCamera: MapCamera?
    var onMapFrameChange: (CGRect) -> Void
    var onContentInsetChange: (UIEdgeInsets) -> Void
    var onTap: () -> Void
    ```

The screen keeps the camera state, the style-URL cache, route framing, the compass/recenter/layers buttons, overlays, alerts and navigation. The component holds no `@State` of its own and no reference to `MapViewModel`. `MapView` passes `WaypointMarker(title: "Start", …)`/`"End"` so nothing visible changes.

- [ ] **Step 1:** Create the two files and move the code. Keep every existing comment that explains engine behaviour (heading indicator gating, attribution margins, camera sync guards). `.task(id: selectedMapStyle)` stays on the `RouteMapView` call site in `MapView`.
- [ ] **Step 2:** Build. Expected: `** BUILD SUCCEEDED **`, and `wc -l` shows `MapView.swift` well below its old 939 lines.
- [ ] **Step 3:** Run the full `TEST`. Expected: all pass, with no test edited.
- [ ] **Step 4:** Update `docs/SPEC.md`, then commit: `refactor: split map drawing out of MapView into RouteMapView (Stage B part 1)`.

The Part 1 manual framing check runs once, on the final home screen, in Task 8. The design allows the Part 2 check to stand in for it, provided both styles are covered.

---

## Part 2: Home screen, favourites and recent trips

### Task 2: Model fields and migration fixtures

**Files:**
- Modify: `Wheel Routes/Models/SavedRoute.swift`
- Modify: `Wheel Routes/Models/SavedLocation.swift`
- Create: `Wheel Routes/Models/TripNaming.swift`
- Test: `Wheel RoutesTests/Persistence/MigrationTests.swift`, `Wheel RoutesTests/Models/TripNamingTests.swift`
- Modify: `docs/SPEC.md` (Models), `PRIVACY.md` ("What stays on your phone")

**Interfaces:**
- Produces:
  - `SavedRoute`: add `var startName: String?`, `var endName: String?`. The init gains `startName: String? = nil, endName: String? = nil` at the end. `Journey.asSavedRoute(name:startName:endName:)` is defaulted.
  - `SavedLocation`: add `enum Label: String, Codable { case home, work }` and `var label: Label?`. The init gains `label: Label? = nil`.
  - `enum TripNaming { static func title(startName: String?, endName: String) -> String }` returns `"To \(endName)"` when `startName == nil`, otherwise `"\(startName) → \(endName)"`.

- [ ] **Step 1: Write the failing tests.** `MigrationTests` decodes literal JSON strings in today's exact format (the keys `id, journeyID, name, plan, distanceMetres, timeSeconds, savedAt`, with `savedAt` as a Double the way `JSONEncoder` writes it by default; and `id, name, coordinate{longitude,latitude}`). It writes each to a temp directory as `saved_routes.json`/`saved_locations.json`, loads through `RouteStore`/`LocationStore`, and asserts every field's value, with `startName == nil`, `endName == nil` and `label == nil`. Add a round-trip test: save a route with `startName: "Station", endName: "Grantchester"` and a location with `label: .home`, reload, and expect them equal. `TripNamingTests`: `title(startName: nil, endName: "Mill Road Cafe") == "To Mill Road Cafe"` and `title(startName: "Station", endName: "Grantchester") == "Station → Grantchester"`.
- [ ] **Step 2:** Run with `-only-testing` for both suites. Expected: compile failure (the new members don't exist).
- [ ] **Step 3:** Implement. Synthesized `Codable` already decodes missing optionals as `nil`. Don't write custom coders.
- [ ] **Step 4:** Run. Expected: PASS. Then run the full suite.
- [ ] **Step 5:** Update SPEC Models, and add saved routes' start/end names and places' Home/Work labels to `PRIVACY.md`. Commit: `feat: optional start/end names on SavedRoute and home/work label on SavedLocation`.

### Task 3: `RecentTrip`, its store and view model

**Files:**
- Create: `Wheel Routes/Models/RecentTrip.swift`, `Wheel Routes/Persistence/RecentTripStore.swift`, `Wheel Routes/Features/Home/RecentTripsViewModel.swift`
- Test: `Wheel RoutesTests/Features/RecentTripsViewModelTests.swift`, `Wheel RoutesTests/Persistence/RecentTripStoreTests.swift`
- Modify: `docs/SPEC.md` (Models, Persistence), `PRIVACY.md` (recent trips: what is kept, the limit of 10, clearing them, never sent)

**Interfaces:**
- Produces:
  - `struct TripEndpoint: Codable, Equatable { let name: String; let coordinate: Coordinate; var place: Place }`. `place` builds `Place(id: UUID().uuidString, name: name, near: nil, coordinate: coordinate)`.
  - `struct RecentTrip: Codable, Identifiable, Equatable { let id: UUID; let plannedAt: Date; let destination: TripEndpoint; let start: TripEndpoint?; var title: String }`. `title` comes from `TripNaming`. Statics: `matchRadiusMetres = 50.0`, `limit = 10`, `homeCount = 3`. Add `func isSameTrip(as other: RecentTrip) -> Bool`: destinations within 50 m (use `CLLocation.distance(from:)`), and either both starts are `nil` or both are set and within 50 m.
  - `final class RecentTripStore { init(directory: URL = Documents); func loadAll() throws -> [RecentTrip]; func saveAll(_ trips: [RecentTrip]) throws }`. The file is `recent_trips.json`, written atomically. `loadAll` returns `[]` when the file is absent.
  - `@Observable @MainActor final class RecentTripsViewModel { private(set) var trips: [RecentTrip]` (newest first) `; var homeTrips: [RecentTrip]` (first 3) `; init(store: RecentTripStore = RecentTripStore(), now: @escaping () -> Date = Date.init); func load(); func record(start: Place?, destination: Place); func delete(_ trip: RecentTrip); func delete(at offsets: IndexSet); func clearAll() }`. `record` builds the trip with `now()`, removes any trip it `isSameTrip` with, inserts it at index 0, trims to 10, then saves. `init` loads from the store.

- [ ] **Step 1: Write the failing tests** (temp-directory store, fixed `now`):
  - `recordInsertsNewestFirst`: record A then B; `trips.map(\.destination.name) == ["B","A"]`.
  - `repeatFromCurrentLocationMovesToTopWithoutDuplicating`: record dest X (start nil), then Y, then X again at a coordinate 30 m away. Expect count 2, X first, and X's `plannedAt` is the latest.
  - `sameDestinationDifferentStartKeepsBoth`: X from nil, then X from start S. Expect count 2.
  - `sameChosenStartWithin50mIsDuplicate`: X from S, then X from S moved 30 m. Expect count 1.
  - `destinationOver50mAwayIsNotDuplicate`: 80 m apart. Expect count 2.
  - `keepsOnlyNewest10`: record 12 distinct trips. Expect count 10, with the first two recorded gone. `homeTrips.count == 3`.
  - `deleteAndClearAll`: both persist (a fresh view model on the same directory sees the result).
  - `tripsSurviveReload`: record, then a fresh `RecentTripsViewModel` on the same directory has the trip with an equal value.
  - `titleFormats`: `"To X"` and `"S → X"`.
  - `RecentTripStoreTests.missingFileLoadsEmpty`.
- [ ] **Step 2:** Run targeted. Expected: compile failure.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run targeted, then the full suite. Expected: PASS.
- [ ] **Step 5:** Update SPEC and PRIVACY. Commit: `feat: RecentTrip model, store and view model with 50 m de-duplication`.

### Task 4: Favourites and places view models

**Files:**
- Modify: `Wheel Routes/Features/SavedRoutes/SavedRoutesViewModel.swift`, `Wheel Routes/Features/SavedLocations/SavedLocationsViewModel.swift`
- Test: `Wheel RoutesTests/Features/SavedRoutesViewModelTests.swift` (replace the reload tests, which move to Task 5), create `Wheel RoutesTests/Features/SavedLocationsViewModelTests.swift`
- Modify: `docs/SPEC.md` (Saved Routes, Saved Locations, Test coverage: `SavedLocationsViewModel` is no longer a gap)

**Interfaces:**
- Produces:
  - `SavedRoutesViewModel(store: RouteStore = RouteStore())`. The `apiClient` parameter, `reload(route:)`, `loadedJourney` and `isLoading` all go, because reloading moves to `MapViewModel.loadFavourite`. Members:
    - `routes: [SavedRoute]`: newest `savedAt` first.
    - `homeRoutes: [SavedRoute]`: first 3.
    - `func load()`
    - `@discardableResult func save(journey: Journey, name: String, startName: String?, endName: String?) -> SavedRoute`
    - `func favourite(matching journey: Journey) -> SavedRoute?`: same `journeyID == journey.number` and the same `plan`.
    - `func rename(_ route: SavedRoute, to name: String)`: trimmed; ignored if empty.
    - `func delete(_ route: SavedRoute)`
    - `func delete(at offsets: IndexSet)`
    - `static func defaultName(startName: String?, endName: String) -> String`, which is `TripNaming.title`.
  - `SavedLocationsViewModel`:
    - `locations: [SavedLocation]`
    - `var home: SavedLocation?`, `var work: SavedLocation?`
    - `func location(labelled: SavedLocation.Label) -> SavedLocation?`
    - `func load()`
    - `@discardableResult func save(name: String, coordinate: Coordinate) -> SavedLocation`
    - `func setLabel(_ label: SavedLocation.Label, name: String, coordinate: Coordinate)`
    - `func removeLabel(_ label: SavedLocation.Label)`
    - `func rename(_ location: SavedLocation, to name: String)`
    - `func delete(_ location: SavedLocation)`
    - `func delete(at offsets: IndexSet)`
  - `setLabel` clears `label` from whichever place holds it. If a saved place lies within 1 m of `coordinate`, it gets the label, which replaces any other label that place had. Otherwise a new place is saved with that name and the label. `removeLabel` clears the label and keeps the place (builder's call: the design allows either).

- [ ] **Step 1: Write the failing tests:**
  - `favouritesNewestFirst`, `homeRoutesIsFirstThree`
  - `saveStoresNamesAndFindsFavourite`: `favourite(matching:)` finds the same `number` and plan, and returns nil for the same `number` with a different plan.
  - `renameTrimsAndPersists`, `renameToBlankIsIgnored`, `deleteRemovesFavourite`
  - `defaultNameFromCurrentLocation == "To Cafe"`, `defaultNameWithStart == "Station → Cafe"`
  - `setHomeCreatesLabelledPlace`
  - `setHomeOnExistingPlaceLabelsIt` (no duplicate created)
  - `setHomeAgainMovesLabel` (the old place stays, unlabelled)
  - `settingHomeOnWorkPlaceMovesLabel`: afterwards `work == nil`, and `home` is that place.
  - `removeLabelKeepsPlace`, `renameLocationPersists`, `labelSurvivesReload`
- [ ] **Step 2:** Run targeted. Expected: compile failure.
- [ ] **Step 3:** Implement. Leave `ItineraryView`'s use of `SavedRoutesViewModel(apiClient:)` compiling by giving it the new init. Its Save button is removed in Task 7.
- [ ] **Step 4:** Run the full suite. Expected: PASS. (`MapView`'s `SavedLocationsViewModel` use keeps compiling.)
- [ ] **Step 5:** Update SPEC and commit: `feat: favourites ordering/rename/lookup and home/work labels on places`.

### Task 5: Trip planning in `MapViewModel`

**Files:**
- Modify: `Wheel Routes/Features/Map/MapViewModel.swift`
- Test: `Wheel RoutesTests/Features/MapViewModelTests.swift`
- Modify: `docs/SPEC.md` (the `MapViewModel` bullets)

**Interfaces:**
- Consumes: `RecentTripsViewModel.record(start:destination:)` (Task 3); `SavedRoute.startName/endName` (Task 2).
- Produces (on `MapViewModel`):
  - `init(…, recentTrips: RecentTripsViewModel? = nil)`, as the last parameter.
  - `private(set) var tripStart: Place?`: `nil` means "from the current location".
  - `private(set) var needsStartChoice: Bool`
  - `var hasTrip: Bool { toPlace != nil }`
  - `var startRowTitle: String`: `"Choose a start"` if `needsStartChoice`, else `"Current location"` if `tripStart == nil`, else `tripStart!.name`.
  - `var startIsCurrentLocation: Bool { tripStart == nil }`
  - `func planTrip(to destination: Place, from start: Place? = nil) async`
  - `func changeStart(to start: Place?) async`: no-op without a trip.
  - `func changeDestination(to destination: Place) async`
  - `func loadFavourite(_ route: SavedRoute) async`: `apiClient.reloadJourney(itineraryID: route.journeyID, plan: route.plan)`. It sets `isLoading`, puts an error in `errorMessage`, then calls `loadJourney(_:startName: route.startName, endName: route.endName)`. It never records a recent.
  - `loadJourney(_ journey: Journey, startName: String? = nil, endName: String? = nil)`: markers named `startName ?? "Start"` / `endName ?? "End"`, `tripStart = fromPlace`, `needsStartChoice = false`.
  - `clearRoute()` also resets `tripStart`/`needsStartChoice` and invalidates in-flight work.
  - Removed: `selectPlace(_:as:)`, `useCurrentLocation(as:)`, `WaypointRole`, `PendingPlaceSelection`. Their tests are ported to the new API below.

Behaviour of the private `planCurrentTrip()`, which all three entry points run after setting `toPlace`/`tripStart`:
1. With `tripStart` set, `fromPlace = tripStart`. Otherwise fetch the location with today's `useCurrentLocation` error handling: `isLoading` is always reset; denied/restricted sets `isPresentingLocationPermissionAlert`; other failures set `errorMessage`. On success `fromPlace` is a place named `Place.currentLocationName`. On failure `fromPlace = nil`, `routeOptions = []`, `needsStartChoice = true`, and it stops.
2. `await planRoute(from:to:)`.
3. If the plan is still current and at least one `routeOptions` entry has a journey, call `recentTrips?.record(start: tripStart, destination: toPlace!)`.

Staleness: add a private `planGeneration: Int`. `planRoute`, `loadJourney`, `loadFavourite` and `clearRoute` increment it. `planRoute` and `loadFavourite` capture it before awaiting and drop their results (leaving `isLoading` to whoever superseded them) if it has changed. `clearRoute` sets `isLoading = false`. `changeDestination` with `needsStartChoice && tripStart == nil` only sets `toPlace`: no fetch, no alert.

- [ ] **Step 1: Write the failing tests** (`MockLocationService` coordinates; a temp-directory `RecentTripsViewModel`). Delete the six `selectPlace`/`useCurrentLocation` tests and replace them with:
  - `planTripFromCurrentLocationPlansAllThreeAndRecordsRecent`: 3 `planJourneyCalls` from the mock's coordinate; `fromPlace?.name == "Current Location"`; `startRowTitle == "Current location"`; one recent with `start == nil`.
  - `planTripWithStartPlansFromIt`: calls use the start's coordinate; `startRowTitle == start.name`; the recent's `start?.name == start.name`.
  - `planTripPermissionDeniedNeedsStartChoice`: alert shown; `startRowTitle == "Choose a start"`; no `planJourneyCalls`; `hasTrip`; `!isLoading`; no recent. Also run it with `.restricted`.
  - `planTripUnavailableSetsErrorAndNeedsStart`
  - `changeStartReplansAndKeepsDestination`; `changeStartToNilReturnsToCurrentLocation`
  - `changeDestinationKeepsChosenStart`
  - `chosenStartSurvivesPlanSwitch`: set `selectedPlan`; `tripStart` is unchanged.
  - `clearRouteResetsStart`: `tripStart == nil`, `!needsStartChoice`, `!hasTrip`.
  - `changeDestinationWhileStartNeededDoesNotPlanOrAlert`: after a denial, reset the alert flag; `changeDestination`; no calls, flag still false, `toPlace` updated.
  - `allPlansFailingRecordsNoRecent`
  - `loadFavouriteShowsRouteWithStoredNames`: `currentJourney?.number == route.journeyID`; marker names; `startRowTitle == "Station"`; no recent recorded.
  - `loadFavouriteWithoutNamesUsesStartEnd`
  - `loadFavouriteFailureSetsError` (`!isLoading`)
  - `lateResultAfterClearRouteIsIgnored`: use `client.onPlanJourney` to call `vm.clearRoute()` while in flight. Afterwards `routeOptions.isEmpty`, `!hasTrip`, `!isLoading`, no recent.
  - `lateFavouriteAfterClearRouteIsIgnored`: add an `onReloadJourney: (@MainActor () -> Void)?` hook to `MockAPIClient`, run like `onPlanJourney`.
  - Keep `testClearRouteResetsState`, the `loadJourney` tests and the scrub tests.
- [ ] **Step 2:** Run targeted. Expected: compile failure.
- [ ] **Step 3:** Implement. Temporarily keep `MapView` compiling: replace its `selectPlace`/`useCurrentLocation(as:)` calls with `planTrip`/`changeStart` equivalents, and drop the From/To picker's role logic. The real UI arrives in Task 7.
- [ ] **Step 4:** Run the full suite. Expected: PASS.
- [ ] **Step 5:** Update the SPEC `MapViewModel` bullets (remove `selectPlace`/`useCurrentLocation(as:)`, add the trip API, staleness and recording) and commit: `feat: trip planning from current location, chosen start, recents recording and favourite reload in MapViewModel`.

### Task 6: Search and list screens

**Files:**
- Create: `Wheel Routes/Features/Home/PlaceSearchView.swift`, `Wheel Routes/Features/Home/RecentTripsView.swift`
- Modify (rewrite): `Wheel Routes/Features/SavedRoutes/SavedRoutesView.swift` (the "Favourite trips" list), `Wheel Routes/Features/SavedLocations/SavedLocationsView.swift` (the "Places" list)

All of these are build-verify plus a manual check (pure SwiftUI wiring).

**Interfaces:**
- Consumes: Tasks 3–5.
- Produces:
  - `enum PlaceSearchMode: Hashable { case destination, start, setLabel(SavedLocation.Label) }`
  - `enum PlaceChoice { case currentLocation, place(Place) }`
  - `struct PlaceSearchView: View { init(mode: PlaceSearchMode, vm: MapViewModel, places: SavedLocationsViewModel, recents: RecentTripsViewModel, onChoose: @escaping (PlaceChoice) -> Void) }`. It uses `vm.searchTextChanged`/`vm.searchResults` (same debounce and bias), clearing `vm.searchResults` on appear. The field is focused on appear. Before typing it shows a segmented `Picker` with Recent (the default) and Places. Recent lists the trips' destinations, newest first, with duplicate destinations dropped. Places lists Home, then Work (if set), then the other places. `.start` mode pins a "Current location" row first. Once you type, results replace the tabs, each with today's bookmark button (`places.save`, then a "Location Saved" alert). `.setLabel` mode shows only search results and Places, with no Recent tab. Its navigation title is "Where to?", "Choose start", or "Set home"/"Set work".
  - `struct RecentTripsView: View { init(recents: RecentTripsViewModel, onSelect: @escaping (RecentTrip) -> Void) }`: rows show `title` plus a relative "planned …" line, with swipe to delete.
  - `struct SavedRoutesView: View { init(favourites: SavedRoutesViewModel, onSelect: @escaping (SavedRoute) -> Void) }`: title "Favourite Trips"; swipe actions Delete and Rename (rename is an alert with a `TextField`).
  - `struct SavedLocationsView: View { init(places: SavedLocationsViewModel, onSelect: @escaping (SavedLocation) -> Void) }`: title "Places"; a house or briefcase icon for labelled places; swipe Delete and Rename. The From/To dialog goes.

- [ ] **Step 1:** Implement the four views with VoiceOver labels on icon-only buttons.
- [ ] **Step 2:** Build. Expected: `** BUILD SUCCEEDED **`. (They aren't reachable until Task 7.)
- [ ] **Step 3:** Commit together with Task 7 (they ship as one screen change, with the SPEC update in that commit).

### Task 7: Shell, home panel, route card, Settings and Itinerary

**Files:**
- Modify: `Wheel Routes/App/RootView.swift`, `Wheel Routes/Features/Map/MapView.swift`, `Wheel Routes/Features/Settings/SettingsView.swift`, `Wheel Routes/Features/Itinerary/ItineraryView.swift`
- Create: `Wheel Routes/Features/Home/HomePanel.swift`, `Wheel Routes/Features/Home/RouteCard.swift`
- Modify: `docs/SPEC.md` (Map → rename it "Home and route screen", Saved Routes/Locations, Settings, Itinerary; delete "Cross-tab hand-off pattern", replacing it with a short "Single navigation stack" note; Test coverage gaps)

**Interfaces:**
- Consumes: everything above.
- Behaviour, as fixed by the design:
  - `RootView`: `NavigationStack { MapView(...) }`, no `TabView`, no pending state.
  - `MapView` owns `MapViewModel`, `RecentTripsViewModel`, `SavedRoutesViewModel` and `SavedLocationsViewModel` (all `@State`, created in `init`, with `MapViewModel` given the recents instance). A single `@State var destination: HomeDestination?` drives `.navigationDestination(item:)`, where `enum HomeDestination: Hashable { case search(PlaceSearchMode), places, recents, favourites, settings }`. Every selection callback sets `destination = nil` first, then acts.
  - Toolbar. Home state: a leading gear (`gearshape`, label "Settings") → `.settings`. Route state: a leading back chevron (label "Back") calls `vm.clearRoute()`, and the trailing Itinerary link stays. Hide the navigation title. The Clear button and the search bar/From/To picker/results dropdown go.
  - The map stays full-screen (`RouteMapView`, bottom safe area ignored as now). Bottom overlay: the map control column right-aligned above a full-width card. The card is `HomePanel` when `!vm.hasTrip`, else `RouteCard`. `bottomOverlayFrame` measures the card only. `topOverlayFrame` measures nothing: pass `.zero`, which `RouteFraming.obstructions` already clamps to 0. `summaryCardHeight`/`mapControlMargins` use the card's height in both states.
  - The card is capped at 55% of the map height: `ViewThatFits(in: .vertical) { content; ScrollView { content } }` inside `.frame(maxHeight:)`, so it scrolls at large text sizes and in landscape.
  - `HomePanel(recents:favourites:places:onAction:)`:
    - A "Where to?" button.
    - Home, Work and Places buttons. An unset label reads "Set home"/"Set work". A `.contextMenu` with Change and Remove appears only when the label is set.
    - "Recent trips": `homeTrips`, with "See all" when there are more than 3, or empty copy "Trips you plan will appear here".
    - "Favourite trips": `homeRoutes`, with "See all" when there are more than 3, or empty copy "Tap ♥ on a route to keep it here".
    - It reports `enum HomeAction { case whereTo, label(SavedLocation.Label), changeLabel(SavedLocation.Label), removeLabel(SavedLocation.Label), places, recent(RecentTrip), seeAllRecents, favourite(SavedRoute), seeAllFavourites }`.
  - `RouteCard`:
    - A Start row (`vm.startRowTitle`, with an ✕ when `!vm.startIsCurrentLocation && !vm.needsStartChoice`) → `.search(.start)`.
    - An End row (`toPlace.name`) → `.search(.destination)`.
    - The legend chips (moved from the top overlay unchanged), shown when `routeOptions` isn't empty.
    - `RouteSummaryView`, shown when there's a `currentJourney`.
    - A heart button and Start.
  - The heart is filled when `favourites.favourite(matching: currentJourney)` is non-nil. Empty: an alert with a `TextField`, pre-filled with `SavedRoutesViewModel.defaultName(startName: vm.startIsCurrentLocation ? nil : vm.fromPlace?.name, endName: vm.toPlace.name)`. A blank name keeps the default; saving uses the same start and end names. Filled: a confirmation dialog, "Remove from favourites". Label "Add to favourites" or "Remove from favourites".
  - Choice handling:
    - Destination search → `planTrip(to:)` when there's no trip, or `changeDestination(to:)` when there is.
    - Start search → `changeStart(to: nil or place)`.
    - `.setLabel(l)` → `places.setLabel(l, …)`.
    - The Home or Work button with the label set → `planTrip(to: label place)`.
    - A place from Places → `planTrip(to:)`.
    - A recent → `planTrip(to: trip.destination.place, from: trip.start?.place)`.
    - A favourite → `loadFavourite`.
    - Whenever a trip starts without a route yet, move the camera to the destination (today's 0.05° `updateCamera(to:)`). Route framing takes over once the routes arrive. Keep `routeFitKey`/`isRouteFitPending`. Set `isRouteFitPending = true` after `loadFavourite` too, as the old `pendingJourney` handler did.
  - Keep the launch auto-centre, bias-fetch `.task`, alerts, safety notice and navigation cover unchanged.
  - `SettingsView(recents: RecentTripsViewModel)`: a "Recent trips" section with a destructive "Clear recent trips" button and a confirmation dialog ("Clear all recent trips?" / "Clear"), disabled when there are none.
  - `ItineraryView(journey:)`: drop Save, its alerts and the `SavedRoutesViewModel`; keep GPX export.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** Build, then run the full `TEST`. Expected: success, all pass.
- [ ] **Step 3:** Launch on the simulator and smoke-check: launch without a prompt; Set home; Home → route; heart; recents appear; Back.
- [ ] **Step 4:** Update SPEC and commit Tasks 6 and 7: `feat: home screen with shortcuts, recent and favourite trips; drop tab bar (Stage B)`.

### Task 8: Manual acceptance check, docs and hand-over

**Files:**
- Modify: `docs/superpowers/plans/2026-12-12-app-store-release-coordination.md` (package 5 status), `docs/SPEC.md` ("Last verified against"), and the roadmap note in SPEC "Known limitations" (editable saved-location names are now done)

- [ ] **Step 1:** Run the design's Part 1 and Part 2 manual checks on the iPhone 17 simulator with live data, on CyclOSM and Apple Standard:
  - planning, plan switching, favourite reload (including while tracking and at accessibility text size), landscape, the scrubber, Start navigation (`-simulateNavigation`), compass, recenter and layers
  - the home panel at the largest text size and in landscape
  - location denied (`xcrun simctl privacy <id> revoke location`, then reset), and relaunch persistence

  Record the results for the final report.
- [ ] **Step 2:** Work through `docs/REVIEW_CHECKLIST.md`.
- [ ] **Step 3:** Commit: `docs: Stage B verification notes and coordination status`.
