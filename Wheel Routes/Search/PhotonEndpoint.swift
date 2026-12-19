//
//  PhotonEndpoint.swift
//  CycleStreets Ride Planner
//

import Foundation
import CoreLocation

/// Builds request URLs for Photon's public demo geocoder API
/// (https://photon.komoot.io) — see
/// docs/superpowers/specs/2026-08-08-improve-typeahead-design.md for why
/// this replaced Apple MapKit for search.
enum PhotonEndpoint {
    private static let base = "https://photon.komoot.io/api/"

    /// `near`, when provided, biases (doesn't filter) results toward that
    /// coordinate via Photon's `lat`/`lon` params. It's rounded to two decimal
    /// places (about 1 km) first: enough to rank nearby results, without
    /// telling a third-party service exactly where the rider is (release
    /// step A5, Paul's choice; `PRIVACY.md` says so).
    static func search(query: String, near coordinate: CLLocationCoordinate2D?) throws -> URL {
        var c = URLComponents(string: base)!
        var items = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "6"),
        ]
        if let coordinate {
            items.append(URLQueryItem(name: "lat", value: approximate(coordinate.latitude)))
            items.append(URLQueryItem(name: "lon", value: approximate(coordinate.longitude)))
        }
        c.queryItems = items
        guard let url = c.url else { throw URLError(.badURL) }
        return url
    }

    /// Two decimal places, rounded (not truncated), printed without float noise.
    private static func approximate(_ degrees: CLLocationDegrees) -> String {
        String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), degrees)
    }
}
