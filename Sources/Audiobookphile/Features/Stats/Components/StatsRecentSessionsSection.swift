//
//  StatsRecentSessionsSection.swift
//  Audiobookphile
//
//  "Recent Sessions" list card for the "My Listening" tab.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

/// Recent listening sessions list card on the "My Listening" tab.
struct StatsRecentSessionsSection: View {
    let sessions: [PlaybackSessionRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent Sessions")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(sessions.count) recorded")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(sessions.prefix(5)) { session in
                HStack(spacing: 12) {
                    Image(systemName: "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.appPrimary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.displayTitle ?? "Audiobook Session")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let author = session.displayAuthor, !author.isEmpty {
                            Text(author)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(StatsFormatters.formatDuration(session.timeListening ?? 0))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                        Text(session.sessionDate ?? "Today")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 6)

                if session.id != sessions.prefix(5).last?.id {
                    Divider().background(Color.white.opacity(0.08))
                }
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
