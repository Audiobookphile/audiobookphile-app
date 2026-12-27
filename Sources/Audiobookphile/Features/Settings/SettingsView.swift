//
//  SettingsView.swift
//  Audiobookphile
//
//  App settings with Liquid Glass design.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

public struct SettingsView: View {
    @State var viewModel = SettingsViewModel()
    @Environment(\.dismiss) var dismiss
    @Environment(AppState.self) private var appState

    public init() {}

    private var trailingPlacement: ToolbarItemPlacement {
        #if os(iOS) || SKIP
        return .navigationBarTrailing
        #else
        return .primaryAction
        #endif
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                // Background
                FluidAuraBackground()

                ScrollView {
                    VStack(spacing: 24) {
                        // Quick Navigation Banner (Return to Library & Admin Dashboard)
                        SettingsQuickNavBanner()

                        // User section
                        if let user = appState.currentUser {
                            SettingsUserSection(user: user)
                            SettingsSecuritySection()
                        }

                        // Admin (visible to admins & root)
                        if let user = appState.currentUser, ["admin", "root"].contains(user.type) {
                            SettingsAdminSection()
                        }

                        // Storage usage vs the 1 GB free allowance
                        if appState.currentUser != nil {
                            SettingsStorageSection()
                        }

                        // Statistics & Insights
                        SettingsStatsSection(viewModel: viewModel)

                        // Playback settings
                        SettingsPlaybackSection(viewModel: viewModel)

                        // Audio & Hardware Accessibility
                        SettingsAudioAccessibilitySection(viewModel: viewModel)

                        // Network settings
                        SettingsNetworkSection(viewModel: viewModel)

                        // App settings
                        SettingsAppSection(viewModel: viewModel)

                        #if !SKIP && os(iOS)
                        // Diagnostics
                        SettingsDiagnosticsSection()
                        #endif

                        // Open Syndication & Feeds
                        SettingsSyndicationSection(viewModel: viewModel)

                        // About
                        SettingsAboutSection(viewModel: viewModel)

                        // Logout
                        SettingsLogoutButton(viewModel: viewModel)

                        Spacer(minLength: 100)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                }
            }
            .navigationTitle("Settings")
            #if os(iOS) || SKIP
            .navigationBarTitleDisplayMode(.large)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        appState.navigation.selectedTab = 0
                        dismiss()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                            Text("Library")
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(Color.appPrimary)
                }

                ToolbarItem(placement: trailingPlacement) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(Color.appPrimary)
                }
            }
            .task {
                await viewModel.loadStats(libraryId: appState.currentLibraryId)
            }
        }
    }
}

// MARK: - ViewModel

@Observable
@MainActor
public class SettingsViewModel {
    public var serverURL = ""

    // Bindings to AppState
    public var jumpForwardTime: Int {
        get { AppState.shared.settings.jumpForwardTime }
        set { 
            var s = AppState.shared.settings
            s.jumpForwardTime = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var jumpBackwardTime: Int {
        get { AppState.shared.settings.jumpBackwardsTime }
        set { 
            var s = AppState.shared.settings
            s.jumpBackwardsTime = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var defaultPlaybackSpeed: Double {
        get { AppState.shared.settings.defaultPlaybackSpeed }
        set { 
            var s = AppState.shared.settings
            s.defaultPlaybackSpeed = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var autoSleepTimer: Bool {
        get { AppState.shared.settings.sleepTimerAutoStart }
        set { 
            var s = AppState.shared.settings
            s.sleepTimerAutoStart = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var autoResume: Bool {
        get { AppState.shared.settings.autoResume }
        set { 
            var s = AppState.shared.settings
            s.autoResume = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var smartRewindEnabled: Bool {
        get { AppState.shared.settings.smartRewindEnabled }
        set {
            var s = AppState.shared.settings
            s.smartRewindEnabled = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var shakeToResetSleepTimer: Bool {
        get { AppState.shared.settings.shakeToResetSleepTimer }
        set {
            var s = AppState.shared.settings
            s.shakeToResetSleepTimer = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var perBookPlaybackSpeedEnabled: Bool {
        get { AppState.shared.settings.perBookPlaybackSpeedEnabled }
        set {
            var s = AppState.shared.settings
            s.perBookPlaybackSpeedEnabled = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var autoDownloadOnPlay: Bool {
        get { AppState.shared.settings.autoDownloadOnPlay }
        set {
            var s = AppState.shared.settings
            s.autoDownloadOnPlay = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var autoDeleteFinishedDownloads: Bool {
        get { AppState.shared.settings.autoDeleteFinishedDownloads }
        set {
            var s = AppState.shared.settings
            s.autoDeleteFinishedDownloads = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var hapticsEnabled: Bool {
        get { AppState.shared.settings.hapticsEnabled }
        set { 
            var s = AppState.shared.settings
            s.hapticsEnabled = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var lockOrientation: Bool {
        get { AppState.shared.settings.lockOrientation }
        set { 
            var s = AppState.shared.settings
            s.lockOrientation = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var crashReportingEnabled: Bool {
        get { AppState.shared.settings.crashReportingEnabled }
        set {
            var s = AppState.shared.settings
            s.crashReportingEnabled = newValue
            AppState.shared.updateSettings(s)
            TelemetryService.shared.isEnabled = newValue
        }
    }

    public var spokenAudioModeEnabled: Bool {
        get { AppState.shared.settings.spokenAudioModeEnabled }
        set { 
            var s = AppState.shared.settings
            s.spokenAudioModeEnabled = newValue
            AppState.shared.updateSettings(s)
            #if os(iOS)
            AudioPlayerService.shared.reconfigureAudioSession()
            #endif
        }
    }

    public var vocalBoostEnabled: Bool {
        get { AppState.shared.settings.vocalBoostEnabled }
        set { 
            var s = AppState.shared.settings
            s.vocalBoostEnabled = newValue
            AppState.shared.updateSettings(s)
            AudioPlayerService.shared.applyAudioDSP()
        }
    }

    public var volumeLevelerEnabled: Bool {
        get { AppState.shared.settings.volumeLevelerEnabled }
        set { 
            var s = AppState.shared.settings
            s.volumeLevelerEnabled = newValue
            AppState.shared.updateSettings(s)
            AudioPlayerService.shared.applyAudioDSP()
        }
    }

    public var volumeBoost: Double {
        get { AppState.shared.settings.volumeBoost }
        set {
            var s = AppState.shared.settings
            s.volumeBoost = newValue
            AppState.shared.updateSettings(s)
            AudioPlayerService.shared.applyAudioDSP()
        }
    }

    public var monoAudioEnabled: Bool {
        get { AppState.shared.settings.monoAudioEnabled }
        set { 
            var s = AppState.shared.settings
            s.monoAudioEnabled = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var highResAudioEnabled: Bool {
        get { AppState.shared.settings.highResAudioEnabled }
        set { 
            var s = AppState.shared.settings
            s.highResAudioEnabled = newValue
            AppState.shared.updateSettings(s)
            #if os(iOS)
            AudioPlayerService.shared.reconfigureAudioSession()
            #endif
            AudioPlayerService.shared.applyAudioDSP()
        }
    }

    public var lowCutFilterEnabled: Bool {
        get { AppState.shared.settings.lowCutFilterEnabled }
        set { 
            var s = AppState.shared.settings
            s.lowCutFilterEnabled = newValue
            AppState.shared.updateSettings(s)
            AudioPlayerService.shared.applyAudioDSP()
        }
    }

    public var deEsserEnabled: Bool {
        get { AppState.shared.settings.deEsserEnabled }
        set { 
            var s = AppState.shared.settings
            s.deEsserEnabled = newValue
            AppState.shared.updateSettings(s)
            AudioPlayerService.shared.applyAudioDSP()
        }
    }

    public var binauralReverbEnabled: Bool {
        get { AppState.shared.settings.binauralReverbEnabled }
        set {
            var s = AppState.shared.settings
            s.binauralReverbEnabled = newValue
            AppState.shared.updateSettings(s)
            AudioPlayerService.shared.applyAudioDSP()
        }
    }

    public var selectedTheme: String {
        get { 
            switch AppState.shared.settings.theme {
            case .dark: return "Dark"
            case .light: return "Light"
            case .system: return "System"
            }
        }
        set { 
            var s = AppState.shared.settings
            switch newValue {
            case "Dark": s.theme = .dark
            case "Light": s.theme = .light
            default: s.theme = .system
            }
            AppState.shared.updateSettings(s)
        }
    }

    public var streamingPolicy: StreamingPolicy {
        get { AppState.shared.settings.streamingPolicy }
        set {
            var s = AppState.shared.settings
            s.streamingPolicy = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var downloadPolicy: DownloadPolicy {
        get { AppState.shared.settings.downloadPolicy }
        set {
            var s = AppState.shared.settings
            s.downloadPolicy = newValue
            AppState.shared.updateSettings(s)
        }
    }

    public var libraryStats: LibraryStats?
    public var userStats: UserStatsData?
    public var isLoadingStats: Bool = false

    public func loadStats(libraryId: String?) async {
        guard let libraryId = libraryId else { return }
        isLoadingStats = true
        do {
            async let fetchLibraryStats = AudiobookphileAPI.shared.getLibraryStats(libraryId: libraryId)
            async let fetchUserStats = AudiobookphileAPI.shared.getUserStats()
            let (lStats, uStats) = try await (fetchLibraryStats, fetchUserStats)
            self.libraryStats = lStats
            self.userStats = uStats
        } catch {
            print("[SettingsViewModel] Error loading backend stats: \(error)")
        }
        isLoadingStats = false
    }

    public func saveJumpForwardTime(_ val: Int) {
        self.jumpForwardTime = val
    }

    public func saveJumpBackwardTime(_ val: Int) {
        self.jumpBackwardTime = val
    }

    public func saveDefaultPlaybackSpeed(_ val: Double) {
        self.defaultPlaybackSpeed = val
    }

    public func saveTheme(_ val: String) {
        self.selectedTheme = val
    }

    public func logout() {
        AppState.shared.logout()
    }
}
