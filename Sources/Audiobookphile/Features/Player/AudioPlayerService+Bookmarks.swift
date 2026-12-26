import Foundation
#if canImport(OSLog)
import OSLog
#endif
import Observation
import SwiftUI
#if !SKIP && !os(Android)
import AVFoundation
import MediaPlayer
#if os(iOS)
import UIKit
import BackgroundTasks
import WidgetKit
#endif
#endif

extension AudioPlayerService {
    // MARK: - Bookmarks

    public func addBookmark(title: String, note: String? = nil) {
        guard let session = session else { return }
        let timePos = currentTime
        let bookmarkTitle = title.isEmpty ? "Bookmark at \(currentTime)" : title

        let temp = Bookmark(id: UUID().uuidString, userId: AppState.shared.currentUser?.id ?? "", libraryItemId: session.libraryItemId, timePos: timePos, title: bookmarkTitle, note: note, createdAt: Date())
        self.bookmarks.append(temp)
        self.bookmarks.sort(by: { $0.timePos < $1.timePos })

        Task {
            if let saved = await bookmarkManager.addBookmark(title: title, note: note, currentTime: timePos, libraryItemId: session.libraryItemId) {
                if let idx = self.bookmarks.firstIndex(where: { $0.id == temp.id }) {
                    self.bookmarks[idx] = saved
                } else {
                    self.bookmarks.append(saved)
                    self.bookmarks.sort(by: { $0.timePos < $1.timePos })
                }
            } else {
                self.bookmarks.removeAll(where: { $0.id == temp.id })
            }
        }
    }

    public func deleteBookmark(_ bookmark: Bookmark) {
        guard let session = session else { return }
        self.bookmarks.removeAll { $0.id == bookmark.id }
        Task {
            let success = await bookmarkManager.deleteBookmark(bookmark, libraryItemId: session.libraryItemId)
            if !success {
                self.bookmarks.append(bookmark)
                self.bookmarks.sort(by: { $0.timePos < $1.timePos })
            }
        }
    }

    public func updateBookmark(_ bookmark: Bookmark, title: String, note: String?) {
        guard let idx = self.bookmarks.firstIndex(where: { $0.id == bookmark.id }) else { return }
        let bookmarkTitle = title.isEmpty ? "Bookmark at \(formatBookmarkTime(bookmark.timePos))" : title
        let updated = Bookmark(
            id: bookmark.id,
            userId: bookmark.userId,
            libraryItemId: bookmark.libraryItemId,
            timePos: bookmark.timePos,
            title: bookmarkTitle,
            note: note,
            createdAt: bookmark.createdAt
        )
        self.bookmarks[idx] = updated

        Task {
            if let saved = await bookmarkManager.updateBookmark(bookmarkId: bookmark.id, title: bookmarkTitle, note: note, timePos: bookmark.timePos) {
                if let i = self.bookmarks.firstIndex(where: { $0.id == bookmark.id }) {
                    self.bookmarks[i] = saved
                }
            }
        }
    }

    private func formatBookmarkTime(_ time: TimeInterval) -> String {
        guard !time.isNaN && !time.isInfinite && time >= 0 else { return "0:00" }
        let totalSeconds = Int(time)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%d:%02d", minutes, seconds)
        }
    }
}
