//
//  SettingsStorageSection.swift
//  Audiobookphile
//
//  Per-user storage usage against the 1 GB free allowance.
//
//  App Store compliance note: the paid storage plan is sold on the website
//  only. This view deliberately shows usage information and a plain-text
//  pointer to the website without any purchase CTA, external link, or
//  in-app purchase, so the binary stays clear of Guideline 3.1.1.
//

import SwiftUI

struct SettingsStorageSection: View {
    @State private var usage: AudiobookphileAPI.StorageUsage?
    @State private var failed = false

    private var isPaidPlan: Bool {
        guard let usage else { return false }
        return usage.quotaBytes > 1024 * 1024 * 1024
    }

    var body: some View {
        SettingsSection {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Storage", systemImage: "externaldrive")
                        .font(.headline)
                    Spacer()
                    if let usage {
                        Text("\(Self.formatBytes(usage.usedBytes)) of \(Self.formatBytes(usage.quotaBytes))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let usage {
                    ProgressView(value: min(1, max(0, usage.usedRatio)))
                        .tint(usage.isOver ? .red : usage.usedRatio > 0.8 ? .orange : .accentColor)

                    if usage.isOver {
                        Text("Storage is full — uploads are paused until space is freed.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    } else {
                        Text("\(Self.formatBytes(usage.remainingBytes)) free remaining.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    // Informational only: no price, no purchase button and no
                    // external link, so the binary stays clear of Guideline
                    // 3.1.1 (paid plans are sold on the website only).
                    Text(isPaidPlan
                        ? "Paid storage plan active."
                        : "The free plan includes 1 GB of storage.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if failed {
                    Text("Storage usage is unavailable right now.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .task {
            guard usage == nil else { return }
            do {
                usage = try await AudiobookphileAPI.shared.getMyStorage()
            } catch {
                failed = true
            }
        }
    }

    private static func formatBytes(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes > 0 else { return "0 MB" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = bytes
        var index = 0
        while value >= 1024 && index < units.count - 1 {
            value /= 1024
            index += 1
        }
        let decimals = (value >= 10 || index == 0) ? 0 : 1
        return String(format: "%.\(decimals)f %@", value, units[index])
    }
}
