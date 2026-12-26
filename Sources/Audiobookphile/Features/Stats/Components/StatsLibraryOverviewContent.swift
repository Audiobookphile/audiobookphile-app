//
//  StatsLibraryOverviewContent.swift
//  Audiobookphile
//
//  "Library Catalog" tab content: runtime hero, stat grid, top genres/authors,
//  and longest audiobooks.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

/// Library catalog overview content on the "Library Catalog" tab.
struct StatsLibraryOverviewContent: View {
    let stats: LibraryStats

    var body: some View {
        VStack(spacing: 20) {
            // Main Stat — Total Duration
            VStack(spacing: 8) {
                Text("Total Library Runtime")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Text(StatsFormatters.formatDuration(stats.totalDuration))
                    .font(.system(size: 34, weight: .bold, design: .monospaced))
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(22)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )

            // Stats Grid
            HStack(spacing: 14) {
                statCard(
                    title: "Total Books",
                    value: "\(stats.totalBooks)",
                    icon: "book.closed.fill",
                    color: .appPrimary
                )
                statCard(
                    title: "Audio Tracks",
                    value: "\(stats.numAudioTracks)",
                    icon: "waveform",
                    color: DesignTokens.Color.accentSecondary
                )
            }

            HStack(spacing: 14) {
                statCard(
                    title: "Authors",
                    value: "\(stats.totalAuthors)",
                    icon: "person.2.fill",
                    color: DesignTokens.Color.accentHighlight
                )
                statCard(
                    title: "Series",
                    value: "\(stats.totalSeries)",
                    icon: "books.vertical.fill",
                    color: DesignTokens.Color.accent
                )
            }

            HStack(spacing: 14) {
                statCard(
                    title: "Added Last 30 Days",
                    value: "\(stats.addedLast30Days)",
                    icon: "plus.circle.fill",
                    color: DesignTokens.Color.success
                )
                statCard(
                    title: "Library Size",
                    value: StatsFormatters.formatBytes(stats.totalSize),
                    icon: "externaldrive.fill",
                    color: DesignTokens.Color.warning
                )
            }

            // Top Genres
            if !stats.genresWithCount.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Top Genres")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    let sorted = stats.genresWithCount.sorted { $0.count > $1.count }.prefix(6)
                    let maxCount = max(sorted.first?.count ?? 1, 1)

                    ForEach(Array(sorted)) { genre in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(genre.genre)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("\(genre.count) \(genre.count == 1 ? "book" : "books")")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }

                            GeometryReader { geometry in
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(
                                        LinearGradient(
                                            colors: [.appPrimary, .appAccent],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(
                                        width: geometry.size.width * CGFloat(genre.count) / CGFloat(maxCount)
                                    )
                            }
                            .frame(height: 6)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(18)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
            }

            // Top Authors
            if !stats.authorsWithCount.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Top Authors")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    let sorted = stats.authorsWithCount.sorted { $0.count > $1.count }.prefix(6)
                    ForEach(Array(sorted)) { author in
                        HStack {
                            Text(author.name)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(author.count) books")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(18)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
            }

            // Longest Items
            if !stats.longestItems.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Longest Audiobooks")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    ForEach(stats.longestItems.prefix(5)) { item in
                        HStack {
                            Text(item.title)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer()
                            Text(StatsFormatters.formatDuration(item.duration ?? 0))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(18)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Stat Card

    private func statCard(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 40, height: 40)
                .background(color.opacity(0.15))
                .clipShape(Circle())

            Text(value)
                .font(.title3)
                .fontWeight(.bold)
                .foregroundStyle(.primary)

            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
        )
    }
}
