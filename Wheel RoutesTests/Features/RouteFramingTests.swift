import CoreLocation
import MapKit
import Testing
import UIKit
@testable import Wheel_Routes

struct RouteFramingTests {

    private let mapSize = CGSize(width: 402, height: 780)
    private let obstructions = UIEdgeInsets(top: 120, left: 0, bottom: 280, right: 0)

    private let northSouthRoute = [
        CLLocationCoordinate2D(latitude: 51.40, longitude: -2.36),
        CLLocationCoordinate2D(latitude: 52.20, longitude: -2.30),
    ]
    private let eastWestRoute = [
        CLLocationCoordinate2D(latitude: 52.20, longitude: -0.50),
        CLLocationCoordinate2D(latitude: 52.25, longitude: 1.20),
    ]

    /// Where `coordinate` lands on screen when `framing.region` fills a view of `mapSize`.
    private func screenPoint(of coordinate: CLLocationCoordinate2D, in framing: RouteFraming) -> CGPoint {
        screenPoint(of: coordinate, in: framing, mapSize: mapSize)
    }

    private func screenPoint(of coordinate: CLLocationCoordinate2D, in framing: RouteFraming, mapSize: CGSize) -> CGPoint {
        let region = framing.region
        let topLeft = MKMapPoint(CLLocationCoordinate2D(
            latitude: region.center.latitude + region.span.latitudeDelta / 2,
            longitude: region.center.longitude - region.span.longitudeDelta / 2
        ))
        let bottomRight = MKMapPoint(CLLocationCoordinate2D(
            latitude: region.center.latitude - region.span.latitudeDelta / 2,
            longitude: region.center.longitude + region.span.longitudeDelta / 2
        ))
        let point = MKMapPoint(coordinate)
        return CGPoint(
            x: (point.x - topLeft.x) / (bottomRight.x - topLeft.x) * mapSize.width,
            y: (point.y - topLeft.y) / (bottomRight.y - topLeft.y) * mapSize.height
        )
    }

    // MARK: - Fitting

    @Test func noCoordinatesGiveNoFraming() {
        #expect(RouteFraming(coordinates: [], mapSize: mapSize, obstructions: obstructions) == nil)
    }

    @Test func unmeasuredMapGivesNoFraming() {
        #expect(RouteFraming(coordinates: northSouthRoute, mapSize: .zero, obstructions: obstructions) == nil)
    }

    @Test func boundsEncloseEveryCoordinate() throws {
        let route = northSouthRoute + eastWestRoute
        let framing = try #require(RouteFraming(coordinates: route, mapSize: mapSize, obstructions: obstructions))
        #expect(framing.southWest.latitude == 51.40)
        #expect(framing.southWest.longitude == -2.36)
        #expect(framing.northEast.latitude == 52.25)
        #expect(framing.northEast.longitude == 1.20)
    }

    @Test(arguments: [0, 1])
    func wholeRouteLandsClearOfOverlays(routeIndex: Int) throws {
        let route = [northSouthRoute, eastWestRoute][routeIndex]
        let framing = try #require(RouteFraming(coordinates: route, mapSize: mapSize, obstructions: obstructions))
        for coordinate in route {
            let point = screenPoint(of: coordinate, in: framing)
            #expect(point.y >= obstructions.top - 0.5)
            #expect(point.y <= mapSize.height - obstructions.bottom + 0.5)
            #expect(point.x >= -0.5)
            #expect(point.x <= mapSize.width + 0.5)
        }
    }

    @Test func routeIsCentredInTheClearAreaNotTheView() throws {
        let framing = try #require(RouteFraming(coordinates: northSouthRoute, mapSize: mapSize, obstructions: obstructions))
        let north = screenPoint(of: northSouthRoute[1], in: framing)
        let south = screenPoint(of: northSouthRoute[0], in: framing)
        let clearAreaMidY = obstructions.top + (mapSize.height - obstructions.top - obstructions.bottom) / 2
        #expect(abs((north.y + south.y) / 2 - clearAreaMidY) < 1)
    }

    @Test func tallerCardZoomsOutFurther() throws {
        let oneLine = try #require(RouteFraming(
            coordinates: northSouthRoute, mapSize: mapSize,
            obstructions: UIEdgeInsets(top: 120, left: 0, bottom: 240, right: 0)
        ))
        let twoLine = try #require(RouteFraming(
            coordinates: northSouthRoute, mapSize: mapSize,
            obstructions: UIEdgeInsets(top: 120, left: 0, bottom: 280, right: 0)
        ))
        #expect(twoLine.region.span.latitudeDelta > oneLine.region.span.latitudeDelta)
    }

    @Test func singlePointRouteIsNotDegenerate() throws {
        let point = CLLocationCoordinate2D(latitude: 52.2, longitude: 0.12)
        let framing = try #require(RouteFraming(coordinates: [point], mapSize: mapSize, obstructions: obstructions))
        #expect(framing.northEast.latitude - framing.southWest.latitude >= RouteFraming.minimumSpanDegrees - 1e-9)
        #expect(framing.northEast.longitude - framing.southWest.longitude >= RouteFraming.minimumSpanDegrees - 1e-9)
        #expect(framing.region.span.latitudeDelta > 0)
        #expect(framing.region.span.longitudeDelta > 0)
    }

    @Test func shortRouteStaysCentredWhenWidenedToMinimumSpan() throws {
        let route = [
            CLLocationCoordinate2D(latitude: 52.2000, longitude: 0.1200),
            CLLocationCoordinate2D(latitude: 52.2002, longitude: 0.1202),
        ]
        let framing = try #require(RouteFraming(coordinates: route, mapSize: mapSize, obstructions: obstructions))
        #expect(abs((framing.southWest.latitude + framing.northEast.latitude) / 2 - 52.2001) < 1e-9)
        #expect(abs((framing.southWest.longitude + framing.northEast.longitude) / 2 - 0.1201) < 1e-9)
    }

    // MARK: - Edge padding

    @Test func edgePaddingAddsMarginToEachObstruction() throws {
        let framing = try #require(RouteFraming(coordinates: northSouthRoute, mapSize: mapSize, obstructions: obstructions))
        #expect(framing.edgePadding.top == 120 + RouteFraming.margin)
        #expect(framing.edgePadding.bottom == 280 + RouteFraming.margin)
        #expect(framing.edgePadding.left == RouteFraming.margin)
        #expect(framing.edgePadding.right == RouteFraming.margin)
    }

    @Test func oversizedObstructionsStillLeaveRoomForTheRoute() throws {
        // Landscape: the overlays nearly fill a short map.
        let landscape = CGSize(width: 874, height: 340)
        let framing = try #require(RouteFraming(
            coordinates: northSouthRoute, mapSize: landscape,
            obstructions: UIEdgeInsets(top: 150, left: 0, bottom: 180, right: 0)
        ))
        let clearHeight = landscape.height - framing.edgePadding.top - framing.edgePadding.bottom
        #expect(clearHeight >= landscape.height * RouteFraming.minimumClearFraction - 0.5)
        #expect(framing.edgePadding.top > 0)
        #expect(framing.edgePadding.bottom > framing.edgePadding.top)
    }

    @Test func mapLibrePaddingDiscountsItsOwnContentInset() throws {
        let framing = try #require(RouteFraming(coordinates: northSouthRoute, mapSize: mapSize, obstructions: obstructions))
        let padding = framing.edgePadding(discounting: UIEdgeInsets(top: 0, left: 10, bottom: 83, right: 0))
        #expect(padding.top == framing.edgePadding.top)
        #expect(padding.left == framing.edgePadding.left - 10)
        #expect(padding.bottom == framing.edgePadding.bottom - 83)
        #expect(padding.right == framing.edgePadding.right)
    }

    @Test func discountedPaddingIsNeverNegative() throws {
        let framing = try #require(RouteFraming(coordinates: northSouthRoute, mapSize: mapSize, obstructions: .zero))
        let padding = framing.edgePadding(discounting: UIEdgeInsets(top: 500, left: 500, bottom: 500, right: 500))
        #expect(padding == .zero)
    }

    // MARK: - Obstruction measuring

    @Test func fullWidthCardObstructsTheBottom() {
        // The map runs under the home indicator, so the card ends above the map's bottom edge.
        let insets = RouteFraming.obstructions(
            mapFrame: CGRect(x: 0, y: 116, width: 402, height: 758),
            cardFrame: CGRect(x: 0, y: 600, width: 402, height: 240)
        )
        #expect(insets.top == 0)
        #expect(insets.bottom == 274)
        #expect(insets.left == 0)
        #expect(insets.right == 0)
    }

    @Test func sideDockedCardObstructsTheLeft() {
        // Landscape: the card is docked on the left, at most 440 pt wide, and runs the map's height.
        let insets = RouteFraming.obstructions(
            mapFrame: CGRect(x: 0, y: 68, width: 874, height: 334),
            cardFrame: CGRect(x: 62, y: 120, width: 440, height: 282)
        )
        #expect(insets.left == 502)
        #expect(insets.bottom == 0)
        #expect(insets.top == 0)
        #expect(insets.right == 0)
    }

    @Test func sideDockedCardKeepsTheRouteInTheClearArea() throws {
        let map = CGRect(x: 0, y: 68, width: 874, height: 334)
        let insets = RouteFraming.obstructions(
            mapFrame: map,
            cardFrame: CGRect(x: 62, y: 120, width: 440, height: 282)
        )
        let landscape = map.size
        let framing = try #require(RouteFraming(coordinates: eastWestRoute, mapSize: landscape, obstructions: insets))
        // The route keeps the map's full height and stays clear of the card. The card takes 57% of
        // the width, so `minimumClearFraction` may shrink the margin beside it, but no more.
        #expect(framing.edgePadding.top == RouteFraming.margin)
        #expect(framing.edgePadding.bottom == RouteFraming.margin)
        #expect(framing.edgePadding.left >= 502 - RouteFraming.margin)
        for coordinate in eastWestRoute {
            #expect(screenPoint(of: coordinate, in: framing, mapSize: landscape).x >= 502 - RouteFraming.margin - 0.5)
        }
    }

    @Test func mapControlsObstructTheRight() {
        let insets = RouteFraming.obstructions(
            mapFrame: CGRect(x: 0, y: 116, width: 402, height: 758),
            cardFrame: CGRect(x: 0, y: 600, width: 402, height: 240),
            controlsFrame: CGRect(x: 330, y: 450, width: 56, height: 134)
        )
        #expect(insets.right == 72)
        #expect(insets.bottom == 274)
    }

    @Test func unmeasuredOverlaysGiveNoObstruction() {
        let insets = RouteFraming.obstructions(
            mapFrame: CGRect(x: 0, y: 116, width: 402, height: 758),
            cardFrame: .zero
        )
        #expect(insets == .zero)
    }

    @Test func overlaysOutsideTheMapGiveNoObstruction() {
        let insets = RouteFraming.obstructions(
            mapFrame: CGRect(x: 0, y: 100, width: 402, height: 500),
            cardFrame: CGRect(x: 0, y: 700, width: 402, height: 50),
            controlsFrame: CGRect(x: 500, y: 300, width: 56, height: 100)
        )
        #expect(insets == .zero)
    }

    @Test func barsAboveAFullScreenMapObstructTheTop() {
        // The map runs up under the status bar and navigation bar, which end at y = 116.
        let insets = RouteFraming.obstructions(
            mapFrame: CGRect(x: 0, y: 0, width: 402, height: 874),
            cardFrame: CGRect(x: 0, y: 600, width: 402, height: 240),
            contentTop: 116
        )
        #expect(insets.top == 116)
        #expect(insets.bottom == 274)
    }

    @Test func barsAboveTheMapObstructNothing() {
        let insets = RouteFraming.obstructions(
            mapFrame: CGRect(x: 0, y: 116, width: 402, height: 758),
            cardFrame: .zero,
            contentTop: 116
        )
        #expect(insets == .zero)
    }
}
