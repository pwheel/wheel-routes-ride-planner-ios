//
//  SavedRoute.swift
//  Wheel Routes
//

import Foundation

struct SavedRoute: Codable, Identifiable, Equatable {
    let id: UUID
    let journeyID: Int
    var name: String
    let plan: RoutePlan
    let distanceMetres: Int
    let timeSeconds: Int
    let savedAt: Date
    var startName: String?
    var endName: String?

    init(id: UUID = UUID(), journeyID: Int, name: String, plan: RoutePlan,
         distanceMetres: Int, timeSeconds: Int, savedAt: Date,
         startName: String? = nil, endName: String? = nil) {
        self.id = id
        self.journeyID = journeyID
        self.name = name
        self.plan = plan
        self.distanceMetres = distanceMetres
        self.timeSeconds = timeSeconds
        self.savedAt = savedAt
        self.startName = startName
        self.endName = endName
    }
}

extension Journey {
    func asSavedRoute(name: String? = nil, startName: String? = nil,
                      endName: String? = nil) -> SavedRoute {
        SavedRoute(journeyID: number, name: name ?? "Route \(number)",
                   plan: plan, distanceMetres: lengthMetres,
                   timeSeconds: timeSeconds, savedAt: Date(),
                   startName: startName, endName: endName)
    }
}
