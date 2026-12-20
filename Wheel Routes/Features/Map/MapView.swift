import SwiftUI
import MapKit
import CoreLocation
import MapLibre
import MapLibreSwiftUI
import FerrostarCore

/// The screen measurements a route fit depends on. See `MapView.routeFitLayout`.
private struct RouteFitLayout: Equatable {
    let mapFrame: CGRect
    let bottomOverlayFrame: CGRect
    let controlsFrame: CGRect
    let contentTop: CGFloat?
}

/// A screen pushed from the home screen.
enum HomeDestination: Hashable {
    case search(PlaceSearchMode)
    case places, recents, favourites, settings
}

/// The home screen and route screen: a full-screen map with the home panel or the route card
/// over its lower part. Owns the trip, recents, favourites and places view models.
struct MapView: View {
    @State private var vm: MapViewModel
    @Environment(\.apiClient) private var apiClient
    @Environment(\.locationService) private var locationService
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage("useMetric") private var useMetric = true
    @AppStorage("navigationMuted") private var navigationMuted = false
    /// The running turn-by-turn session, if any. Holding the view model here means it's
    /// created exactly once per session, when Start is tapped.
    @State private var activeNavigation: ActiveNavigation?
    @State private var recents: RecentTripsViewModel
    @State private var favourites: SavedRoutesViewModel
    @State private var places: SavedLocationsViewModel
    /// The screen pushed on the navigation stack, if any. Every selection callback sets this to
    /// `nil` (popping back here) before acting on the selection.
    @State private var destination: HomeDestination?
    private static let initialRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 52.2053, longitude: 0.1218),
        span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
    )

    @State private var position = MapCameraPosition.region(MapView.initialRegion)
    @State private var mapLibreCamera = MapCameraConversion.mapViewCamera(for: MapView.initialRegion)
    @State private var isPresentingMapStyleSheet = false
    @State private var hasAutoCenteredOnLaunch = false
    /// True from the home screen's first appearance (with location access already granted) until
    /// the launch auto-centre has run. See `launchCenterFix`.
    @State private var isLaunchCenterPending = false
    /// The wait between `UserTrackingCamera.approach(to:)` and `.tracking`. See `startTrackingCurrentLocation(from:)`.
    @State private var trackingStartTask: Task<Void, Never>?

    /// Current map bearing in degrees (0 = north), captured from whichever engine is mounted —
    /// `RouteMapView.appleMap`'s `.onMapCameraChange` or `RouteMapView.osmMap`'s
    /// `.onChange(of: mapLibreCamera)`. Reset to 0 on every style switch (see
    /// `.task(id: selectedMapStyle)` below) so a stale heading from the previous engine can't leave
    /// `compassButton` incorrectly visible after switching styles.
    @State private var currentHeading: Double = 0
    /// Last measured height of the bottom card (home panel or route card). See `mapControlMargins`.
    @State private var summaryCardHeight: CGFloat = 0
    /// The bottom card's content height, unscrolled. See `bottomCard`.
    @State private var cardContentHeight: CGFloat = 0
    /// True from when the selected route changes until `frameRoute(_:in:)` has fit the camera to it.
    @State private var isRouteFitPending = false
    /// Global frames of the map, the card and the map control buttons, feeding `routeFitLayout`.
    @State private var mapFrame = CGRect.zero
    @State private var bottomOverlayFrame = CGRect.zero
    @State private var controlsFrame = CGRect.zero
    /// Where the status bar and navigation bar end (the top of the safe area), in global
    /// coordinates. The map runs up under them, so they obstruct its top. `nil` until measured.
    @State private var contentTop: CGFloat?
    /// The Apple path's last-seen camera, captured alongside `currentHeading` so `resetToNorth()`
    /// can rebuild it with `heading: 0` while preserving center/distance/pitch — MapKit's
    /// `MapCameraPosition` binding has no in-place "just zero the heading" API.
    @State private var lastAppleCamera: MapCamera?
    @AppStorage("mapStyle") private var mapStyleRawValue = MapStyleOption.defaultOption.rawValue

    /// MapLibre style URLs, resolved once per style (not on every `body` evaluation) by
    /// `updateOSMStyleCacheIfNeeded()`, keyed by style: a remote URL or a generated style-JSON
    /// temp file.
    @State private var osmStyleURLCache: [MapStyleOption: URL] = [:]

    init(apiClient: any APIClientProtocol, locationService: any LocationServiceProtocol, locationSearchProvider: any LocationSearchProviding) {
        let storedRawValue = UserDefaults.standard.string(forKey: "defaultRoutePlan") ?? RoutePlan.balanced.rawValue
        let initialPlan = RoutePlan(rawValue: storedRawValue) ?? .balanced
        let recents = RecentTripsViewModel()
        _recents = State(initialValue: recents)
        _favourites = State(initialValue: SavedRoutesViewModel())
        _places = State(initialValue: SavedLocationsViewModel())
        _vm = State(initialValue: MapViewModel(apiClient: apiClient, locationService: locationService, searchProvider: locationSearchProvider, initialSelectedPlan: initialPlan, recentTrips: recents))
    }

    private func updateCamera(to region: MKCoordinateRegion) {
        trackingStartTask?.cancel()
        position = .region(region)
        mapLibreCamera = MapCameraConversion.mapViewCamera(for: region)
    }

    /// The measurements a pending route fit will use, or `nil` while no fit can run: nothing is
    /// pending, there's no route yet, or the bottom card hasn't been measured.
    private var routeFitLayout: RouteFitLayout? {
        guard isRouteFitPending, vm.currentJourney != nil, !bottomOverlayFrame.isEmpty else { return nil }
        return RouteFitLayout(
            mapFrame: mapFrame, bottomOverlayFrame: bottomOverlayFrame,
            controlsFrame: controlsFrame, contentTop: contentTop
        )
    }

    /// Fits the camera to `journey` clear of the card and the map control buttons.
    /// Writes both engines' cameras, like `updateCamera(to:)`, so a later style switch keeps the fit.
    private func frameRoute(_ journey: Journey, in layout: RouteFitLayout) {
        guard let framing = RouteFraming(
            coordinates: journey.allCoordinates,
            mapSize: layout.mapFrame.size,
            obstructions: RouteFraming.obstructions(
                mapFrame: layout.mapFrame,
                cardFrame: layout.bottomOverlayFrame,
                controlsFrame: layout.controlsFrame,
                contentTop: layout.contentTop
            )
        ) else { return }
        // Both engines come out north-up, and MapLibre's bounding-box state carries no heading for
        // `RouteMapView.osmMap`'s `.onChange(of: mapLibreCamera)` to pick up.
        currentHeading = 0
        trackingStartTask?.cancel()
        withAnimation {
            position = .region(framing.region)
            mapLibreCamera = .boundingBox(
                MLNCoordinateBounds(sw: framing.southWest, ne: framing.northEast),
                edgePadding: framing.edgePadding(discounting: overlayInset(
                    in: layout.mapFrame, cardFrame: layout.bottomOverlayFrame, contentTop: nil
                ))
            )
        }
    }

    /// Switches the camera into each framework's own follow-user-location
    /// tracking mode — draws the live "blue dot" and pans the camera to it,
    /// entirely internally (see the design doc for why this app doesn't
    /// roll its own continuous location tracking). Both triggers (passive
    /// auto-center and the recenter button) call this only with a fix
    /// already fetched, so permission is known to be granted and it never
    /// itself provokes the system permission prompt.
    ///
    /// MapLibre first centres on `fix`, then starts tracking once that has settled: see
    /// `UserTrackingCamera` for why tracking straight away can strand the camera on the equator,
    /// and why Recenter couldn't then recover. The second step is skipped if anything else moved
    /// the camera meanwhile (a gesture, a trip, route framing).
    private func startTrackingCurrentLocation(from fix: CLLocationCoordinate2D) {
        position = .userLocation(fallback: .region(MapView.initialRegion))
        trackingStartTask?.cancel()
        let approach = UserTrackingCamera.approach(to: fix)
        mapLibreCamera = approach
        trackingStartTask = Task {
            try? await Task.sleep(for: UserTrackingCamera.settleDelay)
            guard !Task.isCancelled, mapLibreCamera == approach else { return }
            mapLibreCamera = UserTrackingCamera.tracking
        }
    }

    /// The fix the launch auto-centre should move to, once it and the map are ready. It reuses the
    /// search-bias fix (`loadBiasCoordinateIfAuthorized()`), which is fetched silently at launch.
    private var launchCenterFix: CLLocationCoordinate2D? {
        UserTrackingCamera.launchFix(
            pending: isLaunchCenterPending, fix: vm.biasCoordinate,
            mapFrame: cardContentHeight > 0 ? mapFrame : .zero, hasTrip: vm.hasTrip
        )
    }

    /// How far the card (bottom in portrait, left in landscape) and the top bars reach into the
    /// map, once the card and map have been measured; otherwise zero.
    private func overlayInset(in mapFrame: CGRect, cardFrame: CGRect, contentTop: CGFloat?) -> UIEdgeInsets {
        guard cardContentHeight > 0, !mapFrame.isEmpty else { return .zero }
        return RouteFraming.obstructions(mapFrame: mapFrame, cardFrame: cardFrame, contentTop: contentTop)
    }

    /// MapLibre's content inset: the card, in both states, so follow-user tracking centres the
    /// puck in the map left visible above (or beside) it. `frameRoute(_:in:)` discounts it.
    /// Not the top bars: a top content inset makes MapLibre leave a strip of the same height
    /// undrawn (black) along the map's bottom edge, which shows in landscape. Route framing still
    /// clears the bars through its edge padding.
    private var mapLibreContentInset: UIEdgeInsets {
        overlayInset(in: mapFrame, cardFrame: bottomOverlayFrame, contentTop: nil)
    }

    /// The Apple map's extra safe-area padding: the card and top bars, on the home screen only. MapKit centres
    /// `.userLocation` within its safe area. Route screens get none, because `RouteFraming.region`
    /// already places the route clear of the card by itself.
    private var appleMapSafeAreaInset: UIEdgeInsets {
        vm.hasTrip ? .zero : overlayInset(in: mapFrame, cardFrame: bottomOverlayFrame, contentTop: contentTop)
    }

    /// Resolves this style's MapLibre style URL once per style change (not on every `body`
    /// evaluation) and caches it, driven by `.task(id: selectedMapStyle)` in `body`. Generated
    /// styles are written to disk here. A no-op for Apple styles or once the style is cached.
    private func updateOSMStyleCacheIfNeeded() {
        guard osmStyleURLCache[selectedMapStyle] == nil,
              let source = selectedMapStyle.mapLibreStyleSource
        else { return }
        osmStyleURLCache[selectedMapStyle] = try? source.resolveURL(temporaryFileName: selectedMapStyle.rawValue)
    }

    /// True once the map has been rotated away from north by more than a hair — gates
    /// `compassButton`'s visibility. `currentHeading` is degrees clockwise from north in `0..<360`
    /// (both engines report it that way), so distance-from-north is the smaller of the two
    /// directions around the circle.
    private var isRotated: Bool {
        let normalized = currentHeading.truncatingRemainder(dividingBy: 360)
        return min(normalized, 360 - normalized) > 0.5
    }

    /// Resets whichever engine is currently mounted back to north, preserving its center/zoom/
    /// pitch. Only called from `compassButton`, which is only visible while `isRotated`.
    private func resetToNorth() {
        if selectedMapStyle.appleMapStyle != nil {
            guard var camera = lastAppleCamera else { return }
            camera.heading = 0
            withAnimation { position = .camera(camera) }
        } else if case let .centered(onCoordinate: coordinate, zoom: zoom, pitch: pitch, pitchRange: pitchRange, direction: _) = mapLibreCamera.state {
            mapLibreCamera = .center(coordinate, zoom: zoom, pitch: pitch, pitchRange: pitchRange, direction: 0)
        }
        currentHeading = 0
    }

    private var selectedMapStyle: MapStyleOption {
        get { MapStyleOption(rawValue: mapStyleRawValue) ?? .defaultOption }
        nonmutating set { mapStyleRawValue = newValue.rawValue }
    }

    /// Margins for MapLibre's logo and attribution controls: their default 8 pt from the card.
    /// MapLibre places them inside its content inset, which already clears the card once measured
    /// (`mapLibreContentInset`); until then, lift them by the card's height.
    private var mapControlMargins: CGPoint {
        guard mapLibreContentInset == .zero, summaryCardHeight > 0 else { return CGPoint(x: 8, y: 8) }
        return CGPoint(x: 8, y: summaryCardHeight + 8)
    }

    /// True while the route card shows a route summary (and so its elevation chart, in regular height).
    private var showsSummaryCard: Bool {
        vm.hasTrip && vm.currentJourney != nil
    }

    /// The bottom card's height cap: 55% of the map, so the map always shows above it. Before the
    /// map has been measured, no cap.
    private var cardMaxHeight: CGFloat {
        mapFrame.height > 0 ? mapFrame.height * 0.55 : .infinity
    }

    /// The elevation scrubber's map marker (GitHub #33), shown only while the card's chart is
    /// visible: a marker with no line to explain it would be confusing. `scrubDistance` survives
    /// while hidden, so rotating back from landscape restores both.
    private var scrubMarker: ScrubMarker? {
        guard showsSummaryCard, verticalSizeClass != .compact,
              let position = vm.scrubPosition, let plan = vm.currentJourney?.plan else { return nil }
        return ScrubMarker(position: position, plan: plan)
    }

    /// Identifies the selected route, changing when a new route is planned or the plan is switched.
    private var routeFitKey: String? {
        vm.currentJourney.map { "\($0.id)-\($0.plan.rawValue)" }
    }

    /// A soft fade behind the status bar and navigation bar, so the clock and battery stay
    /// readable over the map, which runs up under them. A zero-height view at the top of the safe
    /// area whose background extends up into the bars, so it covers exactly them.
    private var statusBarFade: some View {
        Color.clear
            .frame(height: 0)
            .background(alignment: .top) {
                LinearGradient(
                    colors: [Color(.systemBackground).opacity(0.75), Color(.systemBackground).opacity(0)],
                    startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea(edges: [.top, .horizontal])
            }
            .allowsHitTesting(false)
    }

    private var mapStyleBinding: Binding<MapStyleOption> {
        Binding(get: { selectedMapStyle }, set: { selectedMapStyle = $0 })
    }

    var body: some View {
        ZStack(alignment: .top) {
            RouteMapView(
                style: selectedMapStyle,
                osmStyleURL: osmStyleURLCache[selectedMapStyle],
                routeOptions: vm.routeOptions,
                selectedPlan: vm.selectedPlan,
                startMarker: vm.fromPlace.map { WaypointMarker(title: $0.name, coordinate: $0.coordinate) },
                endMarker: vm.toPlace.map { WaypointMarker(title: $0.name, coordinate: $0.coordinate) },
                scrubMarker: scrubMarker,
                showsHeadingIndicator: vm.isLocationAuthorized,
                controlMargins: mapControlMargins,
                mapContentInset: mapLibreContentInset,
                appleSafeAreaInset: appleMapSafeAreaInset,
                position: $position,
                mapLibreCamera: $mapLibreCamera,
                currentHeading: $currentHeading,
                lastAppleCamera: $lastAppleCamera,
                onMapFrameChange: { mapFrame = $0 },
                onTap: { vm.dismissScrubber() }
            )
            .task(id: selectedMapStyle) {
                // Also resets `compassButton`'s heading: a style switch remounts the
                // underlying map view (see the class comment on `MapStyleOption`), so a
                // heading captured from the previous engine would otherwise linger and
                // could leave the button incorrectly visible against a freshly north-up map.
                currentHeading = 0
                updateOSMStyleCacheIfNeeded()
            }
            .overlay(alignment: .top) { statusBarFade }
        }
        // The map ignores the safe area, but this stack doesn't, so its top is where the bars end.
        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }) { contentTop = $0 }
        .overlay(alignment: .bottom) { bottomOverlay }
        .navigationTitle("Wheel Routes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar { toolbarContent }
        .navigationDestination(item: $destination) { destinationView(for: $0) }
        .alert(SafetyNotice.title, isPresented: Binding(
            get: { vm.isPresentingSafetyNotice },
            set: { if !$0 { vm.declineSafetyNotice() } }
        )) {
            Button("Cancel", role: .cancel) { vm.declineSafetyNotice() }
            Button("Accept and Start") {
                vm.acceptSafetyNotice()
                startNavigation()
            }
        } message: {
            Text(SafetyNotice.message)
        }
        .fullScreenCover(item: $activeNavigation) { navigation in
            NavigationScreen(navigation: navigation, locationService: locationService)
        }
        .overlay {
            if vm.isLoading { ProgressView().scaleEffect(1.5) }
        }
        .alert("Error", isPresented: Binding(
            get: { vm.errorMessage != nil },
            set: { if !$0 { vm.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { vm.errorMessage = nil }
        } message: {
            Text(vm.errorMessage ?? "")
        }
        .alert("Location Access Needed", isPresented: Binding(
            get: { vm.isPresentingLocationPermissionAlert },
            set: { vm.isPresentingLocationPermissionAlert = $0 }
        )) {
            Button("Cancel", role: .cancel) {}
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        } message: {
            Text("Location access is off. Enable it in Settings to use your current location.")
        }
        .onChange(of: routeFitKey) { _, newValue in
            isRouteFitPending = newValue != nil
        }
        // Waits for layout to settle: the route card grows in the same update as the route
        // arrives. Any change to the measurements restarts this. Only runs while a fit is
        // pending, so later resizes never move a framed camera.
        .task(id: routeFitLayout) {
            guard let layout = routeFitLayout else { return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let journey = vm.currentJourney else { return }
            frameRoute(journey, in: layout)
            isRouteFitPending = false
        }
        // Launch auto-centre, deferred until there's a fix and the map has been measured (see
        // `startTrackingCurrentLocation(from:)`). The short wait lets the first layout passes settle.
        .task(id: launchCenterFix.map { [$0.latitude, $0.longitude] }) {
            guard let fix = launchCenterFix else { return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            // Clearing the flag changes this task's id and cancels it, so start tracking first.
            startTrackingCurrentLocation(from: fix)
            isLaunchCenterPending = false
        }
        .onAppear {
            favourites.load()
            places.load()
            // Passive auto-center: only fires once permission was already
            // granted in a previous session, so it never prompts at launch.
            // `hasAutoCenteredOnLaunch` records that the home screen's first
            // appearance happened — independent of whether authorization was
            // granted at that moment — not that auto-center itself happened.
            // That's what makes popping back from a pushed screen not re-snap
            // the camera: if we only set the flag inside the authorization
            // guard, a `.notDetermined`-at-first-appearance session where the
            // user later grants access via the recenter button would still
            // have the flag unset, and the next return here would incorrectly
            // auto-center over wherever the user had since panned to.
            guard !hasAutoCenteredOnLaunch else { return }
            hasAutoCenteredOnLaunch = true
            guard vm.isLocationAuthorized else { return }
            isLaunchCenterPending = true
        }
        // Bias-coordinate fetch, tied to the view's appearance rather than
        // `MapViewModel.init`, which runs on every discarded reconstruction of
        // the `@State` value. `.task` re-runs each time the view appears (e.g.
        // popping back from search), so this can overlap a trip's location
        // fetch. That's safe: `LocationService` makes overlapping calls share
        // one fetch (GitHub #32).
        .task {
            vm.loadBiasCoordinateIfAuthorized()
        }
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        if vm.hasTrip {
            ToolbarItem(placement: .topBarLeading) {
                Button { vm.clearRoute() } label: {
                    Image(systemName: "chevron.backward")
                }
                .accessibilityLabel("Back")
            }
            if let journey = vm.currentJourney {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("Itinerary") {
                        ItineraryView(journey: journey)
                    }
                }
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Button { destination = .settings } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
    }

    /// The map controls above (portrait) or beside (landscape) the bottom card.
    @ViewBuilder private var bottomOverlay: some View {
        if verticalSizeClass == .compact {
            HStack(alignment: .bottom, spacing: 0) {
                bottomCard.frame(maxWidth: 440)
                Spacer(minLength: 0)
                mapControlButtons
            }
        } else {
            VStack(alignment: .trailing, spacing: 0) {
                mapControlButtons
                bottomCard
            }
        }
    }

    /// The home panel, or the route card once a trip is planned, on a solid card over the map.
    /// Capped at `cardMaxHeight`, scrolling when its content doesn't fit (large text, landscape).
    private var bottomCard: some View {
        // A scroll view sized to its measured content, up to the cap. (A
        // `ViewThatFits { content; ScrollView { content } }` was tried first, but on the
        // simulator it always filled the cap, with the content centred in empty space.)
        ScrollView {
            cardContent
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { cardContentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: cardContentHeight > 0 ? min(cardContentHeight, cardMaxHeight) : nil)
        // Before the background, so scrolled content stays inside the card while its shadow doesn't.
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20))
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.15), radius: 6, y: -1)
                .ignoresSafeArea(edges: .bottom)
        }
        // Not cleared on disappear: pushing a screen fires `onDisappear` too, and a card that
        // comes back with an unchanged frame doesn't report its geometry again.
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) {
            bottomOverlayFrame = $0
            summaryCardHeight = $0.height
        }
    }

    @ViewBuilder private var cardContent: some View {
        Group {
            if vm.hasTrip {
                RouteCard(
                    vm: vm,
                    favourites: favourites,
                    onChooseStart: { destination = .search(.start) },
                    onChooseDestination: { destination = .search(.destination) },
                    onStartNavigation: {
                        // The one-time safety notice comes first; accepting it starts navigation.
                        if vm.requestNavigationStart() { startNavigation() }
                    }
                )
            } else {
                HomePanel(recents: recents, favourites: favourites, places: places, onAction: handle)
            }
        }
        .padding()
    }

    @ViewBuilder private func destinationView(for destination: HomeDestination) -> some View {
        switch destination {
        case .search(let mode):
            PlaceSearchView(mode: mode, vm: vm, places: places, recents: recents) { choice in
                self.destination = nil
                handle(choice, for: mode)
            }
        case .places:
            SavedLocationsView(places: places) { location in
                self.destination = nil
                startTrip(to: location.place)
            } addPlace: { done in
                PlaceSearchView(mode: .addPlace, vm: vm, places: places, recents: recents) { choice in
                    if case .place(let place) = choice {
                        places.add(name: place.name, coordinate: place.coordinate)
                    }
                    done()
                }
            }
        case .recents:
            RecentTripsView(recents: recents) { trip in
                self.destination = nil
                startTrip(trip)
            }
        case .favourites:
            SavedRoutesView(favourites: favourites) { route in
                self.destination = nil
                loadFavourite(route)
            }
        case .settings:
            SettingsView(recents: recents)
        }
    }

    private func handle(_ action: HomeAction) {
        switch action {
        case .whereTo:
            destination = .search(.destination)
        case .label(let label):
            if let place = places.location(labelled: label) {
                startTrip(to: place.place)
            } else {
                destination = .search(.setLabel(label))
            }
        case .changeLabel(let label):
            destination = .search(.setLabel(label))
        case .removeLabel(let label):
            places.removeLabel(label)
        case .places:
            destination = .places
        case .recent(let trip):
            startTrip(trip)
        case .seeAllRecents:
            destination = .recents
        case .favourite(let route):
            loadFavourite(route)
        case .seeAllFavourites:
            destination = .favourites
        }
    }

    private func handle(_ choice: PlaceChoice, for mode: PlaceSearchMode) {
        switch (mode, choice) {
        case (.destination, .place(let place)):
            if vm.hasTrip {
                Task { await vm.changeDestination(to: place) }
            } else {
                startTrip(to: place)
            }
        case (.start, .currentLocation):
            Task { await vm.changeStart(to: nil) }
        case (.start, .place(let place)):
            Task { await vm.changeStart(to: place) }
        case (.setLabel(let label), .place(let place)):
            places.setLabel(label, name: place.name, coordinate: place.coordinate)
        case (.destination, .currentLocation), (.setLabel, .currentLocation):
            break
        case (.addPlace, _):
            // Pushed from the Places screen, which handles its own picks (`destinationView`).
            break
        }
    }

    private func startTrip(_ trip: RecentTrip) {
        startTrip(to: trip.destination.place, from: trip.start?.place)
    }

    /// Plans a new trip, moving the camera to the destination while the routes load. Route
    /// framing takes over once they arrive.
    private func startTrip(to place: Place, from start: Place? = nil) {
        withAnimation {
            updateCamera(to: MKCoordinateRegion(
                center: place.clCoordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
            ))
        }
        Task { await vm.planTrip(to: place, from: start) }
    }

    private func loadFavourite(_ route: SavedRoute) {
        Task {
            await vm.loadFavourite(route)
            // Set here as well as by `routeFitKey`: reloading the route already showing changes no key.
            if vm.currentJourney != nil { isRouteFitPending = true }
        }
    }

    private var mapControlButtons: some View {
        VStack(spacing: 12) {
            if isRotated { compassButton }
            recenterButton
            layersButton
        }
        // Measured inside the padding: the buttons themselves, for route framing.
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { controlsFrame = $0 }
        .padding()
    }

    /// Reset-to-north control (GitHub #3), stacked above `recenterButton`. Neither engine's own
    /// built-in compass (`MapCompass()`/`CompassView()`) is used — both default to the map's
    /// top-trailing corner, which sat directly under the old search bar's opaque background, making
    /// them invisible in practice.
    private var compassButton: some View {
        Button {
            resetToNorth()
        } label: {
            Image(systemName: "location.north.line.fill")
                .font(.title2)
                .rotationEffect(.degrees(-currentHeading))
                .padding(12)
                .background(.regularMaterial, in: Circle())
        }
        .accessibilityLabel("Reset map to north")
    }

    private var recenterButton: some View {
        Button {
            recenterOnCurrentLocation()
        } label: {
            Image(systemName: "location.fill")
                .font(.title2)
                .padding(12)
                .background(.regularMaterial, in: Circle())
        }
        .accessibilityLabel("Recenter on current location")
    }

    private var layersButton: some View {
        Button {
            isPresentingMapStyleSheet = true
        } label: {
            Image(systemName: "square.3.layers.3d")
                .font(.title2)
                .padding(12)
                .background(.regularMaterial, in: Circle())
        }
        .accessibilityLabel("Map style")
        .sheet(isPresented: $isPresentingMapStyleSheet) {
            MapStyleSheet(selection: mapStyleBinding)
        }
    }

    /// Confirms location access first via `MapViewModel.prepareNavigation()`, so a denial
    /// surfaces through the existing "Location Access Needed" alert, then presents
    /// `NavigationScreen` for the selected plan's journey.
    private func startNavigation() {
        guard !vm.isLoading, vm.currentJourney != nil else { return }
        Task {
            // Read the journey only after the location gate, which can take seconds: the rider
            // may clear the route or switch plans meanwhile.
            guard await vm.prepareNavigation(), let journey = vm.currentJourney else { return }
            let style = selectedMapStyle.navigationStyle
            guard let styleURL = navigationStyleURL(for: style) else {
                vm.errorMessage = "Couldn't load the navigation map. Please try again."
                return
            }
            activeNavigation = ActiveNavigation(
                viewModel: NavigationViewModel(
                    journey: journey, apiClient: apiClient, useMetric: useMetric,
                    isInitiallyMuted: navigationMuted,
                    locationProvider: NavigationViewModel.makeLocationProvider()
                ),
                styleURL: styleURL,
                credits: style.credits
            )
        }
    }

    /// Navigation always renders with MapLibre, so Apple styles fall back to
    /// `MapStyleOption.navigationStyle`. A generated style is written under its own name so it
    /// never clobbers `osmStyleURLCache`'s files.
    private func navigationStyleURL(for style: MapStyleOption) -> URL? {
        return try? style.mapLibreStyleSource?.resolveURL(temporaryFileName: "navigation-\(style.rawValue)")
    }

    /// Fetches the current location via `MapViewModel` first (so a
    /// permission failure surfaces through the existing "Location Access
    /// Needed" / generic error alerts) and only then switches the camera
    /// into tracking mode — never lets the map frameworks request their own
    /// authorization silently with no app-level fallback UI on denial.
    private func recenterOnCurrentLocation() {
        guard !vm.isLoading else { return }
        Task {
            guard let fix = await vm.centerOnCurrentLocation() else { return }
            startTrackingCurrentLocation(from: fix)
        }
    }
}
