//
//  StatsHeaderSection.swift
//  Audiobookphile
//
//  Title header for the Stats screen.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

/// Icon and title header shown at the top of the Stats screen.
struct StatsHeaderSection: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.xaxis.ascending")
                .font(.system(size: 44))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.appPrimary, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .padding(.bottom, 4)

            Text("Listening Stats")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(.primary)

            Text("Your personal listening habits and library overview")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 20)
        .padding(.bottom, 8)
    }
}
