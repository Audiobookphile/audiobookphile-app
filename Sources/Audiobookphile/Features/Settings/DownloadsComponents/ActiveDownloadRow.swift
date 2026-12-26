//
//  ActiveDownloadRow.swift
//  Audiobookphile
//
//  In-progress/paused download row for DownloadsView.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Foundation
import Observation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Active Download Row

public struct ActiveDownloadRow: View {
    public let download: Download

    public init(download: Download) {
        self.download = download
    }

    public var body: some View {
        HStack(spacing: 12) {
            // Cover
            SmartAsyncImage(url: AppState.shared.getCoverURL(itemId: download.libraryItemId)) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                    .overlay {
                        Image(systemName: "book.closed")
                            .foregroundStyle(.white.opacity(0.3))
                    }
            }
            .frame(width: 40, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 6) {
                Text(download.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                ProgressView(value: download.progress)
                    .tint(download.status == .paused ? .gray : .appPrimary)

                HStack {
                    Text(download.status == .paused ? "Paused" : "\(Int(download.progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(download.status == .paused ? .gray : Color.appPrimary)

                    Spacer()

                    Text(ByteCountFormatter.string(fromByteCount: download.totalSize, countStyle: .file))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.5))
                }
            }

            if download.status == .paused {
                Button {
                    DownloadService.shared.resumeDownload(bookId: download.libraryItemId)
                } label: {
                    Image(systemName: "play.circle.fill")
                        .foregroundStyle(.white.opacity(0.8))
                        .font(.title2)
                }
            } else {
                Button {
                    DownloadService.shared.pauseDownload(bookId: download.libraryItemId)
                } label: {
                    Image(systemName: "pause.circle.fill")
                        .foregroundStyle(.white.opacity(0.8))
                        .font(.title2)
                        .applyConnectPulseEffect(isAnimating: download.status == .downloading)
                }
            }

            Button {
                DownloadService.shared.cancelDownload(bookId: download.libraryItemId)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .padding(.vertical, 8)
    }
}
