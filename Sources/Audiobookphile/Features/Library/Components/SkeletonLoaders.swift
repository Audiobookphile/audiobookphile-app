//
//  SkeletonLoaders.swift
//  Audiobookphile
//
//  Shimmering skeleton placeholders that match the real library layout.
//  These are pure placeholder shapes (no fake book art, titles or covers) and
//  are only shown when there is no cached snapshot to paint immediately.
//  A single shimmer pass is applied per loading screen rather than one per
//  block, so the render server only animates one gradient.
//

import SwiftUI

/// Rounded block used to compose skeleton layouts.
public struct SkeletonBlock: View {
    public let width: CGFloat?
    public let height: CGFloat
    public let cornerRadius: CGFloat

    public init(width: CGFloat? = nil, height: CGFloat, cornerRadius: CGFloat = 6) {
        self.width = width
        self.height = height
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(DesignTokens.Color.surface.opacity(0.12))
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

/// Skeleton matching `BookCard`'s cover + title + author layout.
public struct BookCardSkeleton: View {
    public let aspectRatio: CGFloat

    public init(aspectRatio: CGFloat = 1.0) {
        self.aspectRatio = aspectRatio
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.step1, style: .continuous)
                .fill(DesignTokens.Color.surface.opacity(0.12))
                .aspectRatio(aspectRatio, contentMode: .fit)

            VStack(alignment: .leading, spacing: 6) {
                SkeletonBlock(width: .infinity, height: 12, cornerRadius: 4)
                    .padding(.trailing, 28)
                SkeletonBlock(width: .infinity, height: 9, cornerRadius: 4)
                    .padding(.trailing, 64)
            }
            .frame(height: 68, alignment: .topLeading)
        }
        .accessibilityHidden(true)
    }
}

/// Skeleton matching a horizontal list row (cover thumbnail + text lines).
public struct BookListRowSkeleton: View {
    public init() {}

    public var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(DesignTokens.Color.surface.opacity(0.12))
                .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 8) {
                SkeletonBlock(width: 150, height: 12, cornerRadius: 4)
                SkeletonBlock(width: 90, height: 9, cornerRadius: 4)
                SkeletonBlock(width: 60, height: 8, cornerRadius: 4)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .glassCard(cornerRadius: DesignTokens.Radius.step2)
        .accessibilityHidden(true)
    }
}

/// Scrollable Home skeleton: continue-listening cards + recently-added row.
public struct HomeSkeletonView: View {
    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                // Continue Listening
                VStack(alignment: .leading, spacing: 12) {
                    SkeletonBlock(width: 170, height: 20, cornerRadius: 6)
                        .padding(.horizontal)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(0..<2, id: \.self) { _ in
                                VStack(alignment: .leading, spacing: 8) {
                                    RoundedRectangle(cornerRadius: DesignTokens.Radius.step1, style: .continuous)
                                        .fill(DesignTokens.Color.surface.opacity(0.12))
                                        .frame(width: 120, height: 120)
                                    SkeletonBlock(width: 100, height: 11, cornerRadius: 4)
                                    SkeletonBlock(width: 64, height: 9, cornerRadius: 4)
                                }
                                .padding(14)
                                .frame(width: 152, alignment: .leading)
                                .glassCard(cornerRadius: 16)
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.top, 12)

                // Recently Added
                VStack(alignment: .leading, spacing: 12) {
                    SkeletonBlock(width: 140, height: 20, cornerRadius: 6)
                        .padding(.horizontal)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(0..<4, id: \.self) { _ in
                                BookCardSkeleton()
                                    .frame(width: 140)
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                Spacer().frame(height: 100)
            }
            .shimmer()
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your library")
    }
}

/// Skeleton matching the bookshelf grid or list layout.
public struct BookshelfSkeletonView: View {
    public let isList: Bool

    public init(isList: Bool = false) {
        self.isList = isList
    }

    public var body: some View {
        Group {
            if isList {
                LazyVStack(spacing: 10) {
                    ForEach(0..<8, id: \.self) { _ in
                        BookListRowSkeleton()
                    }
                }
                .padding(.horizontal)
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.adaptive(minimum: 105, maximum: 160), spacing: 16)
                    ],
                    spacing: 24
                ) {
                    ForEach(0..<12, id: \.self) { _ in
                        BookCardSkeleton()
                    }
                }
                .padding(.horizontal)
            }
        }
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your library")
    }
}

/// Skeleton for the Collections/Series/Playlists tab (card rows).
public struct CollectionsSkeletonView: View {
    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(0..<6, id: \.self) { _ in
                    HStack(spacing: 16) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(DesignTokens.Color.surface.opacity(0.12))
                            .frame(width: 52, height: 52)

                        VStack(alignment: .leading, spacing: 8) {
                            SkeletonBlock(width: 160, height: 12, cornerRadius: 4)
                            SkeletonBlock(width: 96, height: 9, cornerRadius: 4)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .glassCard(cornerRadius: 16)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .shimmer()
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading collections")
    }
}

/// Skeleton for the book detail screen (cover, title, actions, description).
public struct BookDetailSkeletonView: View {
    public init() {}

    public var body: some View {
        VStack(spacing: 20) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(DesignTokens.Color.surface.opacity(0.12))
                .frame(width: 240, height: 240)

            SkeletonBlock(width: 220, height: 22, cornerRadius: 6)
            SkeletonBlock(width: 140, height: 12, cornerRadius: 4)

            HStack(spacing: 12) {
                SkeletonBlock(width: .infinity, height: 44, cornerRadius: 14)
                SkeletonBlock(width: .infinity, height: 44, cornerRadius: 14)
            }
            .padding(.horizontal, 8)

            VStack(alignment: .leading, spacing: 8) {
                SkeletonBlock(width: .infinity, height: 10, cornerRadius: 4)
                SkeletonBlock(width: .infinity, height: 10, cornerRadius: 4)
                SkeletonBlock(width: 220, height: 10, cornerRadius: 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 40)
        }
        .padding(.top, 24)
        .shimmer()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading book details")
    }
}

/// Neutral loading state for screens that don't need a structured skeleton.
public struct LibraryLoadingView: View {
    public let message: String

    public init(message: String = "Loading your library…") {
        self.message = message
    }

    public var body: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(Color.appPrimary)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }
}
