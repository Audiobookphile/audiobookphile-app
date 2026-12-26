//
//  StatsInProgressSection.swift
//  Audiobookphile
//
//  "In Progress" list card for the "My Listening" tab.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

/// In-progress audiobooks list card on the "My Listening" tab.
struct StatsInProgressSection: View {
    let inProgress: [MediaProgressRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("In Progress")
                .font(.headline)
                .foregroundStyle(.primary)

            ForEach(inProgress.prefix(3)) { row in
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color.appPrimary.opacity(0.15))
                        .frame(width: 36, height: 36)
                        .overlay {
                            Image(systemName: "book.fill")
                                .font(.caption)
                                .foregroundStyle(Color.appPrimary)
                        }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.title ?? "Unknown Title")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        let dur = row.duration ?? 1
                        let prog = row.progress ?? 0
                        let pct = min(max(Int((prog / dur) * 100), 0), 100)

                        ProgressView(value: prog, total: dur)
                            .tint(Color.appPrimary)

                        HStack {
                            Text("\(pct)% completed")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            if let remaining = row.duration.map({ $0 - prog }), remaining > 0 {
                                Text("\(StatsFormatters.formatDuration(remaining)) left")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .padding(12)
                .background(DesignTokens.Color.surface.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 14))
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
