import Foundation
import MapKit
import SwiftUI

enum MapStyleGroup {
    case apple
    case openStreetMap
}

/// A map provider credited in the navigation screen's attribution menu and in Settings.
nonisolated struct MapCredit: Equatable, Identifiable {
    let name: String
    let url: URL
    var id: String { name }

    static let openFreeMap = MapCredit(name: "OpenFreeMap", url: URL(string: "https://openfreemap.org")!)
    static let openMapTiles = MapCredit(name: "OpenMapTiles", url: URL(string: "https://openmaptiles.org")!)
    static let openStreetMap = MapCredit(name: "OpenStreetMap contributors", url: URL(string: "https://www.openstreetmap.org/copyright")!)
    static let cyclOSM = MapCredit(name: "CyclOSM", url: URL(string: "https://www.cyclosm.org")!)
    static let openStreetMapFrance = MapCredit(name: "OpenStreetMap France", url: URL(string: "https://www.openstreetmap.fr")!)
}

enum MapStyleOption: String, CaseIterable, Identifiable {
    case appleStandard
    case appleHybrid
    case appleSatellite
    case osmStandard
    case cyclOSM

    static let defaultOption: MapStyleOption = .cyclOSM

    var id: String { rawValue }

    var group: MapStyleGroup {
        switch self {
        case .appleStandard, .appleHybrid, .appleSatellite: return .apple
        case .osmStandard, .cyclOSM: return .openStreetMap
        }
    }

    var isApple: Bool { group == .apple }

    /// The style turn-by-turn navigation renders with. Ferrostar's UI only runs on MapLibre, so
    /// OSM styles navigate as themselves and Apple styles fall back to CyclOSM. The persisted
    /// `mapStyle` choice is never changed.
    var navigationStyle: MapStyleOption { isApple ? .cyclOSM : self }

    /// Who to credit while this style is on screen. On the Map screen MapLibre's own attribution
    /// button shows the style's attribution; Ferrostar's navigation map hides that button, so
    /// `NavigationScreen` lists these instead. OSM Standard's full credit is "OpenFreeMap ©
    /// OpenMapTiles, Data from OpenStreetMap". Apple styles credit nothing here: MapKit shows its
    /// own legal link.
    var credits: [MapCredit] {
        switch self {
        case .appleStandard, .appleHybrid, .appleSatellite: return []
        case .osmStandard: return [.openFreeMap, .openMapTiles, .openStreetMap]
        case .cyclOSM: return [.cyclOSM, .openStreetMapFrance, .openStreetMap]
        }
    }

    var displayName: String {
        switch self {
        case .appleStandard: return "Apple Standard"
        case .appleHybrid: return "Apple Hybrid"
        case .appleSatellite: return "Apple Satellite"
        case .osmStandard: return "OSM Standard"
        case .cyclOSM: return "CyclOSM"
        }
    }

    /// Apple's native `MapStyle` for the 3 Apple-provider cases; `nil` for OSM cases.
    var appleMapStyle: MapStyle? {
        switch self {
        case .appleStandard: return .standard
        case .appleHybrid: return .hybrid
        case .appleSatellite: return .imagery
        case .osmStandard, .cyclOSM: return nil
        }
    }

    /// OpenFreeMap's hosted Liberty vector style, used unchanged for "OSM Standard".
    static let openFreeMapLibertyURL = URL(string: "https://tiles.openfreemap.org/styles/liberty")!

    /// Where MapLibre gets this style from; `nil` for the 3 Apple cases. Vector styles take their
    /// attribution from OpenFreeMap's TileJSON, so only the generated CyclOSM raster style sets one.
    var mapLibreStyleSource: MapLibreStyleSource? {
        switch self {
        case .osmStandard:
            return .remote(Self.openFreeMapLibertyURL)
        case .cyclOSM:
            let source = MapLibreStyleDocument.Source(
                tiles: [
                    "https://a.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png",
                    "https://b.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png",
                    "https://c.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png",
                ],
                // One link per credit: MapLibre's attribution sheet gives each link its own
                // tappable row, where a single plain string was cut off mid-text.
                attribution: credits
                    .map { "<a href=\"\($0.url.absoluteString)\">© \($0.name)</a>" }
                    .joined(separator: " ")
            )
            let layer = MapLibreStyleDocument.Layer(id: "raster-tiles", source: "raster-tiles")
            return .generated(MapLibreStyleDocument(name: displayName, sources: ["raster-tiles": source], layers: [layer]))
        case .appleStandard, .appleHybrid, .appleSatellite:
            return nil
        }
    }

    /// A small swatch color for `MapStyleThumbnail`, distinct per style.
    var thumbnailColor: Color {
        switch self {
        case .appleStandard: return .blue
        case .appleHybrid: return .indigo
        case .appleSatellite: return .brown
        case .osmStandard: return .green
        case .cyclOSM: return .orange
        }
    }

    /// An SF Symbol name for `MapStyleThumbnail`, distinct per style.
    var thumbnailSymbolName: String {
        switch self {
        case .appleStandard: return "map"
        case .appleHybrid: return "globe.americas.fill"
        case .appleSatellite: return "camera.fill"
        case .osmStandard: return "map.fill"
        case .cyclOSM: return "bicycle"
        }
    }

}

/// Where a MapLibre style comes from: a hosted style URL, or a small style document generated in
/// code (written to a temp file, since MapLibre loads by URL).
enum MapLibreStyleSource: Equatable {
    case remote(URL)
    case generated(MapLibreStyleDocument)

    /// The URL to hand MapLibre: `.remote` as-is, `.generated` written to
    /// `<tmp>/<temporaryFileName>.json`.
    func resolveURL(temporaryFileName: String) throws -> URL {
        switch self {
        case .remote(let url):
            return url
        case .generated(let document):
            return try document.writeToTemporaryFile(named: temporaryFileName)
        }
    }
}

/// A minimal MapLibre style-spec (version 8) document describing a single raster tile layer.
struct MapLibreStyleDocument: Encodable, Equatable {
    struct Source: Encodable, Equatable {
        var type = "raster"
        var tiles: [String]
        var tileSize = 256
        var attribution: String
    }

    struct Layer: Encodable, Equatable {
        var id: String
        var type = "raster"
        var source: String
    }

    var version = 8
    var name: String
    var sources: [String: Source]
    var layers: [Layer]

    /// Writes this document to `<tmp>/<name>.json` (overwriting any existing file with that
    /// name) and returns its file URL, for use as `MapLibreSwiftUI.MapView`'s `styleURL`.
    func writeToTemporaryFile(named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).json")
        let data = try JSONEncoder().encode(self)
        try data.write(to: url, options: .atomic)
        return url
    }
}
