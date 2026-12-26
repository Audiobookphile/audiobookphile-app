//
//  AudioEqualizerPreset.swift
//  Audiobookphile
//
//  Equalizer preset catalog driving the audio accessibility quick sheet.
//  Compatible with Swift 6.3 and Skip.
//

public enum AudioEqualizerPreset: String, CaseIterable, Identifiable {
    case speechClarity = "Speech Clarity"
    case bassWarmth = "Bass Warmth"
    case nightMode = "Night Mode"
    case audiophileFlat = "Flat / Bypass"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .speechClarity: return "waveform.and.person.filled"
        case .bassWarmth: return "speaker.wave.3.fill"
        case .nightMode: return "moon.stars.fill"
        case .audiophileFlat: return "slider.horizontal.3"
        }
    }
}
