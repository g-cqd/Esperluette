public import EsperluetteCore
public import Foundation

/// A text value usable in HTML attributes (`.content(...)`, `.aria(.label, ...)`, `alt:`) and
/// `Text`, supporting verbatim strings, `.xcstrings` localization keys, and `Foundation.FormatStyle`.
public struct HTMLTextValue: Sendable, ExpressibleByStringLiteral {
    private enum Storage: Sendable {
        case verbatim(String)
        case localized(key: String, table: String, arguments: [String])
        case dynamic(@Sendable (RenderScope) -> String)
    }

    private let storage: Storage

    public init(stringLiteral value: String) {
        self.storage = .verbatim(value)
    }

    public init(verbatim value: String) {
        self.storage = .verbatim(value)
    }

    public static func verbatim(_ value: String) -> Self {
        Self(verbatim: value)
    }

    public static func localized(
        _ key: String,
        table: String = "Localizable",
        arguments: [String] = []
    ) -> Self {
        Self(storage: .localized(key: key, table: table, arguments: arguments))
    }

    public static func dynamic(_ resolve: @escaping @Sendable (RenderScope) -> String) -> Self {
        Self(storage: .dynamic(resolve))
    }

    /// Formats `value` using any `Foundation.FormatStyle` producing `String`, automatically binding
    /// the active render scope's `Locale` when supported.
    public static func formatted<F: FormatStyle>(
        _ value: F.FormatInput,
        format: F
    ) -> Self where F.FormatOutput == String, F.FormatInput: Sendable, F: Sendable {
        Self(
            storage: .dynamic { scope in
                format.locale(scope.effectiveLocale).format(value)
            }
        )
    }

    private init(storage: Storage) {
        self.storage = storage
    }

    public func resolve(in scope: RenderScope) -> String {
        switch storage {
            case .verbatim(let text):
                return text
            case .localized(let key, let table, let args):
                if let resolver = scope.environment.localizationResolver {
                    return resolver.resolve(key, table, args, scope.effectiveLocaleIdentifier)
                }
                return key
            case .dynamic(let fn):
                return fn(scope)
        }
    }
}
