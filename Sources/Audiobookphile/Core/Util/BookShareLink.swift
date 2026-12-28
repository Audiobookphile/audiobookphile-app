//
//  BookShareLink.swift
//  Audiobookphile
//
//  Single source of truth for the web URL that identifies a library item, plus
//  a cross-platform clipboard helper. Used by the book detail share sheet and
//  the "Copy Share Link" quick action on library cards.
//

import Foundation
#if !SKIP && os(iOS)
import UIKit
#endif

public enum BookShareLink {
    /// Canonical share URL for a library item: `<server>/library/<lib>/item/<id>`.
    public static func url(
        serverURL: String,
        libraryId: String?,
        itemId: String,
        timestamp: Double? = nil
    ) -> String {
        let raw = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = raw.hasSuffix("/") ? String(raw.dropLast()) : raw
        let base = trimmed.isEmpty ? "https://audiobookphile.app" : trimmed
        let library = (libraryId?.isEmpty == false) ? libraryId! : "default"
        var link = "\(base)/library/\(library)/item/\(itemId)"
        if let timestamp, timestamp.isFinite, timestamp > 0 {
            link += "?t=\(Int(timestamp))"
        }
        return link
    }

    /// Copy text to the system clipboard (no-op on platforms without one).
    public static func copyToClipboard(_ text: String) {
        #if !SKIP && os(iOS)
        UIPasteboard.general.string = text
        #endif
    }
}
