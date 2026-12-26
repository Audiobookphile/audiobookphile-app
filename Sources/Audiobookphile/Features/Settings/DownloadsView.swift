//
//  DownloadsView.swift
//  Audiobookphile
//
//  Downloads management composition root: state, navigation and list wiring.
//  Focused components live in Features/Settings/DownloadsComponents/.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Foundation
import Observation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct DownloadsView: View {
    var downloadService = DownloadService.shared
    @State var selectedBook: Book?
    @State var showClearConfirmation = false

    public init() {}

    public var body: some View {
        ZStack {
            FluidAuraBackground()

            if downloadService.downloads.isEmpty {
                emptyState
            } else {
                downloadsList
            }
        }
        .audiobookphileNavigationToolbar(title: "Downloads")
        .sheet(item: $selectedBook) { book in
            BookDetailView(book: book)
        }
        .confirmationDialog(
            "Clear Completed Downloads?",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete All Completed Downloads", role: .destructive) {
                downloadService.deleteAllCompletedDownloads()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will remove all downloaded audio files from this device to free up storage space. Your listening progress will remain saved.")
        }
    }

    // MARK: - Views

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)

            Text("No downloads yet")
                .font(.title3)
                .foregroundStyle(.primary)

            Text("Downloaded audiobooks and episodes will appear here for offline listening.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }

    private var pendingDownloads: [Download] {
        downloadService.downloads.filter { $0.status != .completed }
    }

    private var completedDownloads: [Download] {
        downloadService.downloads.filter { $0.status == .completed }
    }

    @ViewBuilder
    private func pendingDownloadRow(_ download: Download) -> some View {
        let isDownloading = download.status == .downloading
        let isPaused = download.status == .paused
        if isDownloading || isPaused {
            ActiveDownloadRow(download: download)
        } else {
            QueueRow(download: download)
        }
    }

    private var downloadsList: some View {
        List {
            // Offline Storage Overview
            Section {
                HStack(spacing: 14) {
                    Circle()
                        .fill(Color.appPrimary.opacity(0.15))
                        .frame(width: 44, height: 44)
                        .overlay {
                            Image(systemName: "internaldrive.fill")
                                .font(.title3)
                                .foregroundStyle(Color.appPrimary)
                        }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Offline Storage")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("\(ByteCountFormatter.string(fromByteCount: downloadService.totalDownloadedBytes, countStyle: .file)) • \(completedDownloads.count) \(completedDownloads.count == 1 ? "Audiobook" : "Audiobooks")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !completedDownloads.isEmpty {
                        Button(role: .destructive) {
                            showClearConfirmation = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trash")
                                Text("Clear")
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.red.opacity(0.12))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowBackground(DesignTokens.Color.surface.opacity(0.5))

            // Active Downloads
            if !pendingDownloads.isEmpty {
                Section {
                    ForEach(pendingDownloads) { download in
                        pendingDownloadRow(download)
                    }
                } header: {
                    Text("Downloading")
                        .foregroundStyle(Color.appPrimary)
                }
                .listRowBackground(DesignTokens.Color.surface.opacity(0.5))
            }

            // Completed Downloads
            Section {
                ForEach(completedDownloads) { download in
                    DownloadedBookRow(download: download)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            #if os(iOS) && !SKIP
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            #endif
                            let book = Book(
                                id: download.libraryItemId,
                                title: download.title,
                                author: download.author,
                                duration: download.duration
                            )
                            selectedBook = book
                        }
                }
                .onDelete { indexSet in
                    deleteDownloads(at: indexSet)
                }
            } header: {
                Text("Downloaded")
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(DesignTokens.Color.surface.opacity(0.5))

            // Bottom clearance for floating MiniPlayer
            Section {
                Color.clear
                    .frame(height: 80)
                    .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Actions

    private func deleteDownloads(at offsets: IndexSet) {
        let completed = downloadService.downloads.filter { $0.status == .completed }
        offsets.forEach { index in
            let download = completed[index]
            try? downloadService.deleteDownload(bookId: download.libraryItemId)
        }
    }
}
