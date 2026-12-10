public import EsperluetteCore
internal import Foundation

/// A typed interpolation value carried by a ``LocalizedResource``.
public enum LocalizedArgument: Sendable, Hashable {
    case int(Int64)
    case string(String)

    public var integerValue: Int64? {
        if case .int(let value) = self { return value }
        return nil
    }

    public var stringValue: String {
        switch self {
            case .int(let value): String(value)
            case .string(let value): value
        }
    }

    /// Formats the argument according to `locale`'s number conventions (`en_US` commas, `fr_FR` narrow NBSP).
    public func formatted(for locale: LocaleIdentifier) -> String {
        switch self {
            case .int(let value): value.formatted(.number.locale(locale.foundationLocale))
            case .string(let value): value
        }
    }
}

/// Locale-deferred, `Sendable` localization token mirroring Foundation's `LocalizedStringResource`.
///
/// Generated symbols from `EsperluetteLocalizationPlugin` construct `LocalizedResource` values so
/// views remain locale-agnostic until rendered inside a ``RenderScope``.
public struct LocalizedResource: Sendable, Hashable {
    public let key: String
    public let table: String
    public let defaultValue: String
    public let arguments: [LocalizedArgument]

    public init(
        _ key: String,
        table: String = "Localizable",
        defaultValue: String? = nil,
        arguments: [LocalizedArgument] = []
    ) {
        self.key = key
        self.table = table
        self.defaultValue = defaultValue ?? key
        self.arguments = arguments
    }
}
