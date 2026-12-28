//
//  PlayerQuickActionsView.swift
//  Audiobookphile
//

import SwiftUI

public struct PlayerQuickActionsView: View {
    var viewModel: AudioPlayerViewModel
    var coverIsLight: Bool

    @Binding var showAddBookmark: Bool
    @Binding var showBookmarksList: Bool
    @Binding var showSleepTimer: Bool
    @Binding var showPlaybackSpeedSheet: Bool
    @Binding var showAudioAccessibilitySheet: Bool
    @Binding var showChapters: Bool
    @Binding var showAIInsights: Bool

    /// When the player's Lock Controls toggle is on, this whole row is inert.
    ///
    /// Deliberately NOT defaulted. A defaulted `isUiLocked: Bool = false` compiles
    /// at any call site that forgets it, which is precisely how the transport
    /// controls ended up half-locked in the first place: the flag reached two of
    /// the six controls it was meant to cover. Required means a new or edited call
    /// site that omits it fails to build instead of silently unlocking.
    var isUiLocked: Bool

    /// Mirrors AppState.settings.volumeBoost so the preset checkmark repaints
    /// after a context-menu selection (AppState is not observed by this view).
    @State private var volumeBoost: Double = AppState.shared.settings.volumeBoost

    public init(
        viewModel: AudioPlayerViewModel,
        coverIsLight: Bool,
        isUiLocked: Bool,
        showAddBookmark: Binding<Bool>,
        showBookmarksList: Binding<Bool>,
        showSleepTimer: Binding<Bool>,
        showPlaybackSpeedSheet: Binding<Bool>,
        showAudioAccessibilitySheet: Binding<Bool>,
        showChapters: Binding<Bool>,
        showAIInsights: Binding<Bool>
    ) {
        self.viewModel = viewModel
        self.coverIsLight = coverIsLight
        self.isUiLocked = isUiLocked
        self._showAddBookmark = showAddBookmark
        self._showBookmarksList = showBookmarksList
        self._showSleepTimer = showSleepTimer
        self._showPlaybackSpeedSheet = showPlaybackSpeedSheet
        self._showAudioAccessibilitySheet = showAudioAccessibilitySheet
        self._showChapters = showChapters
        self._showAIInsights = showAIInsights
    }

    public var body: some View {
        VStack(spacing: 12) {

            // Tier 1: Primary Action Pills (Playback Speed, Sleep Timer, AI Insights)
            HStack(spacing: 8) {
                // Playback Speed Pill
                GlassPillButton(
                    icon: "gauge.with.dots.needle.50percent",
                    text: String(format: "%.2f×", viewModel.playbackRate),
                    isMonospaced: true,
                    isActive: abs(viewModel.playbackRate - 1.0) > 0.05,
                    activeColor: Color.appPrimary,
                    textColor: coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground,
                    action: { showPlaybackSpeedSheet = true }
                )
                .contextMenu {
                    Section {
                        Text(String(format: "Playback Speed: %.2f×", viewModel.playbackRate))
                            .font(.headline)
                    }

                    if abs(viewModel.playbackRate - 1.0) > 0.05 {
                        Button {
                            viewModel.setPlaybackRate(1.0)
                            DesignTokens.Haptics.selection()
                        } label: {
                            Label("Reset to 1.00× (Normal)", systemImage: "arrow.uturn.backward")
                        }
                    }

                    Section("Speed Presets") {
                        ForEach([0.75, 0.90, 1.00, 1.20, 1.25, 1.50, 1.75, 2.00, 2.50] as [Float], id: \.self) { rate in
                            Button {
                                viewModel.setPlaybackRate(rate)
                                DesignTokens.Haptics.selection()
                            } label: {
                                if abs(viewModel.playbackRate - rate) < 0.04 {
                                    Label(String(format: "%.2f×", rate), systemImage: "checkmark")
                                } else {
                                    Text(String(format: "%.2f×", rate))
                                }
                            }
                        }
                    }

                    Section {
                        Button {
                            showPlaybackSpeedSheet = true
                        } label: {
                            Label("Custom Speed...", systemImage: "slider.horizontal.3")
                        }
                    }
                }

                Spacer(minLength: 0)

                // Sleep Timer Pill
                GlassPillButton(
                    icon: "moon",
                    text: viewModel.sleepTimerActive ? viewModel.sleepTimerRemainingPretty : "Sleep Timer",
                    isMonospaced: viewModel.sleepTimerActive,
                    isActive: viewModel.sleepTimerActive,
                    activeColor: Color.appPrimary,
                    textColor: coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground,
                    action: { showSleepTimer = true }
                )
                .contextMenu {
                    if viewModel.sleepTimerActive {
                        Button {
                            _ = AudioPlayerService.shared.resetSleepTimer()
                            DesignTokens.Haptics.selection()
                        } label: {
                            Label("Reset Timer", systemImage: "arrow.counterclockwise")
                        }

                        Button {
                            AudioPlayerService.shared.extendSleepTimer(by: 5 * 60)
                            DesignTokens.Haptics.light()
                        } label: {
                            Label("+5 Minutes", systemImage: "plus.circle")
                        }

                        Button {
                            AudioPlayerService.shared.extendSleepTimer(by: 15 * 60)
                            DesignTokens.Haptics.light()
                        } label: {
                            Label("+15 Minutes", systemImage: "plus.circle.fill")
                        }

                        Divider()

                        Button(role: .destructive) {
                            AudioPlayerService.shared.stopSleepTimer()
                            DesignTokens.Haptics.medium()
                        } label: {
                            Label("Turn Off Sleep Timer", systemImage: "moon.slash")
                        }
                    } else {
                        Button {
                            AudioPlayerService.shared.startSleepTimer(duration: 15 * 60)
                            DesignTokens.Haptics.selection()
                        } label: {
                            Label("15 Minutes", systemImage: "clock")
                        }

                        Button {
                            AudioPlayerService.shared.startSleepTimer(duration: 30 * 60)
                            DesignTokens.Haptics.selection()
                        } label: {
                            Label("30 Minutes", systemImage: "clock")
                        }

                        Button {
                            AudioPlayerService.shared.startSleepTimer(duration: 45 * 60)
                            DesignTokens.Haptics.selection()
                        } label: {
                            Label("45 Minutes", systemImage: "clock")
                        }

                        Button {
                            AudioPlayerService.shared.startSleepTimer(duration: 60 * 60)
                            DesignTokens.Haptics.selection()
                        } label: {
                            Label("60 Minutes", systemImage: "clock")
                        }

                        if let chapter = viewModel.currentChapter {
                            let remaining = max(1, chapter.end - viewModel.currentTime)
                            Button {
                                AudioPlayerService.shared.startSleepTimer(duration: remaining)
                                DesignTokens.Haptics.selection()
                            } label: {
                                Label("End of Chapter", systemImage: "moon.stars")
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                // AI Insights Pill
                GlassPillButton(
                    icon: "sparkles",
                    text: "AI Insights",
                    isActive: true,
                    activeColor: Color.appPrimary,
                    textColor: coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground,
                    action: { showAIInsights = true }
                )
            }

            // Tier 2: Utility Glass Icon Bar (Bookmarks, Chapters, Audio FX, AirPlay)
            HStack(spacing: 0) {
                // Bookmarks Menu
                Menu {
                    Button {
                        showAddBookmark = true
                    } label: {
                        Label("Add Bookmark", systemImage: "plus")
                    }
                    Button {
                        showBookmarksList = true
                    } label: {
                        Label("View Bookmarks", systemImage: "list.bullet")
                    }
                } label: {
                    GlassIconButton(
                        icon: viewModel.hasBookmarks ? "bookmark.fill" : "bookmark",
                        fill: viewModel.hasBookmarks,
                        size: .medium,
                        color: coverIsLight ? .black : .white,
                        action: {}
                    )
                    .allowsHitTesting(false)
                }

                Spacer()

                // Chapters List Button
                GlassIconButton(
                    icon: "list.bullet",
                    fill: false,
                    size: .medium,
                    color: coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground,
                    action: { showChapters = true }
                )
                .opacity(viewModel.chapters.isEmpty ? 0.3 : 1.0)
                .disabled(viewModel.chapters.isEmpty)

                Spacer()

                // Audio FX / Accessibility Button
                GlassIconButton(
                    icon: "waveform.path.badge.plus",
                    fill: false,
                    size: .medium,
                    color: coverIsLight ? .black : .white,
                    action: { showAudioAccessibilitySheet = true }
                )
                .accessibilityLabel("Audio & Hardware Accessibility")
                .contextMenu {
                    Section("Volume Boost") {
                        ForEach([1.0, 1.25, 1.5, 2.0] as [Double], id: \.self) { preset in
                            Button {
                                setVolumeBoost(preset)
                            } label: {
                                if abs(volumeBoost - preset) < 0.01 {
                                    Label(Self.boostLabel(preset), systemImage: "checkmark")
                                } else {
                                    Text(Self.boostLabel(preset))
                                }
                            }
                        }
                    }

                    Divider()

                    Button {
                        showAudioAccessibilitySheet = true
                    } label: {
                        Label("More Audio Settings…", systemImage: "slider.horizontal.3")
                    }
                }

                Spacer()

                // AirPlay Route Picker Button
                AirPlayButton(color: coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground, size: 40)
            }
        }
        .disabled(isUiLocked)
        .opacity(isUiLocked ? 0.4 : 1.0)
    }

    /// 1-tap pre-amp presets: normal (100%) through +6 dB (200%).
    private static func boostLabel(_ value: Double) -> String {
        let percent = Int((value * 100).rounded())
        return percent == 100 ? "100% (Normal)" : "\(percent)%"
    }

    private func setVolumeBoost(_ value: Double) {
        var s = AppState.shared.settings
        s.volumeBoost = value
        AppState.shared.updateSettings(s)
        AudioPlayerService.shared.applyAudioDSP()
        volumeBoost = value
        DesignTokens.Haptics.selection()
    }
}
