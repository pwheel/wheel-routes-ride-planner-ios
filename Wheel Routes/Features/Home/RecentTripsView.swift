//
//  RecentTripsView.swift
//  Wheel Routes
//

import SwiftUI

/// The full list of recent trips ("See all" on the home panel), with swipe to delete.
struct RecentTripsView: View {
    let recents: RecentTripsViewModel
    let onSelect: (RecentTrip) -> Void

    init(recents: RecentTripsViewModel, onSelect: @escaping (RecentTrip) -> Void) {
        self.recents = recents
        self.onSelect = onSelect
    }

    var body: some View {
        List {
            ForEach(recents.trips) { trip in
                Button { onSelect(trip) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trip.title)
                        Text("planned \(trip.plannedAt.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
                .foregroundStyle(.primary)
            }
            .onDelete(perform: recents.delete(at:))
        }
        .overlay {
            if recents.trips.isEmpty {
                ContentUnavailableView("No Recent Trips", systemImage: "clock",
                                       description: Text("Trips you plan will appear here"))
            }
        }
        .navigationTitle("Recent Trips")
    }
}
