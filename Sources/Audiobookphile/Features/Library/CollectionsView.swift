import SwiftUI

public struct CollectionsView: View {
    public enum CollectionType: String, CaseIterable, Equatable {
        case series = "Series"
        case collections = "Collections"
        case playlists = "Playlists"
    }

    @State private var selectedType: CollectionType = .collections
    @State private var viewModel = CollectionsViewModel()
    @Environment(AppState.self) private var appState

    public init() {}

    public var body: some View {
        ZStack {
            FluidAuraBackground()

            if viewModel.isLoading && viewModel.series.isEmpty && viewModel.collections.isEmpty && viewModel.playlists.isEmpty {
                CollectionsSkeletonView()
            } else {
                CollectionListView(
                    type: selectedType,
                    series: viewModel.series,
                    collections: viewModel.collections,
                    playlists: viewModel.playlists,
                    libraryId: appState.currentLibraryId
                )
            }
        }
        .audiobookphileNavigationToolbar(title: "Collections")
        #if os(iOS) || SKIP
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            await viewModel.refresh(libraryId: appState.currentLibraryId, isAuthenticated: appState.isAuthenticated, type: selectedType)
        }
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Collection Type", selection: $selectedType) {
                    Text("Series").tag(CollectionType.series)
                    Text("Collections").tag(CollectionType.collections)
                    Text("Playlists").tag(CollectionType.playlists)
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                .tint(.appPrimary)
            }
        }
        .task(id: CollectionLoadTrigger(
            libraryId: appState.currentLibraryId,
            isAuthenticated: appState.isAuthenticated,
            authResolved: !appState.isLoading,
            type: selectedType
        )) {
            guard !appState.isLoading, appState.isAuthenticated else { return }
            await viewModel.loadData(
                libraryId: appState.currentLibraryId,
                isAuthenticated: appState.isAuthenticated,
                type: selectedType
            )
        }
    }
}
