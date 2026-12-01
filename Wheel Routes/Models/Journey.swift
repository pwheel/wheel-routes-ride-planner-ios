//
//  Journey.swift
//  Wheel Routes
//

import Foundation
import CoreLocation

enum RoutePlan: String, Codable, CaseIterable {
    case balanced, quietest, fastest

    var displayName: String {
        switch self {
        case .balanced: return "Balanced"
        case .quietest: return "Quietest"
        case .fastest:  return "Fastest"
        }
    }
}

struct Coordinate: Codable, Equatable {
    let longitude: Double
    let latitude: Double

    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct Segment: Codable, Identifiable, Equatable {
    let number: Int
    let name: String
    let distanceMetres: Int
    let timeSeconds: Int
    let turn: String?
    let points: [Coordinate]
    /// Per-point elevation in metres, parallel to `points`. Empty when the API omits it.
    var elevations: [Int] = []
    /// Per-point distance in metres from the previous point, parallel to `points` (first is 0). Empty when omitted.
    var pointDistances: [Int] = []

    var id: Int { number }

    func formattedDistance(metric: Bool) -> String {
        if metric {
            let km = Double(distanceMetres) / 1000.0
            return String(format: "%.1f km", km)
        } else {
            let miles = Double(distanceMetres) / 1609.344
            return String(format: "%.1f mi", miles)
        }
    }
}

struct Journey: Codable, Identifiable, Equatable {
    let number: Int
    let plan: RoutePlan
    let lengthMetres: Int
    let timeSeconds: Int
    let segments: [Segment]

    var id: Int { number }

    func formattedDistance(metric: Bool) -> String {
        Self.formattedDistance(metres: Double(lengthMetres), metric: metric)
    }

    static func formattedDistance(metres: Double, metric: Bool) -> String {
        metric ? String(format: "%.1f km", metres / 1000.0) : String(format: "%.1f mi", metres / 1609.344)
    }

    func formattedDuration() -> String {
        let minutes = timeSeconds / 60
        if minutes < 60 { return "\(minutes) min" }
        return "\(minutes / 60) hr \(minutes % 60) min"
    }

    var allCoordinates: [CLLocationCoordinate2D] {
        segments.flatMap(\.points).map(\.clCoordinate)
    }

    /// True when there is at least one segment and every segment has exactly one elevation per point.
    private var hasCompleteElevations: Bool {
        !segments.isEmpty && segments.allSatisfy { !$0.elevations.isEmpty && $0.elevations.count == $0.points.count }
    }

    /// Raw sum of rises and falls (no smoothing), summed within each segment so a shared
    /// segment endpoint is not double counted. `nil` when elevation data is missing or mismatched.
    var elevationGainLoss: (gain: Int, loss: Int)? {
        guard hasCompleteElevations else { return nil }
        var gain = 0, loss = 0
        for segment in segments {
            for (previous, next) in zip(segment.elevations, segment.elevations.dropFirst()) {
                let delta = next - previous
                if delta > 0 { gain += delta } else { loss -= delta }
            }
        }
        return (gain, loss)
    }

    /// Elevation against cumulative distance along the route. `nil` under the same conditions as
    /// `elevationGainLoss`, or when per-point distances are missing/mismatched or there are fewer than 2 samples.
    var elevationProfile: [ElevationSample]? {
        guard hasCompleteElevations,
              segments.allSatisfy({ $0.pointDistances.count == $0.points.count }) else { return nil }
        var samples: [ElevationSample] = []
        var runningDistance = 0.0
        for (segmentIndex, segment) in segments.enumerated() {
            for index in segment.elevations.indices {
                runningDistance += Double(segment.pointDistances[index])
                // The first point of each later segment repeats the previous segment's last point.
                if segmentIndex > 0 && index == 0 { continue }
                samples.append(ElevationSample(distanceMetres: runningDistance, elevationMetres: segment.elevations[index]))
            }
        }
        return samples.count >= 2 ? samples : nil
    }

    /// The point `distance` metres along the route, linearly interpolating coordinate and
    /// elevation between the neighbouring points. Distances outside the route clamp to its ends.
    /// `nil` under the same conditions as `elevationProfile`.
    func position(atDistance distance: Double) -> RoutePosition? {
        guard elevationProfile != nil else { return nil }
        var distances: [Double] = []
        var coordinates: [Coordinate] = []
        var elevations: [Int] = []
        var runningDistance = 0.0
        for (segmentIndex, segment) in segments.enumerated() {
            for index in segment.points.indices {
                runningDistance += Double(segment.pointDistances[index])
                if segmentIndex > 0 && index == 0 { continue }
                distances.append(runningDistance)
                coordinates.append(segment.points[index])
                elevations.append(segment.elevations[index])
            }
        }
        guard let first = distances.first, let last = distances.last else { return nil }
        let clamped = min(max(distance, first), last)
        let upper = distances.firstIndex { $0 >= clamped } ?? distances.count - 1
        let lower = max(upper - 1, 0)
        let span = distances[upper] - distances[lower]
        let t = span > 0 ? (clamped - distances[lower]) / span : 0
        let from = coordinates[lower], to = coordinates[upper]
        return RoutePosition(
            distanceMetres: clamped,
            elevationMetres: Double(elevations[lower]) + Double(elevations[upper] - elevations[lower]) * t,
            coordinate: Coordinate(
                longitude: from.longitude + (to.longitude - from.longitude) * t,
                latitude: from.latitude + (to.latitude - from.latitude) * t
            )
        )
    }

    func formattedElevation(metric: Bool) -> String? {
        guard let (gain, loss) = elevationGainLoss else { return nil }
        return "↑ \(Self.formattedHeight(metres: gain, metric: metric)) ↓ \(Self.formattedHeight(metres: loss, metric: metric))"
    }

    static func formattedHeight(metres: Int, metric: Bool) -> String {
        if metric { return "\(metres) m" }
        return "\(Int((Double(metres) * 3.28084).rounded())) ft"
    }
}

struct ElevationSample: Equatable {
    let distanceMetres: Double
    let elevationMetres: Int
}

/// A point along a journey, from `Journey.position(atDistance:)` — drives the elevation scrubber.
struct RoutePosition: Equatable {
    let distanceMetres: Double
    let elevationMetres: Double
    let coordinate: Coordinate
}
