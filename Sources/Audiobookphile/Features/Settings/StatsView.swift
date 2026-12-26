//
//  StatsView.swift
//  Audiobookphile
//
//  Rich listening statistics and library analytics backed by the Supabase Edge API.
//  Section components live in Features/Stats/Components/.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI

public struct StatsView: View {
    @Environment(AppState.self) private var appState

    @State private var selectedTab: StatsTab = .myListening
    @State private var libraryStats: LibraryStats?
    @State private var userStats: UserStatsData?
    @State private var isLoading = true
    @State private var errorMessage: String?

    enum StatsTab: String, CaseIterable, Identifiable {
        case myListening = "My Listening"
        case libraryOverview = "Library Catalog"
        var id: String { rawValue }
    }

    public init() {}

    public var body: some View {
        ZStack {
            FluidAuraBackground()

            ScrollView {
                VStack(spacing: 20) {
                    // Header
                    StatsHeaderSection()

                    // Segmented Mode Switcher
                    Picker("Stats View", selection: $selectedTab) {
                        ForEach(StatsTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.regular)
                    .tint(.appPrimary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)

                    if isLoading && libraryStats == nil && userStats == nil {
                        StatsLoadingSkeleton()
                    } else if let error = errorMessage, libraryStats == nil && userStats == nil {
                        StatsErrorView(message: error) {
                            Task { await loadStats() }
                        }
                    } else if selectedTab == .myListening {
                        if userStats != nil {
                            myListeningContent
                        } else if let error = errorMessage {
                            StatsErrorView(message: error) {
                                Task { await loadStats() }
                            }
                        } else {
                            StatsUnavailableView(message: "No listening activity yet.") {
                                Task { await loadStats() }
                            }
                        }
                    } else {
                        if libraryStats != nil {
                            libraryOverviewContent
                        } else if let error = errorMessage {
                            StatsErrorView(message: error) {
                                Task { await loadStats() }
                            }
                        } else {
                            StatsUnavailableView(message: "No library stats available yet.") {
                                Task { await loadStats() }
                            }
                        }
                    }

                    Spacer(minLength: 60)
                }
                .padding(.horizontal, 16)
            }
            #if os(iOS) || SKIP
            .refreshable {
                await loadStats()
            }
            #endif
        }
        .navigationTitle("Stats")
        #if os(iOS) || SKIP
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            await loadStats()
        }
    }

    // MARK: - My Listening Tab

    @ViewBuilder
    private var myListeningContent: some View {
        // Empty (not fabricated) stats keep the layout stable if the user has
        // no listening history yet.
        let stats = userStats ?? UserStatsData(mediaProgress: [], recentSessions: [])
        let streak = calculateStreak(sessions: stats.recentSessions)
        let totalSeconds = calculateTotalListeningSeconds(sessions: stats.recentSessions, progress: stats.mediaProgress)
        let finishedCount = stats.mediaProgress.filter { $0.isFinished == true }.count
        let weeklyActivity = calculateWeeklyActivity(sessions: stats.recentSessions)

        VStack(spacing: 20) {
            // Hero Streak & Time Card
            StatsHeroStreakCard(streak: streak, totalSeconds: totalSeconds, finishedCount: finishedCount)

            // Weekly Listening Bar Chart
            StatsWeeklyActivityCard(weeklyActivity: weeklyActivity)

            // In Progress Audiobooks
            let inProgress = stats.mediaProgress.filter { !($0.isFinished ?? false) }
            if !inProgress.isEmpty {
                StatsInProgressSection(inProgress: inProgress)
            }

            // Recent Listening Sessions
            if !stats.recentSessions.isEmpty {
                StatsRecentSessionsSection(sessions: stats.recentSessions)
            }
        }
    }

    // MARK: - Library Catalog Tab

    @ViewBuilder
    private var libraryOverviewContent: some View {
        if let stats = libraryStats {
            StatsLibraryOverviewContent(stats: stats)
        }
    }

    // MARK: - Data Calculations

    public struct DayActivity: Identifiable, Sendable {
        public let id: String
        public let weekday: String
        public let minutes: Int
        public let isToday: Bool
    }

    private func calculateStreak(sessions: [PlaybackSessionRow]) -> Int {
        return ListeningStreakCalculator.calculateStreak(sessions: sessions)
    }

    private func calculateTotalListeningSeconds(sessions: [PlaybackSessionRow], progress: [MediaProgressRow]) -> TimeInterval {
        let sessionSeconds = sessions.compactMap(\.timeListening).reduce(0, +)
        if sessionSeconds > 0 {
            return sessionSeconds
        }
        // Fallback estimate from progress
        return progress.reduce(0) { total, p in
            total + ((p.progress ?? 0) * (p.duration ?? 0))
        }
    }

    private func calculateWeeklyActivity(sessions: [PlaybackSessionRow]) -> [DayActivity] {
        let calendar = Calendar.current
        let today = Date()
        let formatter = Formatters.isoDay
        let dayFormatter = Formatters.weekdayShort

        var minutesByDate: [String: Int] = [:]
        for session in sessions {
            guard let time = session.timeListening, time > 0 else { continue }
            let key: String
            if let dateStr = session.sessionDate, !dateStr.isEmpty {
                key = dateStr
            } else if let date = session.updatedAt {
                key = formatter.string(from: date)
            } else {
                continue
            }
            minutesByDate[key, default: 0] += Int(time / 60)
        }

        var result: [DayActivity] = []
        for offset in (0..<7).reversed() {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let key = formatter.string(from: date)
            let mins = minutesByDate[key] ?? 0
            let weekday = dayFormatter.string(from: date).prefix(1)
            result.append(DayActivity(
                id: key,
                weekday: String(weekday),
                minutes: mins,
                isToday: offset == 0
            ))
        }
        return result
    }

    // MARK: - Data Loading

    private func loadStats() async {
        isLoading = true
        errorMessage = nil

        guard appState.isAuthenticated else {
            libraryStats = nil
            userStats = nil
            errorMessage = "Connect to your server to see listening stats."
            isLoading = false
            return
        }

        var lastError: Error?

        if let libraryId = appState.currentLibraryId {
            do {
                self.libraryStats = try await AudiobookphileAPI.shared.getLibraryStats(libraryId: libraryId)
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                print("[StatsView] Failed to fetch live library stats: \(error)")
                lastError = error
            }
        }

        do {
            self.userStats = try await AudiobookphileAPI.shared.getUserStats()
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            print("[StatsView] Failed to fetch live user stats: \(error)")
            lastError = error
        }

        if libraryStats == nil && userStats == nil {
            errorMessage = lastError?.localizedDescription ?? "No listening stats available yet."
        }

        isLoading = false
    }
}
