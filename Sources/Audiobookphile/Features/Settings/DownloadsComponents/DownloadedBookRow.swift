//
//  DownloadedBookRow.swift
//  Audiobookphile
//
//  Completed-download row for DownloadsView.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Foundation
import Observation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Downloaded Book Row

public struct DownloadedBookRow: View {
    public let download: Download

    public init(download: Download) {
        self.download = download
    }

    public var body: some View {
        HStack(spacing: 16) {
            // Cover
            SmartAsyncImage(url: AppState.shared.getCoverURL(itemId: download.libraryItemId)) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.appPrimary.opacity(0.15))
                    .overlay {
                        Image(systemName: "book.fill")
                            .foregroundStyle(.white.opacity(0.3))
                    }
            }
            .frame(width: 45, height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 4) {
                Text(download.title)
                    .font(.headline)
                    .foregroundStyle(.white)

                Text(download.author)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))

                HStack(spacing: 6) {
                    if let duration = download.duration {
                        Image(systemName: "clock")
                            .font(.caption2)
                        let hours = Int(duration) / 3600
                        let minutes = (Int(duration) % 3600) / 60
                        Text("\(hours)h \(minutes)m")
                            .font(.caption)

                        Text("•")
                    }

                    Text(ByteCountFormatter.string(fromByteCount: download.totalSize, countStyle: .file))
                        .font(.caption)
                }
                .foregroundStyle(.white.opacity(0.5))
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.3))
        }
        .padding(.vertical, 4)
    }
}
