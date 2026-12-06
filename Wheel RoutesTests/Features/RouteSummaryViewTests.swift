import Testing
@testable import Wheel_Routes

struct RouteSummaryViewTests {

    private func samples(_ elevations: [Int]) -> [ElevationSample] {
        elevations.enumerated().map { ElevationSample(distanceMetres: Double($0.offset * 100), elevationMetres: $0.element) }
    }

    @Test func domainSpansLowestToHighest() {
        #expect(RouteSummaryView.elevationDomain(for: samples([20, 175, 60])) == 20...175)
    }

    @Test func flatRouteDomainIsNotDegenerate() {
        #expect(RouteSummaryView.elevationDomain(for: samples([50, 50])) == 50...60)
    }

    @Test func emptySamplesGiveDefaultDomain() {
        #expect(RouteSummaryView.elevationDomain(for: []) == 0...10)
    }

    @Test func distanceDomainSpansZeroToLastSample() {
        let s = [0.0, 5, 12].map { ElevationSample(distanceMetres: $0, elevationMetres: 0) }
        #expect(RouteSummaryView.distanceDomain(for: s) == 0...12)
    }

    @Test func zeroLengthRouteDistanceDomainIsNotDegenerate() {
        let s = [0.0, 0].map { ElevationSample(distanceMetres: $0, elevationMetres: 0) }
        #expect(RouteSummaryView.distanceDomain(for: s) == 0...1)
    }

    @Test func emptySamplesGiveDefaultDistanceDomain() {
        #expect(RouteSummaryView.distanceDomain(for: []) == 0...1)
    }

    // MARK: - Scrubber (GitHub #33)

    private func position(distance: Double, elevation: Double) -> RoutePosition {
        RoutePosition(distanceMetres: distance, elevationMetres: elevation, coordinate: Coordinate(longitude: 0, latitude: 0))
    }

    @Test func scrubReadoutMetric() {
        #expect(RouteSummaryView.scrubReadout(for: position(distance: 3210, elevation: 86.6), metric: true) == "3.2 km · 87 m")
    }

    @Test func scrubReadoutImperial() {
        #expect(RouteSummaryView.scrubReadout(for: position(distance: 3218.7, elevation: 86.9), metric: false) == "2.0 mi · 285 ft")
    }

    @Test func scrubAccessibilityValueInWords() {
        #expect(RouteSummaryView.scrubAccessibilityValue(for: position(distance: 3210, elevation: 86.6), metric: true) == "3.2 kilometres, 87 metres")
        #expect(RouteSummaryView.scrubAccessibilityValue(for: position(distance: 3218.7, elevation: 86.9), metric: false) == "2.0 miles, 285 feet")
    }

    @Test func adjustStepsFivePercentAndClamps() {
        #expect(RouteSummaryView.adjustedScrubDistance(nil, increment: true, total: 1000) == 0)
        #expect(RouteSummaryView.adjustedScrubDistance(nil, increment: false, total: 1000) == 0)
        #expect(RouteSummaryView.adjustedScrubDistance(100, increment: true, total: 1000) == 150)
        #expect(RouteSummaryView.adjustedScrubDistance(980, increment: true, total: 1000) == 1000)
        #expect(RouteSummaryView.adjustedScrubDistance(20, increment: false, total: 1000) == 0)
    }
}
