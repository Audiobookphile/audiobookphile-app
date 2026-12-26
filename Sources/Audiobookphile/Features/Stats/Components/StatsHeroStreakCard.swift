//
//  StatsHeroStreakCard.swift
//  Audiobookphile
//
//  Hero card showing the listening streak, books finished, and total time listened.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

/// Hero streak & time card on the "My Listening" tab.
struct StatsHeroStreakCard: View {
    let streak: Int
    let totalSeconds: TimeInterval
    let finishedCount: Int

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                // Streak Pill / Fire
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.orange, .red],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        Text("\(streak)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    }

                    Text(streak == 1 ? "Day Streak" : "Days Streak")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.orange.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
                )

                // Books Finished
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.appPrimary)
                        Text("\(finishedCount)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    }

                    Text(finishedCount == 1 ? "Book Finished" : "Books Finished")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.appPrimary.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.appPrimary.opacity(0.25), lineWidth: 1)
                )
            }

            // Total Listening Time Banner
            HStack(spacing: 12) {
                Image(systemName: "headphones")
                    .font(.title2)
                    .foregroundStyle(Color.appPrimary)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Total Time Listened")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(StatsFormatters.formatDuration(totalSeconds))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(.primary)
                }

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(DesignTokens.Color.surface.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 14))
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
