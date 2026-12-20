//
//  PlaceSearchView.swift
//  Wheel Routes
//

import SwiftUI

/// What a `PlaceSearchView` is choosing.
enum PlaceSearchMode: Hashable {
    case destination, start
    case setLabel(SavedLocation.Label)
    /// Adding a place from the Places screen: the pick is saved to Places.
    case addPlace

    /// What shows before you type.
    enum BeforeTyping: Equatable {
        /// Recent and Places tabs.
        case recentAndPlaces
        /// Saved places only: setting Home or Work.
        case placesOnly
        /// Recent destinations only: adding a place, where saved places would already be saved.
        case recentOnly
    }

    var title: String {
        switch self {
        case .destination: "Where to?"
        case .start: "Choose start"
        case .setLabel(.home): "Set home"
        case .setLabel(.work): "Set work"
        case .addPlace: "Add place"
        }
    }

    var beforeTyping: BeforeTyping {
        switch self {
        case .destination, .start: .recentAndPlaces
        case .setLabel: .placesOnly
        case .addPlace: .recentOnly
        }
    }

    /// Whether "Current location" is offered as a pick.
    var offersCurrentLocation: Bool { self == .start }

    /// Whether search results carry a bookmark button to save them to Places. Not when adding a
    /// place, where tapping a result saves it.
    var offersSaveButton: Bool { self != .addPlace }
}

/// A `PlaceSearchView` pick. `.currentLocation` is only offered in `.start` mode.
enum PlaceChoice {
    case currentLocation
    case place(Place)
}

/// The choose-destination, choose-start, set-home/work and add-place screen. Before you type it
/// shows what `PlaceSearchMode.beforeTyping` says (the Recent and Places tabs, Places only, or
/// Recent only); once you type, Photon results replace them. Reports the pick through `onChoose` and leaves acting on it to the caller.
struct PlaceSearchView: View {
    let mode: PlaceSearchMode
    let vm: MapViewModel
    let places: SavedLocationsViewModel
    let recents: RecentTripsViewModel
    let onChoose: (PlaceChoice) -> Void

    private enum Tab: Hashable { case recent, places }

    @State private var query = ""
    @State private var tab: Tab = .recent
    @State private var isPresentingLocationSaved = false
    @FocusState private var isFieldFocused: Bool

    init(mode: PlaceSearchMode, vm: MapViewModel, places: SavedLocationsViewModel,
         recents: RecentTripsViewModel, onChoose: @escaping (PlaceChoice) -> Void) {
        self.mode = mode
        self.vm = vm
        self.places = places
        self.recents = recents
        self.onChoose = onChoose
    }


    var body: some View {
        List {
            if query.isEmpty {
                if mode.offersCurrentLocation {
                    Button { onChoose(.currentLocation) } label: {
                        Label("Current location", systemImage: "location.fill")
                    }
                }
                switch mode.beforeTyping {
                case .recentAndPlaces:
                    if tab == .recent { recentRows } else { placeRows }
                case .placesOnly:
                    placeRows
                case .recentOnly:
                    recentRows
                }
            } else {
                resultRows
            }
        }
        .listStyle(.plain)
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .navigationTitle(mode.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            vm.searchResults = []
            isFieldFocused = true
        }
        // Cancels any debounced search still pending, so it can't refill the results later.
        .onDisappear { vm.searchTextChanged("") }
        .alert("Location Saved", isPresented: $isPresentingLocationSaved) {
            Button("OK", role: .cancel) {}
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search for a place", text: $query)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .focused($isFieldFocused)
                    .onSubmit { Task { await vm.search(query: query) } }
                    .onChange(of: query) { _, newValue in vm.searchTextChanged(newValue) }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(10)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))

            if query.isEmpty && mode.beforeTyping == .recentAndPlaces {
                Picker("Show", selection: $tab) {
                    Text("Recent").tag(Tab.recent)
                    Text("Places").tag(Tab.places)
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder private var recentRows: some View {
        let destinations = recents.recentDestinations
        if destinations.isEmpty {
            Text("Places you plan trips to will appear here").foregroundStyle(.secondary)
        }
        ForEach(Array(destinations.enumerated()), id: \.offset) { _, destination in
            Button { onChoose(.place(destination.place)) } label: {
                Label(destination.name, systemImage: "clock.arrow.circlepath")
            }
        }
    }

    @ViewBuilder private var placeRows: some View {
        let others = places.locations.filter { $0.label == nil }
        if let home = places.home { placeRow(home) }
        if let work = places.work { placeRow(work) }
        ForEach(others) { placeRow($0) }
        if places.locations.isEmpty {
            Text("Places you save will appear here").foregroundStyle(.secondary)
        }
    }

    private func placeRow(_ location: SavedLocation) -> some View {
        Button { onChoose(.place(location.place)) } label: {
            Label {
                if let label = location.label {
                    VStack(alignment: .leading) {
                        Text(label.displayName)
                        Text(location.name).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text(location.name)
                }
            } icon: {
                Image(systemName: location.label?.systemImage ?? "mappin.circle.fill")
            }
        }
    }

    private var resultRows: some View {
        ForEach(vm.searchResults) { place in
            HStack {
                Button { onChoose(.place(place)) } label: {
                    VStack(alignment: .leading) {
                        Text(place.name)
                        if let near = place.near {
                            Text(near).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if mode.offersSaveButton {
                    Button {
                        places.save(name: place.name, coordinate: place.coordinate)
                        isPresentingLocationSaved = true
                    } label: {
                        Image(systemName: "bookmark")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Save \(place.name) to Places")
                }
            }
        }
    }
}

extension SavedLocation.Label {
    /// House for home, briefcase for work.
    var systemImage: String {
        switch self {
        case .home: "house.fill"
        case .work: "briefcase.fill"
        }
    }

    var displayName: String {
        switch self {
        case .home: "Home"
        case .work: "Work"
        }
    }
}
