//
//  StatsStatusViews.swift
//  Audiobookphile
//
//  Empty/error state views and the loading skeleton for the Stats screen.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

/// Shown when a stats tab has no data to display yet.
struct StatsUnavailableView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.bar")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry") {
                onRetry()
            }
            .buttonStyle(.borderedProminent)
            .tint(.appPrimary)
        }
        .padding(32)
    }
}

/// Shown when stats fetching failed.
struct StatsErrorView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundStyle(DesignTokens.Color.error)

            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Retry") {
                onRetry()
            }
            .buttonStyle(.borderedProminent)
            .tint(.appPrimary)
        }
        .padding(32)
    }
}

/// Placeholder skeleton shown while stats are loading.
struct StatsLoadingSkeleton: View {
    var body: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.primary.opacity(0.05))
                .frame(height: 120)
                .overlay {
                    ProgressView()
                        .tint(.appPrimary)
                }

            HStack(spacing: 16) {
                skeletonCard
                skeletonCard
            }

            HStack(spacing: 16) {
                skeletonCard
                skeletonCard
            }
        }
    }

    private var skeletonCard: some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(Color.primary.opacity(0.05))
            .frame(height: 100)
    }
}
