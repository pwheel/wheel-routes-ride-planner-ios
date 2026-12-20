//
//  HomePanel.swift
//  Wheel Routes
//

import SwiftUI

/// What the rider tapped on the home panel. `MapView` acts on it.
enum HomeAction {
    case whereTo
    /// The Home or Work button: plan to it when set, otherwise choose it.
    case label(SavedLocation.Label)
    case changeLabel(SavedLocation.Label)
    case removeLabel(SavedLocation.Label)
    case places
    case recent(RecentTrip)
    case seeAllRecents
    case favourite(SavedRoute)
    case seeAllFavourites
}

/// The card over the map when no trip is planned: Where to?, the Home/Work/Places shortcuts, and
/// the newest recent and favourite trips. Its host makes it scroll when it doesn't fit.
struct HomePanel: View {
    let recents: RecentTripsViewModel
    let favourites: SavedRoutesViewModel
    let places: SavedLocationsViewModel
    let onAction: (HomeAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            whereToButton
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { shortcutButtons(stacked: false) }
                VStack(alignment: .leading, spacing: 8) { shortcutButtons(stacked: true) }
            }
            recentSection
            favouriteSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var whereToButton: some View {
        Button { onAction(.whereTo) } label: {
            HStack {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                Text("Where to?")
                Spacer(minLength: 0)
            }
            .font(.title3)
            .foregroundStyle(.secondary)
            .padding(12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Side by side: equal-width buttons with the icon above the title. Stacked (large text):
    /// full-width rows with the icon beside the title.
    @ViewBuilder private func shortcutButtons(stacked: Bool) -> some View {
        labelButton(.home, stacked: stacked)
        labelButton(.work, stacked: stacked)
        Button { onAction(.places) } label: {
            shortcutLabel("Places", systemImage: "star.fill", stacked: stacked)
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder private func shortcutLabel(_ title: String, systemImage: String, stacked: Bool) -> some View {
        if stacked {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 4) {
                Image(systemName: systemImage).accessibilityHidden(true)
                Text(title).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func labelButton(_ label: SavedLocation.Label, stacked: Bool) -> some View {
        let isSet = places.location(labelled: label) != nil
        return Button { onAction(.label(label)) } label: {
            shortcutLabel(isSet ? label.displayName : "Set \(label.displayName.lowercased())",
                          systemImage: label.systemImage, stacked: stacked)
        }
        .buttonStyle(.bordered)
        .contextMenu {
            if isSet {
                Button("Change", systemImage: "pencil") { onAction(.changeLabel(label)) }
                Button("Remove", systemImage: "trash", role: .destructive) { onAction(.removeLabel(label)) }
            }
        }
        .accessibilityHint(isSet ? "Plans a trip there. More actions available." : "Choose a place")
        .accessibilityActions {
            if isSet {
                Button("Change \(label.displayName.lowercased())") { onAction(.changeLabel(label)) }
                Button("Remove \(label.displayName.lowercased())") { onAction(.removeLabel(label)) }
            }
        }
    }

    private var recentSection: some View {
        // "See all" whenever there are any: the full list is where trips are deleted one by one.
        section("Recent trips", showsSeeAll: !recents.trips.isEmpty,
                seeAll: .seeAllRecents) {
            if recents.homeTrips.isEmpty {
                emptyLine("Trips you plan will appear here")
            }
            ForEach(recents.homeTrips) { trip in
                row(trip.title, systemImage: "clock.arrow.circlepath") { onAction(.recent(trip)) }
            }
        }
    }

    private var favouriteSection: some View {
        // "See all" whenever there are any: the full list is where favourites are renamed and deleted.
        section("Favourite trips", showsSeeAll: !favourites.routes.isEmpty,
                seeAll: .seeAllFavourites) {
            if favourites.homeRoutes.isEmpty {
                emptyLine("Tap ♥ on a route to keep it here")
            }
            ForEach(favourites.homeRoutes) { route in
                row(route.name, systemImage: "heart.fill") { onAction(.favourite(route)) }
            }
        }
    }

    private func section<Content: View>(
        _ title: String, showsSeeAll: Bool, seeAll: HomeAction,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if showsSeeAll {
                    Button("See all") { onAction(seeAll) }
                        .font(.footnote)
                        .accessibilityLabel("See all \(title.lowercased())")
                }
            }
            content()
        }
    }

    private func row(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(title)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.vertical, 8)
    }
}
