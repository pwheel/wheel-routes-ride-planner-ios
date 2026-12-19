//
//  TripNaming.swift
//  Wheel Routes
//

enum TripNaming {
    /// "To Cafe" when the trip started from the user's current location, otherwise "Start → Cafe".
    static func title(startName: String?, endName: String) -> String {
        guard let startName else { return "To \(endName)" }
        return "\(startName) → \(endName)"
    }
}
