import Foundation
import Testing
@testable import Wheel_Routes

/// Checks the bundled `WheelRoutesCycle.json` MapLibre style ("Cycle Map"): a copy of
/// OpenFreeMap's Liberty style with extra `wr-*` cycling layers.
struct CycleStyleTests {

    private func styleURL() throws -> URL {
        try #require(Bundle.main.url(forResource: "WheelRoutesCycle", withExtension: "json"))
    }

    private func style() throws -> [String: Any] {
        let data = try Data(contentsOf: try styleURL())
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func layers() throws -> [[String: Any]] {
        try #require(try style()["layers"] as? [[String: Any]])
    }

    private func layer(_ id: String) throws -> [String: Any] {
        try #require(try layers().first { $0["id"] as? String == id })
    }

    private static let cycleLineLayerIDs = [
        "wr-bike-friendly-path", "wr-cycleway", "wr-cycleway-unpaved", "wr-no-bikes",
    ]

    @Test func bundledCycleStyleIsAV8StyleNamedForTheApp() throws {
        let style = try style()
        #expect(style["version"] as? Int == 8)
        #expect(style["name"] as? String == "Wheel Routes Cycle")
    }

    @Test func usesOpenFreeMapSourceGlyphsAndSprite() throws {
        let style = try style()
        let sources = try #require(style["sources"] as? [String: Any])
        let openMapTiles = try #require(sources["openmaptiles"] as? [String: Any])
        #expect(openMapTiles["type"] as? String == "vector")
        #expect(openMapTiles["url"] as? String == "https://tiles.openfreemap.org/planet")
        #expect(style["glyphs"] as? String == "https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf")
        let sprite = try #require(style["sprite"] as? String)
        #expect(sprite.hasPrefix("https://tiles.openfreemap.org/sprites/"))
    }

    @Test func containsTheCycleLayers() throws {
        let ids = try layers().compactMap { $0["id"] as? String }
        for id in Self.cycleLineLayerIDs + ["wr-bike-poi"] {
            #expect(ids.contains(id), "missing layer \(id)")
        }
        for id in Self.cycleLineLayerIDs {
            let layer = try layer(id)
            #expect(layer["source-layer"] as? String == "transportation")
            #expect(layer["type"] as? String == "line")
        }
    }

    /// Text labels (street names, places, POI names) must draw over the cycle lines. Icon-only
    /// symbols such as Liberty's one-way arrows sit mid-stack, below its bridge layers, and the
    /// cycle lines deliberately go above those so cycleways on bridges stay visible.
    @Test func cycleLayersSitBelowAllTextLabels() throws {
        let layers = try layers()
        let firstTextLabelIndex = try #require(layers.firstIndex { layer in
            layer["type"] as? String == "symbol"
                && (layer["layout"] as? [String: Any])?["text-field"] != nil
        })
        for id in Self.cycleLineLayerIDs {
            let index = try #require(layers.firstIndex { $0["id"] as? String == id })
            #expect(index < firstTextLabelIndex, "\(id) draws above text labels")
        }
    }

    @Test func cycleLayersSitAboveEveryRoadAndBridgeLine() throws {
        let layers = try layers()
        let lastTransportationLineIndex = try #require(layers.lastIndex { layer in
            layer["type"] as? String == "line"
                && layer["source-layer"] as? String == "transportation"
                && !((layer["id"] as? String)?.hasPrefix("wr-") ?? false)
        })
        for id in Self.cycleLineLayerIDs {
            let index = try #require(layers.firstIndex { $0["id"] as? String == id })
            #expect(index > lastTransportationLineIndex, "\(id) is hidden under a road/bridge layer")
        }
    }

    /// Lines drawn after an extrusion layer paint straight across its faces on a pitched camera
    /// (e.g. turn-by-turn navigation), so every cycle line must come before Liberty's buildings.
    @Test func cycleLayersSitBelowBuildings() throws {
        let layers = try layers()
        let firstBuildingIndex = try #require(layers.firstIndex { $0["source-layer"] as? String == "building" })
        for id in Self.cycleLineLayerIDs {
            let index = try #require(layers.firstIndex { $0["id"] as? String == id })
            #expect(index < firstBuildingIndex, "\(id) draws over buildings")
        }
    }

    @Test func cycleLayerColoursAreNotRouteColours() throws {
        let cycleway = try #require(try layer("wr-cycleway")["paint"] as? [String: Any])
        #expect(cycleway["line-color"] as? String == "#0B5FD9")
        let friendly = try #require(try layer("wr-bike-friendly-path")["paint"] as? [String: Any])
        #expect(friendly["line-color"] as? String == "#7FB2F0")
    }

    @Test func containsNoThunderforestOrAPIKeyReference() throws {
        let text = try String(contentsOf: try styleURL(), encoding: .utf8).lowercased()
        #expect(!text.contains("thunderforest"))
        #expect(!text.contains("apikey"))
    }
}
