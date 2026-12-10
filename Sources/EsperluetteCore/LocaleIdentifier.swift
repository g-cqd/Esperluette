public import Foundation

/// BCP-47 language tag (e.g. `"en"`, `"fr"`, `"en-GB"`) used for routing and localization.
public struct LocaleIdentifier: Sendable, Hashable, CustomStringConvertible {
    public let code: String

    public init(_ code: String) {
        self.code = code
    }

    public var description: String { code }

    /// Primary language subtag before the first `-` or `_` (e.g. `"fr"` from `"fr-FR"`).
    public var languageCode: String {
        if let separator = code.firstIndex(where: { $0 == "-" || $0 == "_" }) {
            return String(code[..<separator]).lowercased()
        }
        return code.lowercased()
    }

    /// Region-pinned `Foundation.Locale` for deterministic date, time, and number formatting
    /// across macOS and Linux (defaults bare `"en"` to American English `en_US` and `"fr"` to `fr_FR`).
    public var foundationLocale: Locale {
        if code.contains("-") || code.contains("_") {
            return Locale(identifier: code)
        }
        switch code.lowercased() {
            case "en": return Locale(identifier: "en_US")
            case "fr": return Locale(identifier: "fr_FR")
            default: return Locale(identifier: code)
        }
    }

    public static let english = LocaleIdentifier("en")
    public static let french = LocaleIdentifier("fr")
}
