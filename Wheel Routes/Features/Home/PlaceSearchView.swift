//
//  PlaceSearchView.swift
//  Wheel Routes
//

import SwiftUI

/// What a `PlaceSearchView` is choosing.
enum PlaceSearchMode: Hashable {
    case destination, start
    case setLabel(SavedLocation.Label)
}

/// A `PlaceSearchView` pick. `.currentLocation` is only offered in `.start` mode.
enum PlaceChoice {
    case currentLocation
    case place(Place)
}

/// The choose-destination, choose-start and set-home/work screen. Before you type it shows the
/// Recent and Places tabs (Places only, in `.setLabel` mode); once you type, Photon results
/// replace them. Reports the pick through `onChoose` and leaves acting on it to the caller.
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

    private var showsRecentTab: Bool {
        if case .setLabel = mode { return false }
        return true
    }

    private var title: String {
        switch mode {
        case .destination: "Where to?"
        case .start: "Choose start"
        case .setLabel(.home): "Set home"
        case .setLabel(.work): "Set work"
        }
    }

    var body: some View {
        List {
            if query.isEmpty {
                if mode == .start {
                    Button { onChoose(.currentLocation) } label: {
                        Label("Current location", systemImage: "location.fill")
                    }
                }
                if showsRecentTab && tab == .recent {
                    recentRows
                } else {
                    placeRows
                }
            } else {
                resultRows
            }
        }
        .listStyle(.plain)
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .navigationTitle(title)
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

            if query.isEmpty && showsRecentTab {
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
