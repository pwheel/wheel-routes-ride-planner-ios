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
        for option in [MapStyleOption.osmStandard, .cyclOSM] {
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

    /// "Cycle Map" was removed (UAT finding 1): OpenFreeMap's tiles carry too little cycling
    /// data for it to differ visibly from OSM Standard. A saved "cycleMap" choice must no longer
    /// decode, so `MapView` falls back to `MapStyleOption.defaultOption`.
    @Test func cycleMapIsNoLongerOffered() {
        #expect(MapStyleOption(rawValue: "cycleMap") == nil)
        #expect(MapStyleOption.allCases.filter { !$0.isApple } == [.osmStandard, .cyclOSM])
    }

    @Test func cyclOSMIsAGeneratedRasterDocumentWithThreeSubdomains() throws {
        let document = try generatedDocument(.cyclOSM)
        let source = try #require(document.sources["raster-tiles"])
        #expect(source.tiles == Self.cyclOSMTiles)
        #expect(source.attribution.contains("OpenStreetMap"))
    }

    /// MapLibre's attribution sheet shows one row per link, and truncated the old single plain
    /// string mid-text. Each credit must be its own link so all three are readable and tappable.
    @Test func cyclOSMAttributionLinksEachCredit() throws {
        let source = try #require(try generatedDocument(.cyclOSM).sources["raster-tiles"])
        for credit in MapStyleOption.cyclOSM.credits {
            #expect(source.attribution.contains("<a href=\"\(credit.url.absoluteString)\">© \(credit.name)</a>"), "\(credit.name)")
        }
    }

    @Test func remoteSourceResolvesToItsOwnURL() throws {
        let url = URL(string: "https://example.org/style.json")!
        #expect(try MapLibreStyleSource.remote(url).resolveURL(temporaryFileName: "unused") == url)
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
        for raw in ["osmStandard", "cyclOSM"] {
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
        for option in [MapStyleOption.osmStandard, .cyclOSM] {
            #expect(option.navigationStyle == option)
        }
    }

    @Test func appleStylesNavigateInCyclOSM() {
        for option in [MapStyleOption.appleStandard, .appleHybrid, .appleSatellite] {
            #expect(option.navigationStyle == .cyclOSM)
        }
    }

    // MARK: - Credits (release step A5)

    @Test func osmStandardCreditsOpenFreeMapOpenMapTilesAndOSM() {
        #expect(MapStyleOption.osmStandard.credits == [.openFreeMap, .openMapTiles, .openStreetMap])
    }

    @Test func cyclOSMCreditsCyclOSMOSMFranceAndOSM() {
        #expect(MapStyleOption.cyclOSM.credits == [.cyclOSM, .openStreetMapFrance, .openStreetMap])
    }

    /// Navigation from an Apple style renders CyclOSM, so it must credit CyclOSM's providers.
    @Test func everyNavigationStyleHasCredits() {
        for option in MapStyleOption.allCases {
            #expect(option.navigationStyle.credits.contains(.openStreetMap), "\(option)")
        }
    }
}
