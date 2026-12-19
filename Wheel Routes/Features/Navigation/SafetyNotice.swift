//
//  SafetyNotice.swift
//  Wheel Routes
//

import Foundation

/// The safety notice shown once before the first navigation session, and always available in
/// Settings (release step A5). CycleStreets' API policy asks apps to tell riders they follow
/// routes at their own risk. This is the only copy of the wording.
nonisolated enum SafetyNotice {
    static let title = "Ride safely"
    static let message = "Routes are suggestions, and you follow them at your own risk. Always obey traffic signs and signals, and judge road and path conditions for yourself. Don't handle your phone while riding."
}

/// Whether the rider has accepted `SafetyNotice`, stored in `UserDefaults`. A missing value
/// (a new install, or an upgrade from a build without the notice) means not accepted.
nonisolated struct SafetyNoticeAcceptance {
    static let defaultsKey = "safetyNoticeAccepted"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isAccepted: Bool { defaults.bool(forKey: Self.defaultsKey) }

    func accept() {
        defaults.set(true, forKey: Self.defaultsKey)
    }
}
