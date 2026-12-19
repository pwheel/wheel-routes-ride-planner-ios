import SwiftUI
import UIKit

/// The colour each route plan is drawn in, on both map engines and in the legend and summary card:
/// quietest green, balanced yellow, fastest red.
extension RoutePlan {
    /// SwiftUI colour, for the Apple `Map`, the legend and the summary card.
    var mapColor: Color {
        switch self {
        case .quietest: return .green
        case .balanced: return .yellow
        case .fastest: return .red
        }
    }

    /// UIKit colour, for MapLibre's style layers.
    var mapUIColor: UIColor {
        switch self {
        case .quietest: return .systemGreen
        case .balanced: return .systemYellow
        case .fastest: return .systemRed
        }
    }
}
