//
//  CollectionsViewModel.swift
//  Audiobookphile
//
//  Manages the state and API calls for the Collections tab.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

@Observable
@MainActor
public class CollectionsViewModel {
    public var series: [SeriesSummary] = []
    public var collections: [CollectionSummary] = []
    public var playlists: [PlaylistSummary] = []

    public var isLoading: Bool = false
    public var error: Error?

    public init() {}

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        let nsError = error as NSError
        return nsError.domain == "NSURLErrorDomain" && nsError.code == -999
    }

    public func loadData(libraryId: String?, isAuthenticated: Bool, type: CollectionsView.CollectionType) async {
        isLoading = true
        error = nil

        // Never invent demo collections/playlists in the live app: while the
        // session is restoring or signed out, the tab stays empty.
        guard isAuthenticated, let libId = libraryId else {
            isLoading = false
            return
        }

        do {
            switch type {
            case .series:
                if series.isEmpty {
                    let response = try await LiveLibraryService().fetchSeries(libraryId: libId, page: 0, sort: "name")
                    self.series = response.results
                }
            case .collections:
                if collections.isEmpty {
                    let res = try await AudiobookphileAPI.shared.getLibraryCollections(libraryId: libId)
                    self.collections = res.results
                }
            case .playlists:
                if playlists.isEmpty {
                    let res = try await AudiobookphileAPI.shared.getLibraryPlaylists(libraryId: libId)
                    self.playlists = res.results
                }
            }
        } catch {
            if !Task.isCancelled && !isCancellation(error) {
                print("[CollectionsViewModel] Failed to fetch \(type.rawValue): \(error)")
                self.error = error
            }
        }

        isLoading = false
    }

    public func refresh(libraryId: String?, isAuthenticated: Bool, type: CollectionsView.CollectionType) async {
        switch type {
        case .series:
            series = []
        case .collections:
            collections = []
        case .playlists:
            playlists = []
        }

        await loadData(libraryId: libraryId, isAuthenticated: isAuthenticated, type: type)
    }
}

public struct CollectionLoadTrigger: Equatable {
    public let libraryId: String?
    public let isAuthenticated: Bool
    public let authResolved: Bool
    public let type: CollectionsView.CollectionType

    public init(libraryId: String?, isAuthenticated: Bool, authResolved: Bool, type: CollectionsView.CollectionType) {
        self.libraryId = libraryId
        self.isAuthenticated = isAuthenticated
        self.authResolved = authResolved
        self.type = type
    }
}
