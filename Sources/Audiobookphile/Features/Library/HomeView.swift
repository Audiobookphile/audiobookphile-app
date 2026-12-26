import SwiftUI

public struct HomeView: View {
    @State var viewModel = BookshelfViewModel()
    @Environment(AppState.self) private var appState
    @State var scrollOffset: CGFloat = 0
    @State var selectedBookForDetails: Book?
    @State private var showStatsSheet = false

    public init() {}

    public var body: some View {
        ZStack {
            // Background
            backgroundLayer

            if viewModel.books.isEmpty && viewModel.continueListening.isEmpty && (appState.isLoading || (appState.isAuthenticated && viewModel.isLoading)) {
                // Cold-start with nothing cached yet: shimmering skeleton
                // matching the real layout (pure placeholder shapes, no fake
                // cover art). With a cached snapshot the books are already in
                // the view model (sync preload), so this is skipped.
                HomeSkeletonView()
            } else if !appState.isAuthenticated {
                EmptyLibraryView()
            } else if !viewModel.isLoading && viewModel.books.isEmpty && viewModel.continueListening.isEmpty {
                // Truly empty after load completed
                EmptyLibraryView()
            } else {
                ScrollView {
                    VStack(spacing: 28) {
                        // Daily Listening Streak Milestone Banner
                        if viewModel.listeningStreak > 0 {
                            ListeningStreakBanner(streak: viewModel.listeningStreak) {
                                showStatsSheet = true
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                        }

                        // Continue Listening
                        if !viewModel.continueListening.isEmpty {
                            continueListeningSection
                                .padding(.top, viewModel.listeningStreak > 0 ? 0 : 16)
                        }

                        // Recently Added
                        recentlyAddedSection
                            .padding(.top, viewModel.continueListening.isEmpty ? 16 : 0)

                        // Continue Series
                        if !viewModel.continueSeries.isEmpty {
                            continueSeriesSection
                        }
                        
                        Spacer().frame(height: 100) // Bottom padding
                    }
                }
                #if os(iOS) || SKIP
                .refreshable {
                    await viewModel.refresh(libraryId: appState.currentLibraryId, isAuthenticated: appState.isAuthenticated)
                }
                #endif
            }
        }
        .audiobookphileNavigationToolbar(title: "Home")
        .navigationDestination(item: $selectedBookForDetails) { book in
            BookDetailView(book: book)
        }
        .sheet(isPresented: $showStatsSheet) {
            NavigationStack {
                StatsView()
            }
        }
        .task(id: LibraryLoadTrigger(libraryId: appState.currentLibraryId, isAuthenticated: appState.isAuthenticated, authResolved: !appState.isLoading)) {
            guard !appState.isLoading else { return }
            await viewModel.loadLibrary(libraryId: appState.currentLibraryId, isAuthenticated: appState.isAuthenticated)
        }
    }

    private var backgroundLayer: some View {
        FluidAuraBackground()
    }


    private var continueListeningSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Continue Listening")
                .font(.title3)
                .fontWeight(.bold)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(viewModel.continueListening) { book in
                        ContinueListeningCard(book: book) {
                            selectedBookForDetails = book
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private var recentlyAddedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recently Added")
                .font(.title3)
                .fontWeight(.bold)
                .foregroundStyle(Color.textPrimary)
                .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    if viewModel.books.isEmpty {
                        ForEach(0..<3, id: \.self) { _ in
                            BookCardSkeleton()
                                .frame(width: 140)
                                .shimmer()
                        }
                    } else {
                        // Show first 5 books as "Recently Added"
                        ForEach(viewModel.books.prefix(5)) { book in
                            BookCard(book: book, aspectRatio: 1.0) {
                                selectedBookForDetails = book
                            }
                            .frame(width: 140)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    private var continueSeriesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "books.vertical.fill")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                Text("Continue Series")
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundStyle(Color.textPrimary)
            }
            .padding(.horizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(viewModel.continueSeries) { book in
                        VStack(alignment: .leading, spacing: 6) {
                            if let series = book.seriesName, !series.isEmpty {
                                HStack(spacing: 4) {
                                    Text(series.uppercased())
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Color.accentColor)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule()
                                        .fill(Color.accentColor.opacity(0.12))
                                )
                                .frame(maxWidth: 140, alignment: .leading)
                            }

                            BookCard(book: book, aspectRatio: 1.0) {
                                selectedBookForDetails = book
                            }
                            .frame(width: 140)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    // MARK: - Skeleton Loading State (Cold Start)


}
