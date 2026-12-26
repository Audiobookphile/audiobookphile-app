//
//  SettingsNetworkSections.swift
//  Audiobookphile
//
//  Network policy and OPDS syndication sections of SettingsView.
//  Compatible with Swift 6.3 and Skip.
//

import SwiftUI
import Observation

// MARK: - Network Section

struct SettingsNetworkSection: View {
    @Bindable var viewModel: SettingsViewModel

    var body: some View {
        SettingsSection(title: "Network") {
            // Streaming on cellular
            Picker(selection: Binding(
                get: { viewModel.streamingPolicy },
                set: { viewModel.streamingPolicy = $0 }
            )) {
                ForEach(StreamingPolicy.allCases, id: \.self) { policy in
                    Text(policy.displayName).tag(policy)
                }
            } label: {
                HStack {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 28)
                    Text("Stream on Cellular")
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 12)
            }

            // Download on cellular
            Picker(selection: Binding(
                get: { viewModel.downloadPolicy },
                set: { viewModel.downloadPolicy = $0 }
            )) {
                ForEach(DownloadPolicy.allCases, id: \.self) { policy in
                    Text(policy.displayName).tag(policy)
                }
            } label: {
                HStack {
                    Image(systemName: "arrow.down.circle")
                        .foregroundStyle(Color.appPrimary)
                        .frame(width: 28)
                    Text("Download on Cellular")
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 12)
            }
        }
    }
}

// MARK: - Open Syndication & Feeds (OPDS)

struct SettingsSyndicationSection: View {
    let viewModel: SettingsViewModel

    var body: some View {
        SettingsSection(title: "Open Syndication & Feeds") {
            SettingsRow(
                icon: "dot.radiowaves.up.forward",
                title: "OPDS 1.2 Catalog",
                value: "\(viewModel.serverURL.isEmpty ? "https://audiobookphile.app" : viewModel.serverURL)/api/opds"
            ) {
                let opdsUrl = "\(viewModel.serverURL.isEmpty ? "https://audiobookphile.app" : viewModel.serverURL)/api/opds"
                #if !SKIP && os(iOS)
                UIPasteboard.general.string = opdsUrl
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                #endif
            }
        }
    }
}
