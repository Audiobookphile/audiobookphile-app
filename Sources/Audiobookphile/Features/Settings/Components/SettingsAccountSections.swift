//
//  SettingsAccountSections.swift
//  Audiobookphile
//
//  User account, security and logout sections of SettingsView.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - User Section

struct SettingsUserSection: View {
    @Environment(AppState.self) private var appState
    let user: User

    init(user: User) {
        self.user = user
    }

    var body: some View {
        SettingsSection {
            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    // Avatar
                    Circle()
                        .fill(LinearGradient(
                            colors: [.appPrimary, .appSecondary],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        .frame(width: 50, height: 50)
                        .overlay {
                            Text(String(user.username.prefix(1)).uppercased())
                                .font(.title2.weight(.bold))
                                .foregroundStyle(DesignTokens.Color.foreground)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.username)
                            .font(.headline)
                            .foregroundStyle(DesignTokens.Color.foreground)

                        Text(user.type.capitalized)
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.6))
                    }

                    Spacer()
                }
                .padding(.bottom, 16)
                
                Divider().background(Color.white.opacity(0.1))
                
                Button {
                    appState.navigation.showingAccount = true
                } label: {
                    HStack {
                        Image(systemName: "person.crop.circle")
                            .foregroundStyle(Color.appPrimary)
                            .frame(width: 28)

                        Text("Account Details")
                            .foregroundStyle(DesignTokens.Color.foreground)
                            .font(.subheadline.weight(.semibold))

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.4))
                    }
                    .padding(.vertical, 12)
                }
            }
        }
    }
}

// MARK: - Security Section

struct SettingsSecuritySection: View {
    var body: some View {
        SettingsSection(title: "Security & Authentication") {
            NavigationLink {
                TwoFactorSettingsView()
            } label: {
                HStack {
                    Image(systemName: "shield.checkered")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 24)

                    Text("Two-Factor Authentication (2FA)")
                        .foregroundStyle(DesignTokens.Color.foreground)
                        .font(.subheadline.weight(.semibold))

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Color.foreground.opacity(0.4))
                }
                .padding(.vertical, 8)
            }
        }
    }
}

// MARK: - Logout Button

struct SettingsLogoutButton: View {
    let viewModel: SettingsViewModel

    var body: some View {
        Button {
            viewModel.logout()
        } label: {
            HStack {
                Spacer()

                Label("Disconnect", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.headline)
                    .foregroundStyle(.red)

                Spacer()
            }
            .padding(16)
            .background(.red.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .padding(.top, 16)
    }
}
