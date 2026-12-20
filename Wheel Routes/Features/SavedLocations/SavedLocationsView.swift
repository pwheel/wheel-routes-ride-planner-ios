import SwiftUI

/// The Places list: saved places, Home and Work marked with a house or briefcase. Tapping one
/// reports it through `onSelect`; swipe to delete or rename.
struct SavedLocationsView: View {
    let places: SavedLocationsViewModel
    let onSelect: (SavedLocation) -> Void
    @State private var renaming: SavedLocation?
    @State private var newName = ""

    init(places: SavedLocationsViewModel, onSelect: @escaping (SavedLocation) -> Void) {
        self.places = places
        self.onSelect = onSelect
    }

    var body: some View {
        List {
            ForEach(places.locations) { location in
                Button {
                    onSelect(location)
                } label: {
                    HStack {
                        Image(systemName: location.label?.systemImage ?? "mappin.circle.fill")
                            .foregroundStyle(location.label == nil ? Color.red : Color.accentColor)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading) {
                            Text(location.name).font(.body)
                            if let label = location.label {
                                Text(label.displayName).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .foregroundStyle(.primary)
                .swipeActions {
                    Button("Delete", role: .destructive) { places.delete(location) }
                    Button("Rename") {
                        newName = location.name
                        renaming = location
                    }
                    .tint(.blue)
                }
            }
        }
        .overlay {
            if places.locations.isEmpty {
                ContentUnavailableView("No Places", systemImage: "mappin",
                                       description: Text("Save a place with the bookmark button in search, or set Home or Work."))
            }
        }
        .navigationTitle("Places")
        .onAppear { places.load() }
        .alert("Rename Place", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        ), presenting: renaming) { location in
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { places.rename(location, to: newName) }
        }
    }
}
