//
//  SettingsAdminSection.swift
//  Audiobookphile
//
//  Administration section of SettingsView (server connection, dashboard, invites).
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - Admin Section

struct SettingsAdminSection: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        SettingsSection(title: "Administration") {
            VStack(spacing: 0) {
                // Server Connection
                VStack(alignment: .leading, spacing: 4) {
                    Text("Server Connection")
                        .font(.caption2)
                        .foregroundStyle(DesignTokens.Color.foreground.opacity(0.6))
                    
                    HStack {
                        Image(systemName: "server.rack")
                            .foregroundStyle(Color.appPrimary)
                            .frame(width: 28)
                            
                        Text(appState.serverURL.isEmpty ? "No Server Connected" : appState.serverURL)
                            .foregroundStyle(DesignTokens.Color.foreground)
                            .font(.subheadline)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            
                        Spacer()
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                
                Button {
                    appState.navigation.showingConnectModal = true
                } label: {
                    HStack {
                        Image(systemName: "network")
                            .foregroundStyle(Color.appPrimary)
                            .frame(width: 28)

                        Text("Manage Server Connection")
                            .foregroundStyle(DesignTokens.Color.foreground)
                            .font(.subheadline.weight(.semibold))

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.4))
                    }
                    .padding(12)
                }
                
                Divider()
                    .background(Color.white.opacity(0.1))
                
                // Admin Dashboard
                NavigationLink {
                    AdminDashboardView()
                } label: {
                    HStack {
                        Image(systemName: "shield.righthalf.filled")
                            .foregroundStyle(Color.orange)
                            .frame(width: 28)

                        Text("Open Admin Dashboard")
                            .foregroundStyle(DesignTokens.Color.foreground)
                            .font(.subheadline.weight(.semibold))

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.4))
                    }
                    .padding(12)
                }

                Divider()
                    .background(Color.white.opacity(0.1))

                // Invite Users
                NavigationLink {
                    AdminInviteView()
                } label: {
                    HStack {
                        Image(systemName: "person.badge.plus")
                            .foregroundStyle(Color.appPrimary)
                            .frame(width: 28)

                        Text("Invite User by Email")
                            .foregroundStyle(DesignTokens.Color.foreground)
                            .font(.subheadline.weight(.semibold))

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.4))
                    }
                    .padding(12)
                }
            }
        }
    }
}
