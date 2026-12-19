//
//  NavigationScreen.swift
//  Wheel Routes
//

import MapKit
import SwiftUI
import FerrostarCore
import FerrostarCoreFFI
import FerrostarMapLibreUI
import FerrostarSwiftUI
import MapLibreSwiftUI

/// One navigation session as presented by `MapView`: the view model, created once when the
/// rider taps Start (not on every `MapView` re-render), and the MapLibre style it renders with.
struct ActiveNavigation: Identifiable {
    let id = UUID()
    let viewModel: NavigationViewModel
    let styleURL: URL
    /// The map providers to credit, from the style's `MapStyleOption.credits`.
    let credits: [MapCredit]
}

/// Full-screen turn-by-turn guidance using Ferrostar's bundled UI. It always renders with
/// MapLibre, since Ferrostar doesn't support Apple's `Map`. See `MapStyleOption.navigationStyle`.
struct NavigationScreen: View {
    let navigation: ActiveNavigation
    let locationService: any LocationServiceProtocol

    @State private var camera: MapViewCamera = .automotiveNavigation()
    @State private var isPresentingPermissionLostAlert = false
    @AppStorage("navigationMuted") private var navigationMuted = false
    @AppStorage("useMetric") private var useMetric = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private var vm: NavigationViewModel { navigation.viewModel }

    var body: some View {
        DynamicallyOrientingNavigationView(
            styleURL: navigation.styleURL,
            camera: $camera,
            navigationState: vm.navigationState,
            isMuted: vm.isMuted,
            onTapMute: { vm.toggleMute() },
            onTapExit: { endNavigation() }
        )
        .navigationViewInnerGrid(topCenter: { statusBanner }, bottomLeading: { attributionMenu })
        // Ferrostar's distance formatters follow the locale (yards/miles on en_GB), not the
        // app's setting. The collection covers the maneuver banner; the bundled trip-progress
        // view ignores it, so it's rebuilt exactly as Ferrostar's default
        // (`DefaultNavigationViewComponents.defaultProgressView`) but with our formatter.
        .navigationFormatterCollection(FoundationFormatterCollection(distanceFormatter: distanceFormatter))
        .navigationViewProgressView { [distanceFormatter] state, onTapExit in
            if case .navigating = state?.tripState, let progress = state?.currentProgress {
                TripProgressView(progress: progress, distanceFormatter: distanceFormatter, onTapExit: onTapExit)
            }
        }
        .overlay {
            if vm.hasArrived {
                messageCard(systemImage: "flag.checkered", title: "You've arrived", buttonTitle: "Done")
            } else if let message = vm.startErrorMessage {
                messageCard(systemImage: "exclamationmark.triangle", title: message, buttonTitle: "Close")
            }
        }
        .task { vm.start() }
        .onDisappear { vm.stop() }
        .onChange(of: vm.isMuted) { _, muted in navigationMuted = muted }
        // Ferrostar 0.57.0 ignores location-provider errors, so it can't report a revoked
        // permission. Revoking needs a trip to Settings, so check on every return to the app.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !locationService.isAuthorized {
                isPresentingPermissionLostAlert = true
            }
        }
        .alert("Location Access Needed", isPresented: $isPresentingPermissionLostAlert) {
            Button("End Navigation", role: .cancel) { endNavigation() }
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        } message: {
            Text("Navigation needs location access. Enable it in Settings to keep going.")
        }
    }

    /// Ferrostar's default (`DefaultFormatters.distanceFormatter`) with units pinned to the
    /// app's `useMetric` setting instead of the locale's.
    private var distanceFormatter: MKDistanceFormatter {
        let formatter = MKDistanceFormatter()
        formatter.units = useMetric ? .metric : .imperialWithYards
        formatter.unitStyle = .abbreviated
        return formatter
    }

    /// Shown while the rider is off route. Nothing is re-planned until they tap Re-plan (see
    /// `NavigationViewModel`). Ferrostar's top-centre column is only about a third of the
    /// screen wide, which wraps "Re-plan" mid-word, so the card has its own fixed width (it
    /// still clears the trailing column's buttons). The message sits above a full-width, large
    /// button that's easy to hit mid-ride.
    @ViewBuilder private var statusBanner: some View {
        if vm.isOffRoute || vm.rerouteErrorMessage != nil {
            VStack(spacing: 8) {
                Label(
                    vm.rerouteErrorMessage ?? (vm.isReplanning ? "Re-planning…" : "Off route"),
                    systemImage: vm.rerouteErrorMessage == nil ? "arrow.triangle.turn.up.right.circle" : "exclamationmark.triangle"
                )
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

                Button { vm.replan() } label: {
                    Group {
                        if vm.isReplanning {
                            ProgressView()
                        } else {
                            Text("Re-plan").lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(vm.isReplanning)
                .accessibilityLabel("Re-plan route")
            }
            .frame(width: 180)
            .padding(12)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    /// Map credits. Ferrostar's `NavigationMapView` applies `.mapControls { }`, which hides
    /// MapLibre's own attribution button, and that can't be undone from outside. So this menu
    /// lists the style's credits instead (release step A5). It sits in Ferrostar's otherwise
    /// empty bottom-leading grid slot: clear of the maneuver banner, the off-route card (top
    /// centre), the camera, mute and zoom buttons (trailing) and the trip-progress bar (below
    /// the grid), and away from the puck (bottom centre). Styled like Ferrostar's own buttons.
    @ViewBuilder private var attributionMenu: some View {
        if !navigation.credits.isEmpty {
            Menu {
                Section("Map data") {
                    ForEach(navigation.credits) { credit in
                        Link("© \(credit.name)", destination: credit.url)
                    }
                }
            } label: {
                Image(systemName: "info")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 18, height: 18)
                    .padding()
                    .background(Color(.systemBackground))
                    .foregroundStyle(.primary)
                    .clipShape(Capsule())
                    .frame(minWidth: 52, minHeight: 52)
                    .shadow(radius: 8)
            }
            // A menu that opens upwards reverses its items unless the order is fixed.
            .menuOrder(.fixed)
            // Menus tint their label with the accent colour; Ferrostar's buttons use .primary.
            .tint(.primary)
            .accessibilityLabel("Map credits")
        }
    }

    private func messageCard(systemImage: String, title: String, buttonTitle: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage).font(.largeTitle)
            Text(title).font(.title2.bold()).multilineTextAlignment(.center)
            Button(buttonTitle) { endNavigation() }
                .buttonStyle(.borderedProminent)
        }
        .padding(24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding()
    }

    private func endNavigation() {
        vm.stop()
        dismiss()
    }
}
