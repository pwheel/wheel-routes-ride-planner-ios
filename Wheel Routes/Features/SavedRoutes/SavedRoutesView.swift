import SwiftUI

/// Interim list of favourites; rewritten in a later Stage B task.
struct SavedRoutesView: View {
    let favourites: SavedRoutesViewModel
    @AppStorage("useMetric") private var useMetric = true
    let onSelect: (SavedRoute) -> Void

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
            }
            .onDelete(perform: favourites.delete(at:))
        }
        .navigationTitle("Saved Routes")
        .toolbar { EditButton() }
        .onAppear { favourites.load() }
    }
}
