import CoreGraphics
import CoreLocation
import MapLibreSwiftUI

/// How `MapView` starts MapLibre's follow-user tracking: first centre on a fresh fix
/// (`approach(to:)`), then, once that camera has settled, switch to `tracking`.
///
/// Writing `tracking` straight away is unsafe in two ways (GitHub F3, Stage B final review):
/// - If MapLibre is still at world zoom (on a cold launch its first zoom can be lost while the
///   view is 0×0), the fly-in starts from a zoom where the whole world fits the map's height.
///   MapLibre then clamps latitude to 0, so the camera pans in longitude only, zooms in on the
///   equator and is stranded over open sea.
/// - swiftui-dsl ignores a camera equal to the last one it applied, so writing `tracking` again
///   while the binding already holds it (Recenter on a stranded map) does nothing.
///
/// Centring on the fix first fixes both: `setCamera` targets the fix directly, whatever the
/// starting zoom, and the binding always changes twice.
enum UserTrackingCamera {
    static let zoom: Double = 15
    /// Wait between `approach(to:)` and `tracking`: longer than MapLibre's default 0.3 s camera
    /// animation, so tracking starts from the fix rather than mid-flight.
    static let settleDelay: Duration = .milliseconds(500)

    static func approach(to fix: CLLocationCoordinate2D) -> MapViewCamera {
        .center(fix, zoom: zoom)
    }

    static let tracking = MapViewCamera.trackUserLocation(zoom: zoom)

    /// The fix the launch auto-centre should move to, or `nil` while it must wait or not run:
    /// nothing is pending, there's no fix yet, the map hasn't been measured, or a trip has started
    /// (the route screen owns the camera then).
    static func launchFix(pending: Bool, fix: CLLocationCoordinate2D?, mapFrame: CGRect, hasTrip: Bool) -> CLLocationCoordinate2D? {
        guard pending, !hasTrip, !mapFrame.isEmpty else { return nil }
        return fix
    }
}
