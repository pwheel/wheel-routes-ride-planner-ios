//
//  RecentTripStore.swift
//  Wheel Routes
//

import Foundation

final class RecentTripStore {
    private let fileURL: URL

    init(directory: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.fileURL = directory.appendingPathComponent("recent_trips.json")
    }

    func loadAll() throws -> [RecentTrip] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([RecentTrip].self, from: data)
    }

    func saveAll(_ trips: [RecentTrip]) throws {
        try JSONEncoder().encode(trips).write(to: fileURL, options: .atomic)
    }
}
