import Charts
import SwiftUI

/// Floating card over the map: distance · duration · elevation gain/loss, plus an elevation
/// profile when the journey has complete elevation data. Layout is build-and-manual-check only;
/// `elevationDomain(for:)` and `distanceDomain(for:)` are the tested logic.
struct RouteSummaryView: View {
    let journey: Journey
    let tint: Color
    /// Elevation scrubber position in metres along the route (GitHub #33); `nil` = no line.
    @Binding var scrubDistance: Double?

    @AppStorage("useMetric") private var useMetric = true
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// Y-axis range for the profile: lowest to highest sample, at least 10 m tall so a flat
    /// route doesn't collapse to a zero-height domain. Empty input gives `0...10`.
    static func elevationDomain(for samples: [ElevationSample]) -> ClosedRange<Int> {
        let heights = samples.map(\.elevationMetres)
        guard let lowest = heights.min(), let highest = heights.max() else { return 0...10 }
        return lowest...max(highest, lowest + 10)
    }

    /// X-axis range for the profile: 0 to the last sample's distance, so the line fills the chart
    /// width instead of Swift Charts rounding the domain up. At least 1 so a zero-length route
    /// isn't degenerate. Empty input gives `0...1`.
    static func distanceDomain(for samples: [ElevationSample]) -> ClosedRange<Double> {
        guard let last = samples.last?.distanceMetres else { return 0...1 }
        return 0...max(last, 1)
    }

    /// Scrubber label, e.g. `"3.2 km · 87 m"`.
    static func scrubReadout(for position: RoutePosition, metric: Bool) -> String {
        let distance = Journey.formattedDistance(metres: position.distanceMetres, metric: metric)
        let height = Journey.formattedHeight(metres: Int(position.elevationMetres.rounded()), metric: metric)
        return "\(distance) · \(height)"
    }

    /// VoiceOver value for the scrubber, units in words, e.g. `"3.2 kilometres, 87 metres"`.
    static func scrubAccessibilityValue(for position: RoutePosition, metric: Bool) -> String {
        let metres = position.elevationMetres.rounded()
        if metric {
            return String(format: "%.1f kilometres, %d metres", position.distanceMetres / 1000, Int(metres))
        }
        return String(format: "%.1f miles, %d feet", position.distanceMetres / 1609.344, Int((metres * 3.28084).rounded()))
    }

    /// VoiceOver adjustable step: 5% of the route, clamped to `0...total`. With no line yet, places it at the start.
    static func adjustedScrubDistance(_ current: Double?, increment: Bool, total: Double) -> Double {
        guard let current else { return 0 }
        let step = total * 0.05
        return min(max(current + (increment ? step : -step), 0), total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            statsRow
            if verticalSizeClass != .compact, let profile = journey.elevationProfile {
                profileChart(profile)
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    /// One line when it fits; otherwise distance · duration above the elevation figures, so a
    /// narrow phone or large Dynamic Type never truncates the descent.
    private var statsRow: some View {
        let basics = [journey.formattedDistance(metric: useMetric), journey.formattedDuration()]
            .joined(separator: " · ")
        let elevation = journey.formattedElevation(metric: useMetric)
        return ViewThatFits(in: .horizontal) {
            statsText([basics, elevation].compactMap { $0 }.joined(separator: " · "))
            VStack(alignment: .leading, spacing: 2) {
                statsText(basics)
                if let elevation { statsText(elevation) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statsAccessibilityLabel(basics: basics))
    }

    private func statsText(_ string: String) -> some View {
        Text(string)
            .font(.subheadline)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private func statsAccessibilityLabel(basics: String) -> String {
        var parts = [journey.formattedDistance(metric: useMetric), journey.formattedDuration()]
        if let (gain, loss) = journey.elevationGainLoss {
            parts.append("climb \(Journey.formattedHeight(metres: gain, metric: useMetric))")
            parts.append("descent \(Journey.formattedHeight(metres: loss, metric: useMetric))")
        }
        return parts.joined(separator: ", ")
    }

    /// `AreaPlot` has no constant-baseline form, so each sample carries the y-domain floor.
    private struct AreaSample {
        let distanceMetres: Double
        let base: Int
        let elevationMetres: Int
    }

    private func profileChart(_ profile: [ElevationSample]) -> some View {
        let domain = Self.elevationDomain(for: profile)
        let distanceDomain = Self.distanceDomain(for: profile)
        let area = profile.map {
            AreaSample(distanceMetres: $0.distanceMetres, base: domain.lowerBound, elevationMetres: $0.elevationMetres)
        }
        let scrub = scrubDistance.flatMap { journey.position(atDistance: $0) }
        return Chart {
            AreaPlot(
                area,
                x: .value("Distance", \.distanceMetres),
                yStart: .value("Base", \.base),
                yEnd: .value("Elevation", \.elevationMetres)
            )
            .foregroundStyle(tint.opacity(0.25))
            LinePlot(
                profile,
                x: .value("Distance", \.distanceMetres),
                y: .value("Elevation", \.elevationMetres)
            )
            .foregroundStyle(tint)
            if let scrub {
                RuleMark(x: .value("Scrub", scrub.distanceMetres))
                    .foregroundStyle(.primary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    // Kept inside the chart so the card's height never changes when the line appears, and
                    // inside the plot horizontally so it can't cover the y-axis labels at the route's end.
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .chart))) {
                        Text(Self.scrubReadout(for: scrub, metric: useMetric))
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.regularMaterial, in: Capsule())
                    }
                PointMark(x: .value("Scrub", scrub.distanceMetres), y: .value("Elevation", scrub.elevationMetres))
                    .foregroundStyle(tint)
                    .symbolSize(40)
            }
        }
        .chartXScale(domain: distanceDomain)
        .chartYScale(domain: domain)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(values: [domain.lowerBound, domain.upperBound]) { value in
                AxisValueLabel {
                    if let metres = value.as(Int.self) {
                        Text(Journey.formattedHeight(metres: metres, metric: useMetric))
                            .font(.caption2)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard let plotFrame = proxy.plotFrame else { return }
                                let x = value.location.x - geometry[plotFrame].origin.x
                                guard let distance = proxy.value(atX: x, as: Double.self) else { return }
                                scrubDistance = min(max(distance, distanceDomain.lowerBound), distanceDomain.upperBound)
                            }
                        // No `onEnded`: the line stays where the finger lifts; a map tap dismisses it.
                    )
            }
        }
        .frame(height: 60)
        .sensoryFeedback(.selection, trigger: scrubDistance != nil) { old, new in !old && new }
        .accessibilityElement()
        .accessibilityLabel("Elevation profile")
        .accessibilityValue(scrub.map { Self.scrubAccessibilityValue(for: $0, metric: useMetric) } ?? "No point selected")
        .accessibilityAdjustableAction { direction in
            scrubDistance = Self.adjustedScrubDistance(
                scrubDistance, increment: direction == .increment, total: distanceDomain.upperBound
            )
        }
    }
}
