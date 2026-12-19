//
//  AudioPlayerView.swift
//  Audiobookphile
//
//  Full-screen audio player with bleeding-edge Liquid Glass design.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation
#if os(iOS) && !SKIP
import UIKit
#endif

public struct AudioPlayerView: View {
    @State var viewModel: AudioPlayerViewModel
    var proMotion = ProMotionManager.shared
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State var showChapters = false
    @State var showSleepTimer = false
    @State var showPlaybackSpeedSheet = false
    @State var showCarMode = false
    @State var showMoreMenu = false
    @State var showPlaybackQueue = false
    @State var isUiLocked = false
    @State var showBookmarksList = false
    @State var showAddBookmark = false
    @State var showAudioAccessibilitySheet = false
    @State var showAIInsights = false
    @State var newBookmarkTitle = ""
    @State var newBookmarkNote = ""
    @State var isAnimatingBackground = false
    @State var isRetrying = false
    @State var sleepTimerToast: String?

    @State var colorLoader = DynamicColorLoader()

    private var coverIsLight: Bool {
        colorScheme != .dark || colorLoader.isLight
    }

    private var coverURL: URL? {
        appState.getCoverURL(itemId: viewModel.session.libraryItemId)
    }

    public init(session: PlaybackSession) {
        _viewModel = State(wrappedValue: AudioPlayerViewModel(session: session))
    }

    public var body: some View {
        ZStack {
            // Background
            backgroundLayer

            // Full-screen player
            fullscreenPlayer

            // Playback failure overlay. Without this, a book whose audio
            // files are gone presented a normal-looking player that silently
            // never played — effectively a black screen.
            if let playbackError = AudioPlayerService.shared.playbackError {
                playbackFailureView(playbackError)
            }

            // OLED Night Dimming overlay — subtly darkens the player when
            // the sleep timer is active and the user has enabled dimming.
            if appState.settings.sleepTimerDimScreenEnabled && AudioPlayerService.shared.isSleepTimerActive {
                Color.black
                    .opacity(0.55)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .animation(.easeInOut(duration: 1.2), value: AudioPlayerService.shared.isSleepTimerActive)
            }

            // Sleep timer shake reset toast
            if let toast = sleepTimerToast {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "moon.fill")
                            .foregroundStyle(Color.appPrimary)
                        Text(toast)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 0.5))
                    .shadow(radius: 10)
                    .padding(.bottom, 120)
                }
                .transition(.opacity.combined(with: .scale))
            }
        }
        #if os(iOS) && !SKIP
        .fullScreenCover(isPresented: $showCarMode) {
            CarModeView(viewModel: viewModel)
        }
        #else
        .sheet(isPresented: $showCarMode) {
            CarModeView(viewModel: viewModel)
        }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: .deviceDidShakeNotification)) { _ in
            handleShake()
        }
        .applyToolbarAdapters(isLight: colorLoader.isLight, isHidden: isUiLocked)
        .optimizedForProMotion()
        .alert("Add Bookmark", isPresented: $showAddBookmark) {
            TextField("Bookmark Title (Optional)", text: $newBookmarkTitle)
            TextField("Notes & Commentary (Optional)", text: $newBookmarkNote)
            Button("Cancel", role: .cancel) {
                newBookmarkTitle = ""
                newBookmarkNote = ""
            }
            Button("Save") {
                let note = newBookmarkNote.trimmingCharacters(in: .whitespacesAndNewlines)
                viewModel.addBookmark(title: newBookmarkTitle, note: note.isEmpty ? nil : note)
                newBookmarkTitle = ""
                newBookmarkNote = ""
            }
        }
        .sheet(isPresented: $showBookmarksList) {
            BookmarksListView(viewModel: viewModel)
        }
        .sheet(isPresented: $showChapters) {
            ChapterSelectionView(
                chapters: viewModel.chapters,
                currentChapter: viewModel.currentChapter,
                currentTime: viewModel.currentTime,
                bookTitle: viewModel.title,
                bookAuthor: viewModel.author,
                onSelect: { chapter in
                    viewModel.seek(to: chapter.start)
                    showChapters = false
                }
            )
        }
        .sheet(isPresented: $showSleepTimer) {
            SleepTimerView(
                onSetTimer: { duration in
                    if let duration = duration {
                        AudioPlayerService.shared.startSleepTimer(duration: duration)
                    } else {
                        AudioPlayerService.shared.stopSleepTimer()
                    }
                },
                onSetEndOfChapter: {
                    if let chapter = viewModel.currentChapter {
                        let remaining = chapter.end - viewModel.currentTime
                        if remaining > 0 {
                            AudioPlayerService.shared.startSleepTimer(duration: remaining)
                        }
                    }
                },
                onSetEndOfTrack: {
                    let remaining = viewModel.duration - viewModel.currentTime
                    if remaining > 0 {
                        AudioPlayerService.shared.startSleepTimer(duration: remaining)
                    }
                }
            )
        }
        .sheet(isPresented: $showAudioAccessibilitySheet) {
            AudioAccessibilityQuickSheet()
        }
        .sheet(isPresented: $showAIInsights) {
            PlayerAIInsightsSheet(
                bookId: viewModel.session.libraryItemId,
                bookTitle: viewModel.title,
                bookAuthor: viewModel.author
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showPlaybackQueue) {
            PlaybackQueueSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showPlaybackSpeedSheet) {
            PlaybackSpeedSheet(viewModel: viewModel)
        }
        .confirmationDialog("Player Options", isPresented: $showMoreMenu, titleVisibility: .visible) {
            Button("Car Mode") { showCarMode = true }
            Button("Go to Sleep Timer") { showSleepTimer = true }
            Button("Playback Speed (\(String(format: "%.2f×", viewModel.playbackRate)))") { showPlaybackSpeedSheet = true }
            Button("View Chapters") { showChapters = true }
            Button("Playback Queue (\(AudioPlayerService.shared.playbackQueue.count))") { showPlaybackQueue = true }
            Button("Add Bookmark") { showAddBookmark = true }
            Button("View Bookmarks") { showBookmarksList = true }
            Button("Audio & Accessibility") { showAudioAccessibilitySheet = true }
            Button("Cancel", role: .cancel) {}
        }
        .task(id: coverURL) {
            if let url = coverURL {
                await colorLoader.loadColor(from: url)
            }
        }
    }

    /// Full-screen failure card shown when audio tracks fail to load after
    /// retries (e.g. the book's files are missing from storage).
    private func playbackFailureView(_ error: Error) -> some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.appPrimary)
                Text("Playback Unavailable")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(DesignTokens.Color.foreground)
                Text(error.localizedDescription)
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Color.foreground.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
                VStack(spacing: 10) {
                    Button {
                        AudioPlayerService.shared.retryCurrentTrack()
                    } label: {
                        Text("Try Again")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .background(Color.appPrimary)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    Button {
                        AudioPlayerService.shared.playbackError = nil
                        dismiss()
                    } label: {
                        Text("Close Player")
                            .font(.subheadline)
                            .foregroundStyle(DesignTokens.Color.foreground.opacity(0.7))
                    }
                }
                .padding(.top, 8)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(DesignTokens.Color.surface.opacity(0.95))
            )
            .padding(.horizontal, 40)
        }
    }

    private var backgroundLayer: some View {
        ZStack {
            // Radiant Liquid Glass base with dynamic artwork-extracted aura
            FluidAuraBackground(
                baseColor: colorLoader.isLoaded ? colorLoader.backgroundColor.opacity(0.35) : nil,
                accentColors: colorLoader.isLoaded ? colorLoader.gradientColors : nil
            )
            .animation(.easeInOut(duration: 0.8), value: colorLoader.backgroundColor)

            // Dynamic cover art glow
            if let url = coverURL {
                GeometryReader { proxy in
                    SmartAsyncImage(url: url, maxPixelSize: CoverDecodeBudget.standard) { image in
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width * 1.5, height: proxy.size.height * 1.5)
                            .blur(radius: 100, opaque: false)
                            .opacity(colorScheme == .dark ? 0.75 : 0.35)
                            .scaleEffect(isAnimatingBackground ? 1.1 : 1.0)
                            .rotationEffect(.degrees(isAnimatingBackground ? 10 : -10))
                            .offset(x: isAnimatingBackground ? -20 : 20, y: isAnimatingBackground ? -20 : 20)
                    } placeholder: {
                        EmptyView()
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                }
            }

            // Blend overlay to ensure text is readable while honoring theme
            LinearGradient(
                colors: [
                    colorScheme == .dark ? DesignTokens.Color.surface.opacity(0.25) : Color.white.opacity(0.6),
                    colorScheme == .dark ? DesignTokens.Color.background.opacity(0.55) : Color(red: 250/255, green: 249/255, blue: 246/255).opacity(0.7)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(AccessibilitySettings.ambient(.easeInOut(duration: 15).repeatForever(autoreverses: true))) {
                isAnimatingBackground = true
            }
        }
    }

    private var fullscreenPlayer: some View {
        VStack(spacing: 0) {
            // Top bar
            topBar
                .padding(.top, 12)

            Spacer()

            // Cover art
            PlayerCoverArtView(
                viewModel: viewModel,
                coverURL: coverURL,
                backgroundColor: colorLoader.backgroundColor
            )
                .padding(.vertical, 20)

            // Hardware vDSP Audio Spectrum Visualizer
            VDSPAudioVisualizer(
                isPlaying: viewModel.isPlaying,
                color: coverIsLight ? DesignTokens.Color.background : (colorLoader.isLoaded ? colorLoader.backgroundColor : Color.appPrimary)
            )
                .padding(.bottom, 12)

            // Title and author
            titleSection
                .padding(.horizontal, 24)

            // Partial-availability notice: some tracks could not be resolved
            // in storage, so content will skip over missing chapters.
            if let missing = viewModel.session.missingTrackCount, missing > 0 {
                Label(
                    "\(missing) track\(missing == 1 ? "" : "s") unavailable — some content may be skipped",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.footnote)
                .foregroundStyle(Color.appPrimary)
                .padding(.horizontal, 24)
                .padding(.top, 8)
            }

            Spacer()

            // Playback controls
            VStack(spacing: 24) {
                PlayerQuickActionsView(
                    viewModel: viewModel,
                    coverIsLight: coverIsLight,
                    isUiLocked: isUiLocked,
                    showAddBookmark: $showAddBookmark,
                    showBookmarksList: $showBookmarksList,
                    showSleepTimer: $showSleepTimer,
                    showPlaybackSpeedSheet: $showPlaybackSpeedSheet,
                    showAudioAccessibilitySheet: $showAudioAccessibilitySheet,
                    showChapters: $showChapters,
                    showAIInsights: $showAIInsights
                )
                    .padding(.horizontal, 20)

                PlaybackScrubberView(
                    viewModel: viewModel,
                    coverIsLight: coverIsLight,
                    isUiLocked: isUiLocked,
                    tintColor: colorLoader.isLoaded ? colorLoader.backgroundColor : nil
                )
                    .padding(.horizontal, 24)

                PlaybackControlsView(
                    viewModel: viewModel,
                    coverIsLight: coverIsLight,
                    isUiLocked: isUiLocked
                )
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.title2)
                    .foregroundStyle(coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground)
            }
            .accessibilityLabel("Close Player")

            Spacer()

            Button {
                showCarMode = true
            } label: {
                Image(systemName: "car.fill")
                    .font(.title2)
                    .foregroundStyle(coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground)
            }
            .accessibilityLabel("Car Mode")
            .padding(.trailing, 16)

            Button {
                withAnimation {
                    isUiLocked.toggle()
                }
            } label: {
                Image(systemName: isUiLocked ? "lock.fill" : "lock.open")
                    .font(.title2)
                    .foregroundStyle(isUiLocked ? Color.appPrimary : (coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground))
            }
            .accessibilityLabel(isUiLocked ? "Unlock Controls" : "Lock Controls")
            .padding(.trailing, 16)

            Button {
                showMoreMenu = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(.title2)
                    .foregroundStyle(coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground)
            }
            .accessibilityLabel("More Options")
        }
        .padding(.horizontal, 24)
    }


    private var titleSection: some View {
        VStack(spacing: 6) {
            Text(viewModel.title)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Text(viewModel.author)
                .font(.subheadline)
                .foregroundStyle((coverIsLight ? DesignTokens.Color.background : DesignTokens.Color.foreground).opacity(0.75))
                .multilineTextAlignment(.center)
                .lineLimit(1)

            if !viewModel.chapters.isEmpty {
                Button {
                    #if !SKIP && os(iOS)
                    UISelectionFeedbackGenerator().selectionChanged()
                    #endif
                    showChapters = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 10, weight: .bold))
                        Text(viewModel.currentChapterTitle.isEmpty ? "Chapters" : viewModel.currentChapterTitle)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .opacity(0.6)
                    }
                    .foregroundStyle(coverIsLight ? DesignTokens.Color.background.opacity(0.85) : Color.white.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(coverIsLight ? Color.black.opacity(0.06) : Color.white.opacity(0.12))
                    )
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }

    private func handleShake() {
        guard appState.settings.shakeToResetSleepTimer else { return }
        if AudioPlayerService.shared.isSleepTimerActive {
            #if !SKIP && os(iOS)
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            #endif
            AudioPlayerService.shared.extendSleepTimer(by: 300)
            withAnimation {
                sleepTimerToast = "Sleep Timer Extended (+5m)"
            }
            Task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                withAnimation {
                    sleepTimerToast = nil
                }
            }
        }
    }

}

// MARK: - Audio Equalizer Preset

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

// MARK: - Audio Accessibility Quick Sheet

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
