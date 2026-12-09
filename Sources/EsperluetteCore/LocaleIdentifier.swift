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

    public static let english = LocaleIdentifier("en")
    public static let french = LocaleIdentifier("fr")
}
