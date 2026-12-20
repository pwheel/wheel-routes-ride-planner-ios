import SwiftUI
import UIKit
import CoreLocation
import MapKit
import MapLibre
import MapLibreSwiftDSL
import MapLibreSwiftUI

/// A start or end pin on `RouteMapView`. The start pin is green and the end pin red, on both engines.
struct WaypointMarker: Equatable {
    let title: String
    let coordinate: Coordinate
}

/// The elevation scrubber's map marker (GitHub #33), drawn in the plan's colour.
struct ScrubMarker: Equatable {
    let position: RoutePosition
    let plan: RoutePlan
}

/// Converts between the Apple path's `MKCoordinateRegion` and MapLibre's `MapViewCamera`, so
/// each engine's camera can be kept in sync with the other.
enum MapCameraConversion {
    static func mapViewCamera(for region: MKCoordinateRegion) -> MapViewCamera {
        let center = region.center
        let halfLat = region.span.latitudeDelta / 2
        let halfLon = region.span.longitudeDelta / 2
        let sw = CLLocationCoordinate2D(latitude: center.latitude - halfLat, longitude: center.longitude - halfLon)
        let ne = CLLocationCoordinate2D(latitude: center.latitude + halfLat, longitude: center.longitude + halfLon)
        return .boundingBox(MLNCoordinateBounds(sw: sw, ne: ne))
    }

    /// Best-effort inverse of `mapViewCamera(for:)`, extracting an `MKCoordinateRegion` from
    /// whatever `CameraState` MapLibre's camera binding currently holds after a user gesture.
    /// Handles the two states this feature realistically produces (`.centered`, from gesture
    /// pans/pinches once the map has moved; `.rect`, our own programmatic bounding-box writes).
    /// Any other state (`.trackingUserLocation`, while the recenter feature has following
    /// active; `showcase`) falls back to `nil`, leaving `position` unchanged. That's fine for
    /// `.trackingUserLocation`: it doesn't carry a coordinate for us to sync anyway — MapLibre
    /// pans its own view internally as GPS fixes arrive without updating this binding's value —
    /// and a real user gesture already exits tracking mode (flipping the binding to `.centered`)
    /// before this is ever called with it.
    static func region(for camera: MapViewCamera) -> MKCoordinateRegion? {
        switch camera.state {
        case let .centered(onCoordinate: coordinate, zoom: zoom, pitch: _, pitchRange: _, direction: _):
            // MapLibre's centered state only carries a zoom level, not a lat/lon span, so this
            // approximates the visible span from zoom using the standard web-mercator tile size
            // (256px tiles, world width 360°). It won't exactly match the on-screen viewport
            // (that depends on the view's pixel size, which isn't available here), but it's
            // monotonic with zoom and good enough to avoid discarding the user's pan/zoom when
            // switching rendering paths.
            let span = 360.0 / pow(2.0, zoom)
            return MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)
            )
        case let .rect(boundingBox: box, edgePadding: _):
            let center = CLLocationCoordinate2D(
                latitude: (box.ne.latitude + box.sw.latitude) / 2,
                longitude: (box.ne.longitude + box.sw.longitude) / 2
            )
            let span = MKCoordinateSpan(
                latitudeDelta: abs(box.ne.latitude - box.sw.latitude),
                longitudeDelta: abs(box.ne.longitude - box.sw.longitude)
            )
            return MKCoordinateRegion(center: center, span: span)
        default:
            return nil
        }
    }
}

/// Draws the map — Apple's `Map` for Apple styles, MapLibre for OSM styles — with the route
/// options, waypoint pins, scrub marker and user location. Holds no state of its own: the
/// hosting screen owns the cameras, the style-URL cache, route framing, the content insets and
/// every control drawn over the map, and learns the map's frame and taps via the callbacks.
struct RouteMapView: View {
    let style: MapStyleOption
    /// The resolved MapLibre style URL for `style`. `nil` → falls back to Apple `.standard`.
    let osmStyleURL: URL?
    let routeOptions: [RouteOption]
    let selectedPlan: RoutePlan
    let startMarker: WaypointMarker?
    let endMarker: WaypointMarker?
    let scrubMarker: ScrubMarker?
    /// Whether MapLibre draws the heading beam on the blue dot. Pass `true` only once location
    /// access is already granted (see the comment on `osmMap`'s controller modifier).
    let showsHeadingIndicator: Bool
    /// Margins for MapLibre's logo and attribution controls.
    let controlMargins: CGPoint
    /// MapLibre's content inset: the part of the map the host's overlays cover. Follow-user tracking
    /// centres in the rest, and MapLibre adds it to any camera edge padding (see
    /// `RouteFraming.edgePadding(discounting:)`). Replaces MapLibre's automatic safe-area inset.
    let mapContentInset: UIEdgeInsets
    /// Extra safe-area padding for the Apple map, which centres `.userLocation` within its safe area.
    let appleSafeAreaInset: UIEdgeInsets
    @Binding var position: MapCameraPosition
    @Binding var mapLibreCamera: MapViewCamera
    /// Current map bearing in degrees (0 = north), captured from whichever engine is mounted.
    @Binding var currentHeading: Double
    /// The Apple path's last-seen camera, captured alongside `currentHeading`.
    @Binding var lastAppleCamera: MapCamera?
    var onMapFrameChange: (CGRect) -> Void
    var onTap: () -> Void

    /// Shared base image for the OSM path's start/end waypoint symbols — hoisted to a static
    /// constant so it isn't recreated on every `body` evaluation (only `.iconColor` differs
    /// between the two waypoints).
    private static let waypointSymbolImage = UIImage(systemName: "mappin.circle.fill")!
        .withRenderingMode(.alwaysTemplate)

    var body: some View {
        if let appleStyle = style.appleMapStyle {
            appleMap(style: appleStyle)
        } else if let osmStyleURL {
            osmMap(styleURL: osmStyleURL)
        } else {
            // The style URL hasn't been resolved yet (or failed: a generated file that couldn't
            // be written) — degrade to Apple's standard style rather
            // than pointing MapLibre at a guaranteed-nonexistent file.
            // The host's `.task(id: selectedMapStyle)` populates its cache, which re-evaluates this
            // view and switches to `osmMap` as soon as it lands.
            appleMap(style: .standard)
        }
    }

    private var nonSelectedRouteOptions: [RouteOption] {
        routeOptions.filter { $0.plan != selectedPlan }
    }

    private var selectedRouteOption: RouteOption? {
        routeOptions.first(where: { $0.plan == selectedPlan })
    }

    private func appleMap(style: MapStyle) -> some View {
        Map(position: $position) {
            // Plain dot only: MapKit draws no heading beam on a north-up map (confirmed on a
            // device), so the GitHub #28 beam is OSM-only. See `osmMap`.
            UserAnnotation()
            ForEach(nonSelectedRouteOptions) { option in
                if let journey = option.journey {
                    MapPolyline(coordinates: journey.allCoordinates)
                        .stroke(option.plan.mapColor, lineWidth: 3)
                }
            }
            if let selectedOption = selectedRouteOption,
               let journey = selectedOption.journey {
                MapPolyline(coordinates: journey.allCoordinates)
                    .stroke(selectedOption.plan.mapColor, lineWidth: 5)
            }
            if let startMarker {
                Marker(startMarker.title, coordinate: startMarker.coordinate.clCoordinate).tint(.green)
            }
            if let endMarker {
                Marker(endMarker.title, coordinate: endMarker.coordinate.clCoordinate).tint(.red)
            }
            if let marker = scrubMarker {
                Annotation("", coordinate: marker.position.coordinate.clCoordinate, anchor: .center) {
                    Circle()
                        .fill(marker.plan.mapColor)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(.white, lineWidth: 3))
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(style)
        .safeAreaPadding(EdgeInsets(
            top: appleSafeAreaInset.top, leading: appleSafeAreaInset.left,
            bottom: appleSafeAreaInset.bottom, trailing: appleSafeAreaInset.right
        ))
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { onMapFrameChange($0) }
        // Full screen, under the status bar and navigation bar too. The host insets the camera
        // for the bars and the card (`mapContentInset`, `appleSafeAreaInset`).
        .ignoresSafeArea()
        .onTapGesture { onTap() }
        // Keep the OSM-path camera in sync with user-driven Apple-map gestures (pan/zoom/rotate),
        // not just the 3 programmatic recenters the host's `updateCamera(to:)` already covers —
        // otherwise switching to an OSM style discards whatever the user just panned to. Only
        // mounted while an Apple style is active, so this can't fight with the OSM path's own
        // camera sync below.
        // Also captures the live camera/heading for the host's `compassButton` — MapKit's own
        // `MapCompass` control isn't used here because it's pinned to the map's top-trailing
        // corner, which sat under the old search bar (GitHub #3 follow-up); a custom button stacked
        // above `recenterButton` replaces it for both engines.
        .onMapCameraChange(frequency: .onEnd) { context in
            mapLibreCamera = MapCameraConversion.mapViewCamera(for: context.region)
            lastAppleCamera = context.camera
            currentHeading = context.camera.heading
        }
    }

    private func osmMap(styleURL: URL) -> some View {
        MapLibreSwiftUI.MapView(styleURL: styleURL, camera: $mapLibreCamera) {
            for option in nonSelectedRouteOptions {
                if let journey = option.journey {
                    let source = ShapeSource(identifier: "route-\(option.plan.rawValue)") {
                        MLNPolylineFeature(coordinates: journey.allCoordinates)
                    }
                    LineStyleLayer(identifier: "route-\(option.plan.rawValue)-line", source: source)
                        .lineCap(.round)
                        .lineJoin(.round)
                        .lineColor(option.plan.mapUIColor)
                        .lineWidth(3)
                }
            }
            if let selectedOption = selectedRouteOption,
               let journey = selectedOption.journey {
                let source = ShapeSource(identifier: "route-\(selectedOption.plan.rawValue)-selected") {
                    MLNPolylineFeature(coordinates: journey.allCoordinates)
                }
                LineStyleLayer(identifier: "route-\(selectedOption.plan.rawValue)-selected-line", source: source)
                    .lineCap(.round)
                    .lineJoin(.round)
                    .lineColor(selectedOption.plan.mapUIColor)
                    .lineWidth(5)
            }
            if let startMarker {
                let startSource = ShapeSource(identifier: "waypoint-start") {
                    MLNPointFeature(coordinate: startMarker.coordinate.clCoordinate)
                }
                // No `.text(...)` label here (unlike the Apple path's `Marker(title, ...)`):
                // MapLibre/Mapbox GL suppresses a symbol's icon entirely if its text can't be
                // rendered (e.g. a glyph-server fetch failure), which is exactly what broke these
                // markers when a `.text("Start")` + external glyphs URL were added in an earlier
                // pass — confirmed by removing them and observing the icons reappear. Not worth
                // re-attempting for a cosmetic label given that fragility.
                SymbolStyleLayer(identifier: "waypoint-start-symbol", source: startSource)
                    .iconImage(RouteMapView.waypointSymbolImage)
                    .iconColor(.systemGreen)
            }
            if let endMarker {
                let endSource = ShapeSource(identifier: "waypoint-end") {
                    MLNPointFeature(coordinate: endMarker.coordinate.clCoordinate)
                }
                SymbolStyleLayer(identifier: "waypoint-end-symbol", source: endSource)
                    .iconImage(RouteMapView.waypointSymbolImage)
                    .iconColor(.systemRed)
            }
            // Declared last so it draws above the routes and waypoints.
            if let marker = scrubMarker {
                let scrubSource = ShapeSource(identifier: "scrub-position") {
                    MLNPointFeature(coordinate: marker.position.coordinate.clCoordinate)
                }
                CircleStyleLayer(identifier: "scrub-position-circle", source: scrubSource)
                    .radius(7)
                    .color(marker.plan.mapUIColor)
                    .strokeColor(.white)
                    .strokeWidth(3)
            }
        }
        // Move MapLibre's attribution control out from under the host's bottom-right layers button
        // (which the ODbL/OpenFreeMap-required attribution must stay visible/tappable
        // under). Only needed here — Apple's own `Map` has no competing attribution control.
        // No `CompassView()` here (unlike this file's history) — it's pinned to the map's
        // top-trailing corner, which sat under the old search bar (GitHub #3 follow-up); the
        // host's `compassButton`, stacked above `recenterButton`, replaces it for both engines
        // instead. Both controls lift above the card (via `controlMargins`), since it would
        // otherwise cover them at the bottom-left.
        .mapControls {
            LogoView().margins(controlMargins)
            AttributionButton().position(.bottomLeft).margins(controlMargins)
        }
        // Heading "gaze" beam on the blue dot (GitHub #28), MapLibre's own
        // `showsUserHeadingIndicator`. OSM styles only: the Apple path has no equivalent (see
        // `appleMap`). Gated on existing authorization (`showsHeadingIndicator`, the host's
        // `isLocationAuthorized`) because setting it `true` also turns on `showsUserLocation`,
        // which would fire the system permission prompt at launch for a not-yet-asked user.
        // `isLocationAuthorized` is a non-observable read, so the host samples it in its `body`
        // and re-samples it on every re-render (e.g. the camera change that follows a successful
        // recenter). swiftui-dsl only runs this closure from `updateUIViewController`, never on
        // initial mount — any later re-render applies it.
        // The first such update can still arrive before layout, so wait for a real frame: setting
        // the flag on a 0x0 view starts location updates too early, and launch auto-centering then
        // flies in from world zoom, where MapLibre clamps latitude to 0 and strands the camera on
        // the equator.
        .unsafeMapViewControllerModifier { [showsHeading = showsHeadingIndicator] controller in
            if controller.mapView.frame.size != .zero,
               controller.mapView.showsUserHeadingIndicator != showsHeading {
                controller.mapView.showsUserHeadingIndicator = showsHeading
            }
        }
        .mapContentInset(mapContentInset)
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { onMapFrameChange($0) }
        // Full screen, under the status bar and navigation bar too. The host insets the camera
        // for the bars and the card (`mapContentInset`, `appleSafeAreaInset`).
        .ignoresSafeArea()
        .onTapGesture { onTap() }
        // Propagate user-driven OSM-map gestures back to the Apple-path camera, mirroring
        // `appleMap`'s `.onMapCameraChange` above. Guarded to gesture-originated changes
        // (`lastReasonForChange != .programmatic`) so this doesn't just re-derive `position` from
        // the host's own `updateCamera(to:)`/cache-driven writes to `mapLibreCamera`. Only mounted
        // while an OSM style is active, so this can't fight with the Apple path's own sync above.
        .onChange(of: mapLibreCamera) { _, newValue in
            // Heading capture for the host's `compassButton`, unguarded by `lastReasonForChange`
            // (unlike the `position` sync below) so it also reflects the host's own
            // `resetToNorth()` writes. Only the `.centered` case (the one gestures produce)
            // carries a `direction`; tracking states don't, so heading tracking is a no-op while
            // user-location tracking is active.
            if case let .centered(onCoordinate: _, zoom: _, pitch: _, pitchRange: _, direction: direction) = newValue.state {
                currentHeading = direction
            }
            guard let reason = newValue.lastReasonForChange, reason != .programmatic,
                  let region = MapCameraConversion.region(for: newValue)
            else { return }
            position = .region(region)
        }
    }
}
