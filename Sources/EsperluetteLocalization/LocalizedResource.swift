public import EsperluetteCore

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

/// Collection of named ``StringCatalog`` tables threaded through ``EnvironmentValues``.
public struct StringCatalogRegistry: Sendable, Hashable {
    public var tables: [String: StringCatalog]

    public init(_ tables: [String: StringCatalog] = [:]) {
        self.tables = tables
    }

    public mutating func register(_ catalog: StringCatalog, table: String = "Localizable") {
        tables[table] = catalog
    }

    /// Resolves `resource` for `locale`, falling back to the catalog's `sourceLanguage` and
    /// finally `resource.defaultValue`. Applies French narrow no-break spaces (`U+202F`) when
    /// `normalizeFrenchSpacing` is enabled.
    public func resolve(
        _ resource: LocalizedResource,
        locale: LocaleIdentifier,
        normalizeFrenchSpacing: Bool = true
    ) -> String {
        let raw: String
        if let catalog = tables[resource.table], let entry = catalog.strings[resource.key] {
            if entry.shouldTranslate == false {
                raw = resource.defaultValue
            } else if let loc = lookupLocalization(entry, locale: locale, source: catalog.sourceLanguage) {
                raw = formatLocalization(loc, arguments: resource.arguments, locale: locale)
            } else {
                raw = resource.defaultValue
            }
        } else {
            raw = resource.defaultValue
        }
        let formatted = substituteSpecifiers(in: raw, arguments: resource.arguments)
        if normalizeFrenchSpacing && locale.languageCode == "fr" {
            return FrenchTypography.normalizeSpacing(formatted)
        }
        return formatted
    }

    private func lookupLocalization(
        _ entry: StringCatalog.Entry,
        locale: LocaleIdentifier,
        source: String
    ) -> StringCatalog.Localization? {
        guard let locs = entry.localizations else { return nil }
        if let exact = locs[locale.code] { return exact }
        if let lang = locs[locale.languageCode] { return lang }
        let sourceLocale = LocaleIdentifier(source)
        return locs[sourceLocale.code] ?? locs[sourceLocale.languageCode]
    }

    private func formatLocalization(
        _ loc: StringCatalog.Localization,
        arguments: [LocalizedArgument],
        locale: LocaleIdentifier
    ) -> String {
        if let plural = loc.variations?.plural {
            let count = arguments.compactMap(\.integerValue).first ?? 0
            let chosen = pickPlural(from: plural, count: count, locale: locale)
            if let value = chosen?.stringUnit?.value { return value }
        }
        var text = loc.stringUnit?.value ?? ""
        if let substitutions = loc.substitutions, !substitutions.isEmpty {
            text = applySubstitutions(text, substitutions: substitutions, arguments: arguments, locale: locale)
        }
        return text
    }

    private func applySubstitutions(
        _ template: String,
        substitutions: [String: StringCatalog.Substitution],
        arguments: [LocalizedArgument],
        locale: LocaleIdentifier
    ) -> String {
        var result = template
        for (name, sub) in substitutions {
            let marker = "%#@\(name)@"
            guard result.contains(marker) else { continue }
            let argIdx = (sub.argNum ?? 1) - 1
            let arg = arguments.indices.contains(argIdx) ? arguments[argIdx] : .int(0)
            let replacement: String
            if let plural = sub.variations?.plural {
                let chosen = pickPlural(from: plural, count: arg.integerValue ?? 0, locale: locale)
                let pattern = chosen?.stringUnit?.value ?? "%arg"
                replacement = pattern.replacingOccurrences(of: "%arg", with: arg.stringValue)
            } else {
                replacement = arg.stringValue
            }
            result = result.replacingOccurrences(of: marker, with: replacement)
        }
        return result
    }

    private func pickPlural(
        from map: [String: StringCatalog.Localization],
        count: Int64,
        locale: LocaleIdentifier
    ) -> StringCatalog.Localization? {
        if count == 0, let zero = map[PluralCategory.zero.rawValue] { return zero }
        let category = PluralRules.category(for: count, locale: locale)
        return map[category.rawValue] ?? map[PluralCategory.other.rawValue]
    }

    private func substituteSpecifiers(in template: String, arguments: [LocalizedArgument]) -> String {
        guard !arguments.isEmpty, template.contains("%") else { return template }
        var out = ""
        out.reserveCapacity(template.utf8.count)
        let scalars = Array(template.unicodeScalars)
        var i = 0
        var nextPositional = 0
        while i < scalars.count {
            guard scalars[i] == "%", i + 1 < scalars.count else {
                out.unicodeScalars.append(scalars[i])
                i += 1
                continue
            }
            if scalars[i + 1] == "%" {
                out.append("%")
                i += 2
                continue
            }
            if let (argIndex, endIndex) = parseSpecifier(scalars, from: i + 1, nextPositional: &nextPositional) {
                if arguments.indices.contains(argIndex) {
                    out.append(arguments[argIndex].stringValue)
                }
                i = endIndex
            } else {
                out.unicodeScalars.append(scalars[i])
                i += 1
            }
        }
        return out
    }

    private func parseSpecifier(
        _ scalars: [Unicode.Scalar],
        from start: Int,
        nextPositional: inout Int
    ) -> (argIndex: Int, endIndex: Int)? {
        var i = start
        var explicitPos: Int?
        var digits = ""
        while i < scalars.count, scalars[i].value >= 48 && scalars[i].value <= 57 {
            digits.unicodeScalars.append(scalars[i])
            i += 1
        }
        if !digits.isEmpty, i < scalars.count, scalars[i] == "$" {
            explicitPos = (Int(digits) ?? 1) - 1
            i += 1
        }
        // Consume optional length modifier (`ll`, `l`, `z`) before `d`/`i`/`u`/`@`/`s`.
        while i < scalars.count && (scalars[i] == "l" || scalars[i] == "z") { i += 1 }
        guard i < scalars.count else { return nil }
        let conv = scalars[i]
        guard conv == "@" || conv == "d" || conv == "i" || conv == "u" || conv == "s" else { return nil }
        let idx: Int
        if let explicitPos {
            idx = explicitPos
        } else {
            idx = nextPositional
            nextPositional += 1
        }
        return (idx, i + 1)
    }
}

/// French typographic spacing helpers (narrow no-break space `U+202F` before `: ; ! ?` and inside `« »`).
public enum FrenchTypography {
    public static let narrowNoBreakSpace = "\u{202F}"

    public static func normalizeSpacing(_ input: String) -> String {
        guard input.contains(where: { $0 == ":" || $0 == ";" || $0 == "!" || $0 == "?" || $0 == "«" || $0 == "»" })
        else {
            return input
        }
        let chars = Array(input)
        var out: [Character] = []
        out.reserveCapacity(chars.count + 4)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == " " || c == "\u{00A0}", i + 1 < chars.count, isHighPunctuation(chars[i + 1]) {
                out.append("\u{202F}")
                i += 1
                continue
            }
            if c == "«" {
                out.append(c)
                if i + 1 < chars.count && (chars[i + 1] == " " || chars[i + 1] == "\u{00A0}") {
                    out.append("\u{202F}")
                    i += 2
                    continue
                }
            } else {
                out.append(c)
            }
            i += 1
        }
        return String(out)
    }

    private static func isHighPunctuation(_ c: Character) -> Bool {
        c == ":" || c == ";" || c == "!" || c == "?" || c == "»"
    }
}

extension String {
    fileprivate func replacingOccurrences(of needle: String, with replacement: String) -> String {
        guard !needle.isEmpty, contains(needle) else { return self }
        let parts = split(separator: needle, omittingEmptySubsequences: false)
        return parts.joined(separator: replacement)
    }
}
