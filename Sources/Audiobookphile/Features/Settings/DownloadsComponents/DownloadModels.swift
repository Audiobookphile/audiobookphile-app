//
//  DownloadModels.swift
//  Audiobookphile
//
//  Download domain models for the Downloads feature (status + book).
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Foundation
import Observation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum DownloadStatus: Int, Codable {
    case pending = 0
    case downloading = 1
    case paused = 2
    case completed = 3
    case failed = 4
}

public struct Download: Identifiable, Codable {
    public var id: String { libraryItemId }
    public let libraryItemId: String
    public let title: String
    public let author: String
    public var progress: Double
    public var totalSize: Int64
    public var status: DownloadStatus
    public var audioTracks: [String]
    /// Expected byte size of every track, in the same order as `audioTracks`.
    /// Optional so a downloads.json written by an older build still decodes;
    /// a nil/empty list marks a legacy download whose files were not size-checked.
    public var trackSizes: [Int64]?
    public var duration: Double?

    public init(libraryItemId: String, title: String, author: String, progress: Double, totalSize: Int64, status: DownloadStatus, audioTracks: [String] = [], trackSizes: [Int64]? = nil, duration: Double? = nil) {
        self.libraryItemId = libraryItemId
        self.title = title
        self.author = author
        self.progress = progress
        self.totalSize = totalSize
        self.status = status
        self.audioTracks = audioTracks
        self.trackSizes = trackSizes
        self.duration = duration
    }
}
