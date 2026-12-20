import SwiftUI

/// The Places list: saved places, Home and Work marked with a house or briefcase. Tapping one
/// reports it through `onSelect`; swipe to delete or rename. The + button pushes the host's
/// add-place screen (`addPlace`), which calls its `done` argument to come back here.
struct SavedLocationsView<AddPlace: View>: View {
    let places: SavedLocationsViewModel
    let onSelect: (SavedLocation) -> Void
    let addPlace: (_ done: @escaping () -> Void) -> AddPlace
    @State private var renaming: SavedLocation?
    @State private var newName = ""
    @State private var isAddingPlace = false

    init(places: SavedLocationsViewModel, onSelect: @escaping (SavedLocation) -> Void,
         @ViewBuilder addPlace: @escaping (_ done: @escaping () -> Void) -> AddPlace) {
        self.places = places
        self.onSelect = onSelect
        self.addPlace = addPlace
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
                                       description: Text("Add a place with the + button, or set Home or Work."))
            }
        }
        .navigationTitle("Places")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { isAddingPlace = true } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add place")
            }
        }
        .navigationDestination(isPresented: $isAddingPlace) {
            addPlace { isAddingPlace = false }
        }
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
