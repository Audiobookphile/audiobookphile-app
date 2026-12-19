//
//  AccessibilityPolicy.swift
//  Audiobookphile
//
//  Pure, SwiftUI-free accessibility rules so the app can honour the system
//  motion and plain-text preferences. Kept free of view types so it is cheap to
//  unit test and safe to transpile for Android.
//

import Foundation

/// How much motion and flourish the interface is allowed to use.
///
/// Resolved once from the system accessibility settings and then read by every
/// animated surface (ambient aura drift, animated glass gradients, parallax).
public struct AccessibilityPolicy: Equatable, Sendable {
    public enum Motion: String, Sendable, Equatable, CaseIterable {
        /// System default: decoration may animate forever.
        case full
        /// Reduce Motion is on: no endlessly repeating decoration, no parallax.
        case reduced
    }

    public let motion: Motion
    /// True when the system asks for more than color alone to carry meaning.
    public let differentiateWithoutColor: Bool
    /// True for the accessibility Dynamic Type sizes (AX1…AX5).
    public let isAccessibilityTextSize: Bool

    public init(
        motion: Motion = .full,
        differentiateWithoutColor: Bool = false,
        isAccessibilityTextSize: Bool = false
    ) {
        self.motion = motion
        self.differentiateWithoutColor = differentiateWithoutColor
        self.isAccessibilityTextSize = isAccessibilityTextSize
    }

    public static let `default` = AccessibilityPolicy()

    /// Maps the raw system flags onto a policy.
    public static func resolve(
        reduceMotion: Bool,
        differentiateWithoutColor: Bool = false,
        isAccessibilityTextSize: Bool = false
    ) -> AccessibilityPolicy {
        AccessibilityPolicy(
            motion: reduceMotion ? .reduced : .full,
            differentiateWithoutColor: differentiateWithoutColor,
            isAccessibilityTextSize: isAccessibilityTextSize
        )
    }

    /// Endlessly repeating decoration — aura drift, hue rotation loops, particle
    /// fields. Off under Reduce Motion.
    public var allowsAmbientAnimation: Bool { motion == .full }

    /// Parallax, scale-spring flourishes and staggered entrances.
    public var allowsParallax: Bool { motion == .full }

    /// Duration for standard in/out transitions; collapsing to a short cross-fade
    /// is what Reduce Motion asks for.
    public var transitionDuration: Double { motion == .full ? 0.32 : 0.12 }

    /// Opacity floor for status that would otherwise be carried by hue alone
    /// (downloaded vs streaming, active chapter vs chapter).
    public var indicatorOpacity: Double { differentiateWithoutColor ? 1.0 : 0.72 }

    /// Extra padding that keeps Liquid Glass cards readable at the largest
    /// Dynamic Type sizes, where a fixed-height row starts to clip.
    public var cardPaddingBonus: Double { isAccessibilityTextSize ? 8 : 0 }
}
