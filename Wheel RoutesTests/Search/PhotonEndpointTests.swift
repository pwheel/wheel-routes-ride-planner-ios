//
//  PhotonEndpointTests.swift
//  CycleStreets Ride PlannerTests
//

import Testing
import CoreLocation
@testable import Wheel_Routes

struct PhotonEndpointTests {

    @Test func searchBuildsCorrectURLWithoutBias() throws {
        let url = try PhotonEndpoint.search(query: "Cambridge", near: nil)
        #expect(url.host == "photon.komoot.io")
        // NOTE: `url.path` (no-arg) strips the trailing slash on this
        // toolchain's Foundation (verified via a standalone repro: it
        // returns "/api" even though `absoluteString`/`URLComponents.path`
        // both correctly retain "/api/", and the actual request URL is
        // correct). `path(percentEncoded:)` doesn't lose it, so use that.
        #expect(url.path(percentEncoded: false) == "/api/")
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["q"] == "Cambridge")
        #expect(items["limit"] == "6")
        #expect(items["lat"] == nil)
        #expect(items["lon"] == nil)
    }

    private func biasItems(_ latitude: Double, _ longitude: Double) throws -> [String: String] {
        let url = try PhotonEndpoint.search(query: "Cambridge", near: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    // Release step A5: Photon only gets an approximate position (about 1 km).
    @Test func searchRoundsBiasToTwoDecimals() throws {
        let items = try biasItems(52.2053, 0.1218)
        #expect(items["lat"] == "52.21")
        #expect(items["lon"] == "0.12")
    }

    @Test func searchRoundsNegativeBias() throws {
        let items = try biasItems(51.5074, -0.1278)
        #expect(items["lat"] == "51.51")
        #expect(items["lon"] == "-0.13")
    }

    @Test func searchBiasNeverHasMoreThanTwoDecimals() throws {
        for latitude in stride(from: -89.999, through: 89.999, by: 7.3337) {
            for longitude in stride(from: -179.999, through: 179.999, by: 13.1113) {
                let items = try biasItems(latitude, longitude)
                for value in [items["lat"], items["lon"]] {
                    let fraction = try #require(value?.split(separator: ".").last)
                    #expect(fraction.count <= 2, "\(value ?? "nil") is too precise")
                }
            }
        }
    }
}
