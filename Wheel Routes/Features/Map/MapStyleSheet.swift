import SwiftUI

struct MapStyleSheet: View {
    @Binding var selection: MapStyleOption
    @Environment(\.dismiss) private var dismiss

    private var appleOptions: [MapStyleOption] {
        MapStyleOption.allCases.filter { $0.group == .apple }
    }

    /// CyclOSM first (the recommended default), then Cycle Map, then OSM Standard —
    /// an explicit order independent of `MapStyleOption`'s declaration order.
    private var osmOptions: [MapStyleOption] {
        [.cyclOSM, .cycleMap, .osmStandard]
    }

    var body: some View {
        NavigationStack {
            List {
                Section("OpenStreetMap") {
                    ForEach(osmOptions) { option in
                        row(for: option)
                    }
                }
                Section("Apple") {
                    ForEach(appleOptions) { option in
                        row(for: option)
                    }
                }
            }
            .navigationTitle("Map Style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func row(for option: MapStyleOption) -> some View {
        Button {
            selection = option
            dismiss()
        } label: {
            HStack {
                MapStyleThumbnail(option: option)
                HStack(spacing: 4) {
                    Text(option.displayName)
                        .foregroundStyle(.primary)
                    if option == .cyclOSM {
                        Text("(Recommended)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if option == selection {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                }
            }
        }
    }
}
