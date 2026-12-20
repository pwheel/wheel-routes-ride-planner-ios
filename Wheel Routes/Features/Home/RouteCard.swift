//
//  RouteCard.swift
//  Wheel Routes
//

import SwiftUI

/// The card over the map once a trip is planned: the Start and End rows, the plan legend, the
/// route summary with its elevation scrubber, the favourite heart and Start navigation.
struct RouteCard: View {
    @Bindable var vm: MapViewModel
    let favourites: SavedRoutesViewModel
    let onChooseStart: () -> Void
    let onChooseDestination: () -> Void
    let onStartNavigation: () -> Void

    @State private var isPresentingAddFavourite = false
    @State private var favouriteName = ""
    @State private var favouriteToRemove: SavedRoute?

    /// The start name a favourite stores: none when the trip starts from the current location.
    private var favouriteStartName: String? {
        vm.startIsCurrentLocation ? nil : vm.fromPlace?.name
    }

    private var defaultFavouriteName: String {
        SavedRoutesViewModel.defaultName(startName: favouriteStartName, endName: vm.toPlace?.name ?? "End")
    }

    var body: some View {
        VStack(spacing: 12) {
            waypointRows
            if !vm.routeOptions.isEmpty {
                ViewThatFits(in: .horizontal) {
                    legendRow
                    ScrollView(.horizontal, showsIndicators: false) { legendRow }
                }
            }
            if let journey = vm.currentJourney {
                RouteSummaryView(journey: journey, tint: journey.plan.mapColor, scrubDistance: $vm.scrubDistance)
                actionRow(journey)
            }
        }
        .alert("Add to Favourites", isPresented: $isPresentingAddFavourite) {
            TextField("Name", text: $favouriteName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { addFavourite() }
        } message: {
            Text("Leave the name as it is to use the default.")
        }
        .confirmationDialog(
            "Remove from favourites?",
            isPresented: Binding(get: { favouriteToRemove != nil }, set: { if !$0 { favouriteToRemove = nil } }),
            titleVisibility: .visible,
            presenting: favouriteToRemove
        ) { route in
            Button("Remove from favourites", role: .destructive) { favourites.delete(route) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var waypointRows: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                waypointButton(caption: "Start", title: vm.startRowTitle, systemImage: "circle.fill",
                               tint: .green, hint: "Choose a different start", action: onChooseStart)
                if !vm.startIsCurrentLocation && !vm.needsStartChoice {
                    Button {
                        Task { await vm.changeStart(to: nil) }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start from current location")
                }
            }
            Divider().padding(.leading, 36)
            waypointButton(caption: "End", title: vm.toPlace?.name ?? "", systemImage: "mappin.circle.fill",
                           tint: .red, hint: "Choose a different destination", action: onChooseDestination)
        }
        .padding(.horizontal, 12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private func waypointButton(caption: String, title: String, systemImage: String, tint: Color,
                                hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(caption).font(.caption).foregroundStyle(.secondary)
                    Text(title).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption), \(title)")
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
    }

    /// Moved unchanged from the old top overlay: failed plans are greyed out and disabled.
    private var legendRow: some View {
        HStack(spacing: 12) {
            ForEach(vm.routeOptions) { option in
                Button {
                    vm.selectedPlan = option.plan
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(option.plan.mapColor)
                            .frame(width: 10, height: 10)
                        Text(option.plan.displayName)
                        if option.failed {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        option.plan == vm.selectedPlan ? Color.secondary.opacity(0.2) : Color.clear,
                        in: Capsule()
                    )
                }
                .disabled(option.failed)
                .opacity(option.failed ? 0.5 : 1)
            }
        }
        .padding(8)
        .background(.regularMaterial, in: Capsule())
    }

    private func actionRow(_ journey: Journey) -> some View {
        let favourite = favourites.favourite(matching: journey)
        return HStack(spacing: 16) {
            Button {
                if let favourite {
                    favouriteToRemove = favourite
                } else {
                    favouriteName = defaultFavouriteName
                    isPresentingAddFavourite = true
                }
            } label: {
                Image(systemName: favourite == nil ? "heart" : "heart.fill")
                    .font(.title2)
                    .foregroundStyle(.pink)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(favourite == nil ? "Add to favourites" : "Remove from favourites")

            Button(action: onStartNavigation) {
                Label("Start", systemImage: "figure.outdoor.cycle")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityLabel("Start turn-by-turn navigation")
        }
    }

    private func addFavourite() {
        guard let journey = vm.currentJourney else { return }
        let trimmed = favouriteName.trimmingCharacters(in: .whitespacesAndNewlines)
        favourites.save(journey: journey, name: trimmed.isEmpty ? defaultFavouriteName : trimmed,
                        startName: favouriteStartName, endName: vm.toPlace?.name)
    }
}
