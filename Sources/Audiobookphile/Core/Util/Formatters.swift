//
//  Formatters.swift
//  Audiobookphile
//
//  Shared, pre-built formatters.
//
//  `DateFormatter()` costs a few hundred microseconds to build and these run
//  inside stats/streak recomputation, which happens on every relevant model
//  change. Building them once keeps that work off the main thread's critical
//  path. Foundation's formatters are documented as thread-safe for reading
//  (`string(from:)`), so a shared instance is safe; `nonisolated(unsafe)` is how
//  this file states that to the compiler.
//

import Foundation

public enum Formatters {
    /// `yyyy-MM-dd` in the current time zone — the key used for day buckets.
    nonisolated(unsafe) public static let isoDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone.current
        return formatter
    }()

    /// Three-letter weekday ("Mon") for the weekly activity chart.
    nonisolated(unsafe) public static let weekdayShort: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter
    }()

    /// Human-readable byte sizes for downloads.
    nonisolated(unsafe) public static let byteCount: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useMB, .useGB]
        return formatter
    }()
}
