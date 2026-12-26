//
//  SettingsAboutSection.swift
//  Audiobookphile
//
//  About section of SettingsView (version, server).
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - About Section

struct SettingsAboutSection: View {
    let viewModel: SettingsViewModel

    /// Reads the marketing version and build number from the built Info.plist
    /// (sourced from the repo-root VERSION file) instead of a hardcoded string.
    private var appVersionString: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? ""
        let build = info["CFBundleVersion"] as? String ?? ""
        if version.isEmpty { return "—" }
        return build.isEmpty ? version : "\(version) (\(build))"
    }

    var body: some View {
        SettingsSection(title: "About") {
            SettingsRow(
                icon: "info.circle",
                title: "Version",
                value: appVersionString
            ) {}

            SettingsRow(
                icon: "server.rack",
                title: "Server",
                value: viewModel.serverURL
            ) {}
        }
    }
}
