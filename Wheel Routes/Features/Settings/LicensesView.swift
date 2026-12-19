//
//  LicensesView.swift
//  Wheel Routes
//

import SwiftUI

/// A bundled open-source licence text, from `Resources/Licenses/`.
private struct OpenSourceLicense: Identifiable {
    let name: String
    let resourceName: String
    var id: String { resourceName }

    /// MapLibre Native's file is its iOS `platform/ios/LICENSE.md` at the shipped version
    /// (`ios-v6.28.0`), which includes the notices for the third-party code it bundles. The
    /// other two are the packages' own licence files at their pinned versions.
    static let all = [
        OpenSourceLicense(name: "MapLibre Native", resourceName: "MapLibreNative-LICENSE"),
        OpenSourceLicense(name: "MapLibre SwiftUI DSL", resourceName: "MapLibreSwiftUIDSL-LICENSE"),
        OpenSourceLicense(name: "Ferrostar", resourceName: "Ferrostar-LICENSE"),
    ]
}

/// Settings → Open-Source Licences (release step A5).
struct LicensesView: View {
    var body: some View {
        List {
            Section {
                ForEach(OpenSourceLicense.all) { license in
                    NavigationLink(license.name) {
                        LicenseTextView(license: license)
                    }
                }
            } footer: {
                Text("Wheel Routes itself is licensed under the Mozilla Public License 2.0.")
            }
            Section {
                Link("Ferrostar's Rust core dependencies",
                     destination: URL(string: "https://github.com/stadiamaps/ferrostar/blob/0.57.0/common/Cargo.lock")!)
            } footer: {
                Text("Ferrostar's navigation core is compiled from Rust and includes open-source crates under their own licences, listed in its Cargo.lock.")
            }
        }
        .navigationTitle("Open-Source Licences")
    }
}

private struct LicenseTextView: View {
    let license: OpenSourceLicense

    /// Split into paragraphs so the ~2,200-line MapLibre file renders lazily.
    private var paragraphs: [String] {
        guard let url = Bundle.main.url(forResource: license.resourceName, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return ["Licence text not found."]
        }
        return text.components(separatedBy: "\n\n")
            .map(Self.reflow)
            .filter { !$0.isEmpty }
    }

    /// The files are hard-wrapped at about 72 columns, which looks ragged on a phone. Joins a
    /// paragraph's lines, keeping list items ("1.", "*", "-") on their own lines, and drops
    /// Markdown code fences.
    private static func reflow(_ paragraph: String) -> String {
        var lines: [String] = []
        for rawLine in paragraph.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("```") { continue }
            let startsItem = line.hasPrefix("* ") || line.hasPrefix("- ")
                || line.range(of: #"^\(?[0-9a-z]{1,2}[.)] "#, options: .regularExpression) != nil
            if let last = lines.last, !startsItem {
                lines[lines.count - 1] = last + " " + line
            } else {
                lines.append(line)
            }
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(.footnote)
                        .textSelection(.enabled)
                }
            }
            .padding()
        }
        .navigationTitle(license.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
