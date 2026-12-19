//
//  SafetyNoticeView.swift
//  Wheel Routes
//

import SwiftUI

/// Settings → Safety Notice: the same notice shown once before the first navigation session.
struct SafetyNoticeView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label(SafetyNotice.title, systemImage: "exclamationmark.shield")
                    .font(.title2.bold())
                Text(SafetyNotice.message)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("Safety Notice")
        .navigationBarTitleDisplayMode(.inline)
    }
}
