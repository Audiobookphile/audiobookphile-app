import XCTest
@testable import Audiobookphile

/// Covers the accessibility rules the Liquid Glass surfaces read when deciding
/// whether decoration may keep animating and how much contrast status needs.
final class AccessibilityPolicyTests: XCTestCase {

    func testDefaultPolicyAllowsAmbientDecoration() {
        let policy = AccessibilityPolicy.default
        XCTAssertEqual(policy.motion, .full)
        XCTAssertTrue(policy.allowsAmbientAnimation)
        XCTAssertTrue(policy.allowsParallax)
        XCTAssertEqual(policy.transitionDuration, 0.32, accuracy: 0.0001)
    }

    func testReduceMotionDisablesAmbientAndParallax() {
        let policy = AccessibilityPolicy.resolve(reduceMotion: true)
        XCTAssertEqual(policy.motion, .reduced)
        XCTAssertFalse(policy.allowsAmbientAnimation)
        XCTAssertFalse(policy.allowsParallax)
        XCTAssertLessThan(policy.transitionDuration, AccessibilityPolicy.default.transitionDuration)
    }

    func testAccessibilityTextSizeAddsCardPadding() {
        XCTAssertEqual(AccessibilityPolicy.default.cardPaddingBonus, 0)
        let large = AccessibilityPolicy.resolve(reduceMotion: false, isAccessibilityTextSize: true)
        XCTAssertTrue(large.isAccessibilityTextSize)
        XCTAssertGreaterThan(large.cardPaddingBonus, 0)
    }

    func testDifferentiateWithoutColorRaisesIndicatorOpacity() {
        let plain = AccessibilityPolicy.default
        let enhanced = AccessibilityPolicy.resolve(reduceMotion: false, differentiateWithoutColor: true)
        XCTAssertGreaterThan(enhanced.indicatorOpacity, plain.indicatorOpacity)
        XCTAssertEqual(enhanced.indicatorOpacity, 1.0, accuracy: 0.0001)
    }

    func testApplyingPreferencesIsIdempotent() {
        let first = AccessibilitySettings.apply(reduceMotion: false)
        XCTAssertEqual(AccessibilitySettings.apply(reduceMotion: false), first,
                       "re-applying the same preferences must resolve to the same policy")

        AccessibilitySettings.apply(reduceMotion: true)
        XCTAssertFalse(AccessibilitySettings.policy.allowsAmbientAnimation)

        AccessibilitySettings.apply(reduceMotion: false)
        XCTAssertTrue(AccessibilitySettings.policy.allowsAmbientAnimation)
    }

    func testAmbientHelperReturnsNilUnderReduceMotion() {
        AccessibilitySettings.apply(reduceMotion: true)
        XCTAssertNil(AccessibilitySettings.ambient(.easeInOut(duration: 4).repeatForever(autoreverses: true)))
        XCTAssertNotNil(AccessibilitySettings.transition(.spring()))

        AccessibilitySettings.apply(reduceMotion: false)
        XCTAssertNotNil(AccessibilitySettings.ambient(.easeInOut(duration: 4).repeatForever(autoreverses: true)))
    }
}
