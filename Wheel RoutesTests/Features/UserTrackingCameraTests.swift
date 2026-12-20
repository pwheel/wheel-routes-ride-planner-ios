import CoreGraphics
import CoreLocation
import MapLibreSwiftUI
import Testing
@testable import Wheel_Routes

struct UserTrackingCameraTests {

    private let fix = CLLocationCoordinate2D(latitude: 52.2053, longitude: 0.1218)
    private let measuredMap = CGRect(x: 0, y: 116, width: 402, height: 758)

    // MARK: - Camera sequence

    @Test func approachCentresOnTheFixAtTrackingZoom() {
        let camera = UserTrackingCamera.approach(to: fix)
        guard case let .centered(onCoordinate: coordinate, zoom: zoom, pitch: _, pitchRange: _, direction: _) = camera.state else {
            Issue.record("Expected a centred camera, got \(camera.state)")
            return
        }
        #expect(coordinate.latitude == fix.latitude)
        #expect(coordinate.longitude == fix.longitude)
        #expect(zoom == UserTrackingCamera.zoom)
    }

    @Test func trackingFollowsTheUserAtTrackingZoom() {
        guard case let .trackingUserLocation(zoom: zoom, pitch: _, pitchRange: _, direction: _) = UserTrackingCamera.tracking.state else {
            Issue.record("Expected a tracking camera, got \(UserTrackingCamera.tracking.state)")
            return
        }
        #expect(zoom == UserTrackingCamera.zoom)
    }

    /// swiftui-dsl ignores a camera equal to the last one it applied, so writing the tracking camera
    /// while the binding already holds it does nothing. The approach step must always differ from it.
    @Test func approachAlwaysDiffersFromTracking() {
        #expect(UserTrackingCamera.approach(to: fix) != UserTrackingCamera.tracking)
    }

    // MARK: - Launch auto-centre gate

    @Test func launchCentresOnceTheFixAndMapAreReady() {
        let result = UserTrackingCamera.launchFix(pending: true, fix: fix, mapFrame: measuredMap, hasTrip: false)
        #expect(result?.latitude == fix.latitude)
        #expect(result?.longitude == fix.longitude)
    }

    @Test func launchWaitsForTheFix() {
        #expect(UserTrackingCamera.launchFix(pending: true, fix: nil, mapFrame: measuredMap, hasTrip: false) == nil)
    }

    @Test func launchWaitsForTheMapToBeMeasured() {
        #expect(UserTrackingCamera.launchFix(pending: true, fix: fix, mapFrame: .zero, hasTrip: false) == nil)
    }

    @Test func launchDoesNothingWhenNotPending() {
        #expect(UserTrackingCamera.launchFix(pending: false, fix: fix, mapFrame: measuredMap, hasTrip: false) == nil)
    }

    @Test func launchNeverMovesTheCameraOffATrip() {
        #expect(UserTrackingCamera.launchFix(pending: true, fix: fix, mapFrame: measuredMap, hasTrip: true) == nil)
    }
}
