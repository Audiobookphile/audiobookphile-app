import SwiftUI

// MARK: - Circular Download Progress Badge Component (Apple Podcasts & Spotify Style)
public struct CircularDownloadProgressBadge: View {
    public let progress: Double
    public let status: DownloadStatus?
    public var onTap: (() -> Void)?

    public init(progress: Double = 0, status: DownloadStatus? = nil, onTap: (() -> Void)? = nil) {
        self.progress = progress
        self.status = status
        self.onTap = onTap
    }

    /// Spoken description; the badge is otherwise a pure shape/colour signal.
    private var statusLabel: String {
        switch status {
        case .pending: return "Waiting to download"
        case .downloading: return "Downloading"
        case .paused: return "Download paused"
        case .completed, .none: return "Downloaded"
        case .failed: return "Download failed"
        }
    }

    private var statusValue: String? {
        guard status == .downloading else { return nil }
        return "\(Int((max(0, min(1, progress)) * 100).rounded())) percent"
    }

    /// Reduce Motion and Differentiate Without Colour both need the ring to stay
    /// legible: the track gets more contrast so the badge does not rely on hue.
    private var trackOpacity: Double {
        0.15 + (AccessibilitySettings.policy.differentiateWithoutColor ? 0.3 : 0)
    }

    public var body: some View {
        Group {
            if let onTap = onTap {
                Button(action: {
                    DesignTokens.Haptics.light()
                    onTap()
                }) {
                    badgeContent
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(statusLabel)
                .accessibilityValue(statusValue ?? "")
                .accessibilityHint("Double tap to change the download")
            } else {
                badgeContent
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(statusLabel)
                    .accessibilityValue(statusValue ?? "")
            }
        }
    }

    @ViewBuilder
    private var badgeContent: some View {
        ZStack {
            if let status = status {
                switch status {
                case .pending:
                    ZStack {
                        Circle()
                            .stroke(DesignTokens.Color.warning.opacity(0.25), lineWidth: 2.5)
                        Circle()
                            .trim(from: 0, to: 0.35)
                            .stroke(DesignTokens.Color.warning, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .applyConnectPulseEffect(isAnimating: true)
                        Image(systemName: "arrow.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(DesignTokens.Color.warning)
                    }
                    .frame(width: 26, height: 26)
                    .padding(3)
                    .background(.ultraThinMaterial, in: Circle())
                    .shadow(color: DesignTokens.Color.warning.opacity(0.4), radius: 6, x: 0, y: 2)

                case .downloading:
                    ZStack {
                        // Background track
                        Circle()
                            .stroke(DesignTokens.Color.foreground.opacity(trackOpacity), lineWidth: 2.5)

                        // Progress Arc Fill (Apple Podcasts / Spotify style)
                        Circle()
                            .trim(from: 0, to: max(0.06, CGFloat(progress)))
                            .stroke(
                                LinearGradient(colors: [.appSecondary, .appPrimary], startPoint: .topLeading, endPoint: .bottomTrailing),
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: progress)

                        // Center Stop Square (Apple Podcasts native download stop control)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(DesignTokens.Color.accentSecondary)
                            .frame(width: 7, height: 7)
                    }
                    .frame(width: 26, height: 26)
                    .padding(3)
                    .background(.ultraThinMaterial, in: Circle())
                    .shadow(color: DesignTokens.Color.accentSecondary.opacity(0.5), radius: 8, x: 0, y: 2)

                case .paused:
                    ZStack {
                        Circle()
                            .stroke(Color.yellow.opacity(0.4), lineWidth: 2.5)
                        Image(systemName: "play.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.yellow)
                            .offset(x: 0.5)
                    }
                    .frame(width: 26, height: 26)
                    .padding(3)
                    .background(.ultraThinMaterial, in: Circle())
                    .shadow(color: .yellow.opacity(0.5), radius: 6, x: 0, y: 2)

                case .completed:
                    completedBadge

                case .failed:
                    ZStack {
                        Circle()
                            .fill(Color.red)
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(DesignTokens.Color.foreground)
                    }
                    .frame(width: 26, height: 26)
                    .padding(3)
                    .background(.ultraThinMaterial, in: Circle())
                    .shadow(color: .red.opacity(0.5), radius: 6, x: 0, y: 2)
                }
            } else {
                completedBadge
            }
        }
    }

    private var completedBadge: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(colors: [DesignTokens.Color.success, DesignTokens.Color.success], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(DesignTokens.Color.foreground)
        }
        .frame(width: 22, height: 22)
        .padding(3)
        .background(.ultraThinMaterial, in: Circle())
        .shadow(color: DesignTokens.Color.success.opacity(0.5), radius: 6, x: 0, y: 2)
    }
}
