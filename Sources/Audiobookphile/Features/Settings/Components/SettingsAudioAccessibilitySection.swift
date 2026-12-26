//
//  SettingsAudioAccessibilitySection.swift
//  Audiobookphile
//
//  Audio & hardware accessibility section of SettingsView.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - Audio & Hardware Accessibility Section

struct SettingsAudioAccessibilitySection: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        SettingsSection(title: "Audio & Hardware Accessibility") {
            SettingsToggleRow(
                icon: "waveform.path.badge.plus",
                title: "Spoken Audio Optimization",
                isOn: $viewModel.spokenAudioModeEnabled
            )

            SettingsToggleRow(
                icon: "waveform.and.mic",
                title: "Vocal Clarity Boost",
                isOn: $viewModel.vocalBoostEnabled
            )

            SettingsToggleRow(
                icon: "slider.horizontal.3",
                title: "Smart Volume Leveler",
                isOn: $viewModel.volumeLevelerEnabled
            )

            Picker(selection: Binding(
                get: { viewModel.volumeBoost },
                set: { viewModel.volumeBoost = $0 }
            )) {
                Text("100% (Normal)").tag(1.0)
                Text("125% (+2 dB)").tag(1.25)
                Text("150% (+3.5 dB)").tag(1.5)
                Text("175% (+5 dB)").tag(1.75)
                Text("200% (+6 dB - Quiet Books)").tag(2.0)
            } label: {
                HStack {
                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 28)
                    Text("Volume Boost Pre-amp")
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 12)
            }

            SettingsToggleRow(
                icon: "speaker.wave.1.fill",
                title: "Mono Audio Mix",
                isOn: $viewModel.monoAudioEnabled
            )

            Divider().background(.white.opacity(0.2))

            SettingsToggleRow(
                icon: "hifispeaker.fill",
                title: "High-Res 48kHz Output",
                isOn: $viewModel.highResAudioEnabled
            )

            SettingsToggleRow(
                icon: "line.3.horizontal.decrease.circle",
                title: "Low-Cut Rumble Filter (80Hz)",
                isOn: $viewModel.lowCutFilterEnabled
            )

            SettingsToggleRow(
                icon: "sparkles",
                title: "De-Esser Sibilance Reducer",
                isOn: $viewModel.deEsserEnabled
            )

            SettingsToggleRow(
                icon: "waveform.path.badge.plus",
                title: "3D Binaural Studio Acoustics",
                isOn: $viewModel.binauralReverbEnabled
            )
        }
    }
}
