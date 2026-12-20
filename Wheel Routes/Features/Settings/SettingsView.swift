import SwiftUI

struct SettingsView: View {
    @AppStorage("defaultRoutePlan") private var defaultRoutePlan = RoutePlan.balanced.rawValue
    @AppStorage("useMetric") private var useMetric = true
    let recents: RecentTripsViewModel
    @State private var isConfirmingClearRecents = false

    init(recents: RecentTripsViewModel) {
        self.recents = recents
    }

    var body: some View {
        Form {
            Section("Routing") {
                Picker("Default route type", selection: $defaultRoutePlan) {
                    ForEach(RoutePlan.allCases, id: \.rawValue) { plan in
                        Text(plan.displayName).tag(plan.rawValue)
                    }
                }
            }
            Section("Units") {
                Toggle("Use metric (km)", isOn: $useMetric)
            }
            Section {
                Button("Clear recent trips", role: .destructive) { isConfirmingClearRecents = true }
                    .disabled(recents.trips.isEmpty)
                    .confirmationDialog("Clear all recent trips?", isPresented: $isConfirmingClearRecents,
                                        titleVisibility: .visible) {
                        Button("Clear", role: .destructive) { recents.clearAll() }
                        Button("Cancel", role: .cancel) {}
                    }
            } header: {
                Text("Recent trips")
            } footer: {
                Text("Recent trips are kept only on this iPhone.")
            }
            Section("About") {
                LabeledContent("Version", value: Bundle.main.appVersionString)
                Link("Privacy Policy", destination: AppLinks.privacyPolicy)
                Link("Source Code", destination: AppLinks.sourceCode)
                NavigationLink("Safety Notice") { SafetyNoticeView() }
                Link("Mozilla Public License 2.0", destination: URL(string: "https://www.mozilla.org/MPL/2.0/")!)
                NavigationLink("Open-Source Licences") { LicensesView() }
            }
            Section {
                Link("Routing by CycleStreets", destination: URL(string: "https://www.cyclestreets.net")!)
                Link("Map data © OpenStreetMap contributors", destination: MapCredit.openStreetMap.url)
                Link("Search by Photon", destination: URL(string: "https://photon.komoot.io")!)
                Link("OSM Standard map by OpenFreeMap", destination: MapCredit.openFreeMap.url)
                Link("OSM Standard map © OpenMapTiles", destination: MapCredit.openMapTiles.url)
                Link("CyclOSM map style", destination: MapCredit.cyclOSM.url)
                Link("CyclOSM tiles by OpenStreetMap France", destination: MapCredit.openStreetMapFrance.url)
            } header: {
                Text("Credits")
            } footer: {
                Text("Apple map styles show Apple's own legal notice on the map.")
            }
        }
        .navigationTitle("Settings")
    }
}

/// The app's own pages, hosted on GitHub (release design: no website, no personal email).
enum AppLinks {
    static let sourceCode = URL(string: "https://github.com/pwheel/wheel-routes-ride-planner-ios")!
    static let privacyPolicy = URL(string: "https://github.com/pwheel/wheel-routes-ride-planner-ios/blob/main/PRIVACY.md")!
}

private extension Bundle {
    var appVersionString: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}
