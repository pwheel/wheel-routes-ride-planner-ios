import SwiftUI

struct SettingsView: View {
    @AppStorage("defaultRoutePlan") private var defaultRoutePlan = RoutePlan.balanced.rawValue
    @AppStorage("useMetric") private var useMetric = true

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
            Section("About") {
                LabeledContent("Version", value: Bundle.main.appVersionString)
                Link("CycleStreets website", destination: URL(string: "https://www.cyclestreets.net")!)
                Link("Mozilla Public License 2.0", destination: URL(string: "https://www.mozilla.org/MPL/2.0/")!)
                Link("OpenStreetMap data (search)", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
                Link("Photon geocoder", destination: URL(string: "https://photon.komoot.io")!)
            }
        }
        .navigationTitle("Settings")
    }
}

private extension Bundle {
    var appVersionString: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}
