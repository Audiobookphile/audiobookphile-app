//
//  AudioAccessibilityQuickSheet.swift
//  Audiobookphile
//
//  Audio & accessibility quick sheet: equalizer presets, volume-boost pre-amp,
//  spoken-audio clarity, and audiophile DSP toggles.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

public struct AudioAccessibilityQuickSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var settings = AppState.shared.settings

    public init() {}

    private func applyPreset(_ preset: AudioEqualizerPreset) {
        switch preset {
        case .speechClarity:
            settings.spokenAudioModeEnabled = true
            settings.vocalBoostEnabled = true
            settings.deEsserEnabled = true
            settings.lowCutFilterEnabled = true
            settings.volumeLevelerEnabled = false
        case .bassWarmth:
            settings.spokenAudioModeEnabled = false
            settings.vocalBoostEnabled = false
            settings.deEsserEnabled = false
            settings.lowCutFilterEnabled = false
            settings.volumeLevelerEnabled = false
        case .nightMode:
            settings.spokenAudioModeEnabled = true
            settings.vocalBoostEnabled = true
            settings.deEsserEnabled = true
            settings.lowCutFilterEnabled = true
            settings.volumeLevelerEnabled = true
        case .audiophileFlat:
            settings.spokenAudioModeEnabled = false
            settings.vocalBoostEnabled = false
            settings.deEsserEnabled = false
            settings.lowCutFilterEnabled = false
            settings.volumeLevelerEnabled = false
            settings.highResAudioEnabled = true
        }
        AppState.shared.updateSettings(settings)
        #if os(iOS)
        AudioPlayerService.shared.reconfigureAudioSession()
        #endif
        AudioPlayerService.shared.applyAudioDSP()
        DesignTokens.Haptics.selection()
    }

    private func isPresetActive(_ preset: AudioEqualizerPreset) -> Bool {
        switch preset {
        case .speechClarity:
            return settings.vocalBoostEnabled && settings.deEsserEnabled && settings.lowCutFilterEnabled && !settings.volumeLevelerEnabled
        case .bassWarmth:
            return !settings.lowCutFilterEnabled && !settings.vocalBoostEnabled && !settings.volumeLevelerEnabled
        case .nightMode:
            return settings.volumeLevelerEnabled && settings.vocalBoostEnabled && settings.deEsserEnabled
        case .audiophileFlat:
            return !settings.vocalBoostEnabled && !settings.deEsserEnabled && !settings.lowCutFilterEnabled && !settings.volumeLevelerEnabled
        }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                Color.appBackground.ignoresSafeArea()

                VStack(spacing: 16) {
                    List {
                        Section(header: Text("Equalizer Presets").foregroundStyle(DesignTokens.Color.foreground.opacity(0.7))) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(AudioEqualizerPreset.allCases) { preset in
                                        Button {
                                            applyPreset(preset)
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: preset.icon)
                                                Text(preset.rawValue)
                                            }
                                            .font(.caption.bold())
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(isPresetActive(preset) ? Color.appPrimary : DesignTokens.Color.surface.opacity(0.12))
                                            .foregroundStyle(isPresetActive(preset) ? Color.white : DesignTokens.Color.foreground)
                                            .clipShape(Capsule())
                                            .overlay(
                                                Capsule()
                                                    .strokeBorder(isPresetActive(preset) ? Color.white.opacity(0.3) : DesignTokens.Color.foreground.opacity(0.1), lineWidth: 1)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .listRowBackground(DesignTokens.Color.surface.opacity(0.08))

                        Section(header: Text("Volume Boost Pre-amp").foregroundStyle(DesignTokens.Color.foreground.opacity(0.7))) {
                            Picker("Volume Boost", selection: Binding(
                                get: { settings.volumeBoost },
                                set: { newBoost in
                                    settings.volumeBoost = newBoost
                                    AppState.shared.updateSettings(settings)
                                    AudioPlayerService.shared.applyAudioDSP()
                                    DesignTokens.Haptics.selection()
                                }
                            )) {
                                Text("100%").tag(1.0)
                                Text("125%").tag(1.25)
                                Text("150%").tag(1.5)
                                Text("175%").tag(1.75)
                                Text("200%").tag(2.0)
                            }
                            .pickerStyle(.segmented)

                            Text("Applies clean parametric pre-amp gain (+6 dB) across the audio graph for quiet narrations.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .listRowBackground(DesignTokens.Color.surface.opacity(0.08))

                        Section(header: Text("Spoken Audio & Speech Clarity").foregroundStyle(DesignTokens.Color.foreground.opacity(0.7))) {
                            Toggle("Spoken Audio Optimization", isOn: Binding(
                                get: { settings.spokenAudioModeEnabled },
                                set: { newValue in
                                    settings.spokenAudioModeEnabled = newValue
                                    AppState.shared.updateSettings(settings)
                                    #if os(iOS)
                                    AudioPlayerService.shared.reconfigureAudioSession()
                                    #endif
                                }
                            ))

                            Toggle("Vocal Clarity Boost", isOn: Binding(
                                get: { settings.vocalBoostEnabled },
                                set: { newValue in
                                    settings.vocalBoostEnabled = newValue
                                    AppState.shared.updateSettings(settings)
                                    AudioPlayerService.shared.applyAudioDSP()
                                }
                            ))

                            Toggle("Smart Volume Leveler", isOn: Binding(
                                get: { settings.volumeLevelerEnabled },
                                set: { newValue in
                                    settings.volumeLevelerEnabled = newValue
                                    AppState.shared.updateSettings(settings)
                                    AudioPlayerService.shared.applyAudioDSP()
                                }
                            ))

                            Toggle("Mono Audio Mix", isOn: Binding(
                                get: { settings.monoAudioEnabled },
                                set: { newValue in
                                    settings.monoAudioEnabled = newValue
                                    AppState.shared.updateSettings(settings)
                                }
                            ))
                        }
                        .listRowBackground(DesignTokens.Color.surface.opacity(0.08))

                        Section(header: Text("Audiophile DSP & Fidelity").foregroundStyle(DesignTokens.Color.foreground.opacity(0.7))) {
                            Toggle("High-Res 48kHz Output", isOn: Binding(
                                get: { settings.highResAudioEnabled },
                                set: { newValue in
                                    settings.highResAudioEnabled = newValue
                                    AppState.shared.updateSettings(settings)
                                    #if os(iOS)
                                    AudioPlayerService.shared.reconfigureAudioSession()
                                    #endif
                                    AudioPlayerService.shared.applyAudioDSP()
                                }
                            ))

                            Toggle("Low-Cut Rumble Filter (80Hz)", isOn: Binding(
                                get: { settings.lowCutFilterEnabled },
                                set: { newValue in
                                    settings.lowCutFilterEnabled = newValue
                                    AppState.shared.updateSettings(settings)
                                    AudioPlayerService.shared.applyAudioDSP()
                                }
                            ))

                            Toggle("De-Esser Sibilance Reducer", isOn: Binding(
                                get: { settings.deEsserEnabled },
                                set: { newValue in
                                    settings.deEsserEnabled = newValue
                                    AppState.shared.updateSettings(settings)
                                    AudioPlayerService.shared.applyAudioDSP()
                                }
                            ))
                        }
                        .listRowBackground(DesignTokens.Color.surface.opacity(0.08))
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Audio Accessibility")
            #if os(iOS) || SKIP
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(Color.appPrimary)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
