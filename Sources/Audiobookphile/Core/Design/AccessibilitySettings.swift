//
//  AccessibilitySettings.swift
//  Audiobookphile
//
//  Bridges the system accessibility environment into the app-level
//  `AccessibilityPolicy` that animated surfaces read.
//

import SwiftUI

/// App-wide accessibility state, resolved from the system settings.
///
/// Shared static state, deliberately: the animated Liquid Glass surfaces read it
/// from `onAppear` closures that are not main-actor isolated, and the repo
/// already uses this pattern for `DesignTokens.Haptics.isEnabled`. Writes happen
/// only from `adoptingSystemAccessibilityPreferences()` on the main actor.
public enum AccessibilitySettings {
    nonisolated(unsafe) public private(set) static var policy: AccessibilityPolicy = .default

    /// Applies system flags, skipping the write when nothing actually changed.
    @discardableResult
    public static func apply(
        reduceMotion: Bool,
        differentiateWithoutColor: Bool = false,
        isAccessibilityTextSize: Bool = false
    ) -> AccessibilityPolicy {
        let resolved = AccessibilityPolicy.resolve(
            reduceMotion: reduceMotion,
            differentiateWithoutColor: differentiateWithoutColor,
            isAccessibilityTextSize: isAccessibilityTextSize
        )
        if resolved != policy {
            policy = resolved
        }
        return policy
    }

    /// The animation to hand to `withAnimation` for endlessly repeating
    /// decoration: the given animation normally, `nil` under Reduce Motion so the
    /// property still settles into its end state without looping.
    public static func ambient(_ animation: Animation) -> Animation? {
        policy.allowsAmbientAnimation ? animation : nil
    }

    /// The animation for a one-shot transition, shortened under Reduce Motion.
    public static func transition(_ animation: Animation) -> Animation? {
        policy.allowsAmbientAnimation ? animation : .easeInOut(duration: policy.transitionDuration)
    }
}

// MARK: - System preference reader

#if !SKIP
/// Reads the system accessibility preferences and publishes them into
/// `AccessibilitySettings.policy`. Apply once, at the root of the view tree.
private struct AccessibilityPreferenceReader: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isAccessibilityTextSize: Bool {
        // `isAccessibilitySize` covers AX1…AX5; compare the size explicitly so
        // this keeps compiling if Apple adds sizes above accessibility5.
        dynamicTypeSize >= .accessibility1
    }

    func body(content: Content) -> some View {
        content
            .task(id: reduceMotion) { sync() }
            .task(id: differentiateWithoutColor) { sync() }
            .task(id: dynamicTypeSize) { sync() }
    }

    private func sync() {
        AccessibilitySettings.apply(
            reduceMotion: reduceMotion,
            differentiateWithoutColor: differentiateWithoutColor,
            isAccessibilityTextSize: isAccessibilityTextSize
        )
    }
}
#endif

extension View {
    /// Publishes the system accessibility preferences into
    /// `AccessibilitySettings`. Apply once, at the root of the view tree.
    func adoptingSystemAccessibilityPreferences() -> some View {
        #if SKIP
        return self
        #else
        return self.modifier(AccessibilityPreferenceReader())
        #endif
    }
}
