import SwiftUI

/// The full list of favourite trips ("See all" on the home panel), with swipe to delete and rename.
struct SavedRoutesView: View {
    let favourites: SavedRoutesViewModel
    let onSelect: (SavedRoute) -> Void
    @AppStorage("useMetric") private var useMetric = true
    @State private var renaming: SavedRoute?
    @State private var newName = ""

    init(favourites: SavedRoutesViewModel, onSelect: @escaping (SavedRoute) -> Void) {
        self.favourites = favourites
        self.onSelect = onSelect
    }

    var body: some View {
        List {
            ForEach(favourites.routes) { route in
                Button {
                    onSelect(route)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(route.name).font(.headline)
                        HStack {
                            Text(route.plan.displayName)
                            Spacer()
                            let j = Journey(number: route.journeyID, plan: route.plan,
                                            lengthMetres: route.distanceMetres,
                                            timeSeconds: route.timeSeconds, segments: [])
                            Text(j.formattedDistance(metric: useMetric))
                            Text("·")
                            Text(j.formattedDuration())
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .foregroundStyle(.primary)
                .swipeActions {
                    Button("Delete", role: .destructive) { favourites.delete(route) }
                    Button("Rename") {
                        newName = route.name
                        renaming = route
                    }
                    .tint(.blue)
                }
            }
        }
        .overlay {
            if favourites.routes.isEmpty {
                ContentUnavailableView("No Favourite Trips", systemImage: "heart",
                                       description: Text("Tap ♥ on a route to keep it here"))
            }
        }
        .navigationTitle("Favourite Trips")
        .onAppear { favourites.load() }
        .alert("Rename Trip", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        ), presenting: renaming) { route in
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { favourites.rename(route, to: newName) }
        }
    }
}
