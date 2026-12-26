//
//  SettingsAppSections.swift
//  Audiobookphile
//
//  App preferences and (iOS) crash diagnostics sections of SettingsView.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - App Section

struct SettingsAppSection: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        SettingsSection(title: "App") {
            // Theme
            Picker(selection: Binding(
                get: { viewModel.selectedTheme },
                set: { viewModel.saveTheme($0) }
            )) {
                Text("System").tag("System")
                Text("Dark").tag("Dark")
                Text("Light").tag("Light")
            } label: {
                HStack {
                    Image(systemName: "paintpalette")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 28)
                    Text("Theme")
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 12)
            }

            // Haptics
            SettingsToggleRow(
                icon: "waveform",
                title: "Haptic Feedback",
                isOn: $viewModel.hapticsEnabled
            )

            // Lock orientation
            SettingsToggleRow(
                icon: "lock.rotation",
                title: "Lock Orientation",
                isOn: $viewModel.lockOrientation
            )

            // Crash reporting (only shown when a DSN is configured)
            if TelemetryService.shared.isConfigured {
                SettingsToggleRow(
                    icon: "exclamationmark.triangle",
                    title: "Crash & Error Reporting",
                    isOn: $viewModel.crashReportingEnabled
                )
            }
        }
    }
}

// MARK: - Diagnostics Section

#if !SKIP && os(iOS)

struct SettingsDiagnosticsSection: View {
    var body: some View {
        SettingsSection(title: "Diagnostics") {
            NavigationLink {
                CrashDiagnosticsView()
            } label: {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 28)

                    Text("Crash Diagnostics")
                        .foregroundStyle(.primary)

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
            }
        }
    }
}

#endif
