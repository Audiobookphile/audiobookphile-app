import Foundation

/// Single source of truth for OTP/PIN text-field normalization, used by all
/// six two-factor entry points (TOTP challenge code, PIN challenge code, TOTP
/// enrollment, PIN enrollment, and both disable fields).
///
/// The cap counts UTF-16 code units, not grapheme clusters: Skip's Kotlin
/// counterparty counts code units, so `utf16` counting is the only way for the
/// Swift and transpiled sides to enforce the same limit for any pasted input
/// that contains astral-plane characters.
enum OTPCodeFilter {
    /// Normalizes raw input to digits only, capped at `maxDigits`.
    ///
    /// Non-ASCII numerals (e.g. Arabic-Indic) are preserved to match the
    /// historical `filter { $0.isNumber }` behavior; the server rejects them
    /// as invalid codes and the error path is already user-facing.
    static func normalized(_ raw: String, maxDigits: Int) -> String {
        guard maxDigits > 0 else { return "" }
        var result = ""
        result.reserveCapacity(maxDigits)
        for character in raw where character.isNumber {
            // `unicodeScalars.count` would diverge from Kotlin's counting for
            // astral digits; UTF-16 counting matches both platforms' strings.
            guard result.utf16.count + character.utf16.count <= maxDigits else { break }
            result.append(character)
        }
        return result
    }
}
