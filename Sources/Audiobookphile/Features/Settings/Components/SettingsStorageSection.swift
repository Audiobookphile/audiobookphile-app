//
//  SettingsStorageSection.swift
//  Audiobookphile
//
//  Per-user storage usage against the 1 GB free allowance, plus the "Upgrade"
//  action that starts a Stripe Checkout for the paid plan.
//

import SwiftUI

struct SettingsStorageSection: View {
    @Environment(\.openURL) private var openURL
    @State private var usage: AudiobookphileAPI.StorageUsage?
    @State private var failed = false
    @State private var upgrading = false
    @State private var upgradeError: String?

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
                        Text("Free storage is full — uploads are blocked until you upgrade.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    } else {
                        Text("\(Self.formatBytes(usage.remainingBytes)) free remaining.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 8) {
                        Button {
                            Task { await startCheckout() }
                        } label: {
                            if upgrading {
                                ProgressView()
                            } else {
                                Text(usage.isOver ? "Upgrade to unlock uploads" : "Upgrade storage")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(upgrading)
                        if let upgradeError {
                            Text(upgradeError)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 2)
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

    private func startCheckout() async {
        upgrading = true
        upgradeError = nil
        defer { upgrading = false }
        do {
            let checkout = try await AudiobookphileAPI.shared.createBillingCheckout()
            if let url = URL(string: checkout.url) {
                openURL(url)
            }
        } catch {
            upgradeError = "Billing is not configured"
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
