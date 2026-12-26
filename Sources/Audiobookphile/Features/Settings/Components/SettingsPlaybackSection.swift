//
//  SettingsPlaybackSection.swift
//  Audiobookphile
//
//  Playback preferences section of SettingsView (jump times, speed, toggles).
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - Playback Section

struct SettingsPlaybackSection: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        SettingsSection(title: "Playback") {
            // Jump forward time
            Picker(selection: Binding(
                get: { viewModel.jumpForwardTime },
                set: { viewModel.saveJumpForwardTime($0) }
            )) {
                ForEach([5, 10, 15, 30, 45, 60], id: \.self) { seconds in
                    Text("\(seconds) seconds").tag(seconds)
                }
            } label: {
                HStack {
                    Image(systemName: "goforward")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 28)
                    Text("Jump Forward")
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 12)
            }

            // Jump backward time
            Picker(selection: Binding(
                get: { viewModel.jumpBackwardTime },
                set: { viewModel.saveJumpBackwardTime($0) }
            )) {
                ForEach([5, 10, 15, 30, 45, 60], id: \.self) { seconds in
                    Text("\(seconds) seconds").tag(seconds)
                }
            } label: {
                HStack {
                    Image(systemName: "gobackward")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 28)
                    Text("Jump Backward")
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 12)
            }

            // Playback speed
            Picker(selection: Binding(
                get: { viewModel.defaultPlaybackSpeed },
                set: { viewModel.saveDefaultPlaybackSpeed($0) }
            )) {
                ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0], id: \.self) { speed in
                    Text(String(format: "%.2fx", speed)).tag(speed)
                }
            } label: {
                HStack {
                    Image(systemName: "speedometer")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 28)
                    Text("Default Speed")
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 12)
            }

            Divider().background(.white.opacity(0.2))

            // Auto sleep timer
            SettingsToggleRow(
                icon: "moon.fill",
                title: "Auto Sleep Timer",
                isOn: $viewModel.autoSleepTimer
            )

            // Continue playback
            SettingsToggleRow(
                icon: "play.fill",
                title: "Auto Resume",
                isOn: $viewModel.autoResume
            )

            // Smart Rewind on Resume
            SettingsToggleRow(
                icon: "arrow.counterclockwise.circle.fill",
                title: "Smart Rewind on Resume",
                isOn: $viewModel.smartRewindEnabled
            )

            // Shake to Reset Sleep Timer
            SettingsToggleRow(
                icon: "iphone.radiowaves.left.and.right",
                title: "Shake to Reset Sleep Timer",
                isOn: $viewModel.shakeToResetSleepTimer
            )

            // Remember Speed Per Book
            SettingsToggleRow(
                icon: "speedometer",
                title: "Remember Speed Per Book",
                isOn: $viewModel.perBookPlaybackSpeedEnabled
            )

            // Auto-Download When Played
            SettingsToggleRow(
                icon: "arrow.down.circle.fill",
                title: "Auto-Download When Played",
                isOn: $viewModel.autoDownloadOnPlay
            )

            // Auto-Delete Finished Downloads
            SettingsToggleRow(
                icon: "trash.circle.fill",
                title: "Auto-Delete Finished Downloads",
                isOn: $viewModel.autoDeleteFinishedDownloads
            )
        }
    }
}
