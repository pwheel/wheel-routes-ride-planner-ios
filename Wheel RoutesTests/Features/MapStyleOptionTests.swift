import Foundation
import Testing
@testable import Wheel_Routes

struct MapStyleOptionTests {

    private static let cyclOSMTiles = [
        "https://a.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png",
        "https://b.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png",
        "https://c.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png",
    ]

    private func generatedDocument(_ option: MapStyleOption) throws -> MapLibreStyleDocument {
        guard case .generated(let document) = option.mapLibreStyleSource else {
            Issue.record("\(option) is not a generated style")
            throw CancellationError()
        }
        return document
    }

    @Test func appleStylesHaveNoMapLibreStyleSource() {
        for option in [MapStyleOption.appleStandard, .appleHybrid, .appleSatellite] {
            #expect(option.group == .apple)
            #expect(option.isApple)
            #expect(option.appleMapStyle != nil)
            #expect(option.mapLibreStyleSource == nil)
        }
    }

    @Test func osmStylesAreNotApple() {
        for option in [MapStyleOption.osmStandard, .cyclOSM, .cycleMap] {
            #expect(option.group == .openStreetMap)
            #expect(!option.isApple)
            #expect(option.appleMapStyle == nil)
        }
    }

    @Test func osmStandardLoadsRemoteOpenFreeMapLiberty() {
        let liberty = URL(string: "https://tiles.openfreemap.org/styles/liberty")!
        #expect(MapStyleOption.osmStandard.mapLibreStyleSource == .remote(liberty))
        #expect(MapStyleOption.openFreeMapLibertyURL == liberty)
    }

    @Test func cycleMapLoadsTheBundledCycleStyle() {
        #expect(MapStyleOption.cycleMap.mapLibreStyleSource == .bundled(resourceName: "WheelRoutesCycle"))
        #expect(MapStyleOption.cycleStyleResourceName == "WheelRoutesCycle")
    }

    @Test func cyclOSMIsAGeneratedRasterDocumentWithThreeSubdomains() throws {
        let document = try generatedDocument(.cyclOSM)
        let source = try #require(document.sources["raster-tiles"])
        #expect(source.tiles == Self.cyclOSMTiles)
        #expect(source.attribution.contains("OpenStreetMap"))
    }

    @Test func remoteSourceResolvesToItsOwnURL() throws {
        let url = URL(string: "https://example.org/style.json")!
        #expect(try MapLibreStyleSource.remote(url).resolveURL(temporaryFileName: "unused") == url)
    }

    @Test func bundledSourceResolvesToAnExistingFileURL() throws {
        let url = try MapLibreStyleSource.bundled(resourceName: "WheelRoutesCycle")
            .resolveURL(temporaryFileName: "unused")
        #expect(url.isFileURL)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func missingBundledSourceThrows() {
        #expect(throws: MapLibreStyleSource.Error.missingBundledStyle("NoSuchStyle")) {
            try MapLibreStyleSource.bundled(resourceName: "NoSuchStyle").resolveURL(temporaryFileName: "unused")
        }
    }

    @Test func generatedSourceWritesValidJSONToDisk() throws {
        let source = try #require(MapStyleOption.cyclOSM.mapLibreStyleSource)
        let url = try source.resolveURL(temporaryFileName: "test-cyclosm-style")
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try Data(contentsOf: url)
        let roundTripped = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(roundTripped?["version"] as? Int == 8)
        #expect((roundTripped?["sources"] as? [String: Any])?["raster-tiles"] != nil)
    }

    @Test func persistedRawValuesStillResolveToAStyle() throws {
        for raw in ["osmStandard", "cycleMap", "cyclOSM"] {
            let option = try #require(MapStyleOption(rawValue: raw))
            #expect(option.mapLibreStyleSource != nil, "\(raw) has no MapLibre style")
        }
    }

    @Test func everyNavigationStyleResolvesToAURL() throws {
        for option in MapStyleOption.allCases {
            let source = try #require(option.navigationStyle.mapLibreStyleSource)
            let url = try source.resolveURL(temporaryFileName: "nav-test-\(option.rawValue)")
            #expect(url.isFileURL ? FileManager.default.fileExists(atPath: url.path) : url.scheme == "https")
        }
    }

    @Test func noStyleSourceReferencesThunderforest() throws {
        for option in MapStyleOption.allCases {
            let strings: [String]
            switch option.mapLibreStyleSource {
            case .remote(let url): strings = [url.absoluteString]
            case .bundled(let name): strings = [name]
            case .generated(let document): strings = document.sources.values.flatMap(\.tiles)
            case nil: strings = []
            }
            for string in strings.map({ $0.lowercased() }) {
                #expect(!string.contains("thunderforest"), "\(option): \(string)")
                #expect(!string.contains("apikey"), "\(option): \(string)")
            }
        }
    }

    @Test func allCasesHaveDisplayNameAndDistinctThumbnailSymbol() {
        var seenSymbols = Set<String>()
        for option in MapStyleOption.allCases {
            #expect(!option.displayName.isEmpty)
            #expect(!option.thumbnailSymbolName.isEmpty)
            seenSymbols.insert(option.thumbnailSymbolName)
        }
        #expect(seenSymbols.count == MapStyleOption.allCases.count)
    }

    @Test func osmStylesNavigateInTheirOwnStyle() {
        for option in [MapStyleOption.osmStandard, .cyclOSM, .cycleMap] {
            #expect(option.navigationStyle == option)
        }
    }

    @Test func appleStylesNavigateInCyclOSM() {
        for option in [MapStyleOption.appleStandard, .appleHybrid, .appleSatellite] {
            #expect(option.navigationStyle == .cyclOSM)
        }
    }
}
