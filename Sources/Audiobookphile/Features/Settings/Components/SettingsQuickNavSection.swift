//
//  SettingsQuickNavSection.swift
//  Audiobookphile
//
//  Quick navigation banner: return to library / admin dashboard.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - Quick Navigation Banner

struct SettingsQuickNavBanner: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 10) {
            Button {
                appState.navigation.selectedTab = 0
                dismiss()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.left.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.appPrimary)

                    Text("Return to Library")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Color.foreground)

                    Spacer()

                    Image(systemName: "books.vertical")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.foreground.opacity(0.4))
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(Color.appPrimary.opacity(0.3), lineWidth: 1)
                        )
                )
            }

            if let user = appState.currentUser, ["admin", "root"].contains(user.type) {
                NavigationLink {
                    AdminDashboardView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "shield.righthalf.filled")
                            .font(.title3)
                            .foregroundStyle(Color.appPrimary)

                        Text("Admin Dashboard")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.appPrimary)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.4))
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.appPrimary.opacity(0.15))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.appPrimary.opacity(0.35), lineWidth: 1)
                            )
                    )
                }
            }
        }
    }
}
