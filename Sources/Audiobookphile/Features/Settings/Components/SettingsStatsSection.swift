//
//  SettingsStatsSection.swift
//  Audiobookphile
//
//  Statistics & Insights section of SettingsView.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - Stats Section

struct SettingsStatsSection: View {
    let viewModel: SettingsViewModel

    var body: some View {
        SettingsSection(title: "Statistics & Insights") {
            VStack(spacing: 12) {
                if let lStats = viewModel.libraryStats {
                    HStack(spacing: 0) {
                        statCell(label: "Books", value: "\(lStats.totalBooks)", icon: "book.fill")
                        Divider().frame(height: 32).background(DesignTokens.Color.surface.opacity(0.15))
                        statCell(label: "Authors", value: "\(lStats.totalAuthors)", icon: "person.fill")
                        Divider().frame(height: 32).background(DesignTokens.Color.surface.opacity(0.15))
                        statCell(label: "Series", value: "\(lStats.totalSeries)", icon: "books.vertical.fill")
                        Divider().frame(height: 32).background(DesignTokens.Color.surface.opacity(0.15))
                        statCell(label: "Hours", value: "\(Int(lStats.totalDuration / 3600))h", icon: "clock.fill")
                    }
                    .padding(.vertical, 8)

                    Divider().background(.white.opacity(0.1))
                } else if viewModel.isLoadingStats {
                    HStack(spacing: 8) {
                         ProgressView().tint(DesignTokens.Color.accent)
                        Text("Loading stats…")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.6))
                    }
                    .padding(8)

                    Divider().background(.white.opacity(0.1))
                }

                NavigationLink {
                    StatsView()
                } label: {
                    HStack {
                        Image(systemName: "chart.bar.xaxis")
                            .foregroundStyle(Color.appPrimary)
                            .frame(width: 24)

                        Text("Full Stats & Listening Analytics")
                            .foregroundStyle(DesignTokens.Color.foreground)
                            .font(.subheadline.weight(.semibold))

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.4))
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding(12)
        }
    }

    private func statCell(label: String, value: String, icon: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(Color.appPrimary)
                Text(value)
                    .font(.callout.bold())
                    .foregroundStyle(DesignTokens.Color.foreground)
            }
            Text(label)
                .font(.caption2)
                .foregroundStyle(DesignTokens.Color.foreground.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
    }
}
