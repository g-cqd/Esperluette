internal import AemiJSON
public import EsperluetteCore
internal import Foundation

/// Errors thrown while decoding or validating an Apple `.xcstrings` String Catalog.
public enum StringCatalogError: Error, Sendable, Equatable {
    case invalidJSON(String)
    case unsupportedVersion(String)
}

/// A single finding emitted by ``StringCatalog/audit(requiredLocales:)``.
public struct CatalogDiagnostic: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        case missingTranslation(locale: String)
        case needsReview(locale: String)
        case staleKey
    }

    public let key: String
    public let kind: Kind

    public init(key: String, kind: Kind) {
        self.key = key
        self.kind = kind
    }
}

/// Pure-Swift representation of an Apple Xcode `.xcstrings` String Catalog (v1.0 & v1.1).
///
/// Decoded with `AemiJSON` so catalog loading runs identically on macOS and Linux CI with zero
/// Foundation `Bundle` dependency.
public struct StringCatalog: Codable, Sendable, Hashable {
    public let sourceLanguage: String
    public let version: String
    public let strings: [String: Entry]

    public init(sourceLanguage: String, version: String = "1.1", strings: [String: Entry]) {
        self.sourceLanguage = sourceLanguage
        self.version = version
        self.strings = strings
    }

    public struct Entry: Codable, Sendable, Hashable {
        public let comment: String?
        public let extractionState: String?
        public let shouldTranslate: Bool?
        public let localizations: [String: Localization]?

        public init(
            comment: String? = nil,
            extractionState: String? = nil,
            shouldTranslate: Bool? = nil,
            localizations: [String: Localization]? = nil
        ) {
            self.comment = comment
            self.extractionState = extractionState
            self.shouldTranslate = shouldTranslate
            self.localizations = localizations
        }
    }

    public struct Localization: Codable, Sendable, Hashable {
        public let stringUnit: StringUnit?
        public let variations: Variations?
        public let substitutions: [String: Substitution]?

        public init(
            stringUnit: StringUnit? = nil,
            variations: Variations? = nil,
            substitutions: [String: Substitution]? = nil
        ) {
            self.stringUnit = stringUnit
            self.variations = variations
            self.substitutions = substitutions
        }
    }

    public struct StringUnit: Codable, Sendable, Hashable {
        public let state: String?
        public let value: String

        public init(state: String? = nil, value: String) {
            self.state = state
            self.value = value
        }
    }

    public struct Variations: Codable, Sendable, Hashable {
        public let plural: [String: Localization]?

        public init(plural: [String: Localization]? = nil) {
            self.plural = plural
        }
    }

    public struct Substitution: Codable, Sendable, Hashable {
        public let argNum: Int?
        public let formatSpecifier: String?
        public let variations: Variations?

        public init(argNum: Int? = nil, formatSpecifier: String? = nil, variations: Variations? = nil) {
            self.argNum = argNum
            self.formatSpecifier = formatSpecifier
            self.variations = variations
        }
    }

    /// Parses `.xcstrings` UTF-8 bytes via `AemiJSON`, rejecting unsupported catalog versions.
    public static func decode(from bytes: [UInt8]) throws(StringCatalogError) -> StringCatalog {
        let catalog: StringCatalog
        do {
            catalog = try AemiJSON.JSONDecoder().decode(StringCatalog.self, from: bytes)
        } catch {
            throw .invalidJSON("\(error)")
        }
        guard catalog.version == "1.0" || catalog.version == "1.1" else {
            throw .unsupportedVersion(catalog.version)
        }
        return catalog
    }

    /// Loads a `.xcstrings` catalog from standard site resource locations (for use outside `View.body`).
    public static func loadBundled(
        named table: String = "Localizable",
        relativePaths: [String] = [
            "Sources/Site/Resources",
            "Resources",
            "."
        ]
    ) -> StringCatalog? {
        let fm = FileManager.default
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        for dir in relativePaths {
            let url = cwd.appendingPathComponent(dir).appendingPathComponent("\(table).xcstrings")
            if let data = try? Data(contentsOf: url), let catalog = try? decode(from: Array(data)) {
                return catalog
            }
        }
        return nil
    }

    /// Audits the catalog for stale keys, missing target translations, and `needs_review` entries.
    public func audit(requiredLocales: [LocaleIdentifier]) -> [CatalogDiagnostic] {
        var diagnostics: [CatalogDiagnostic] = []
        for key in strings.keys.sorted() {
            guard let entry = strings[key] else { continue }
            if entry.extractionState == "stale" {
                diagnostics.append(CatalogDiagnostic(key: key, kind: .staleKey))
                continue
            }
            if entry.shouldTranslate == false { continue }
            for locale in requiredLocales {
                let code = locale.code
                guard let loc = entry.localizations?[code] ?? entry.localizations?[locale.languageCode] else {
                    if locale.languageCode != LocaleIdentifier(sourceLanguage).languageCode {
                        diagnostics.append(CatalogDiagnostic(key: key, kind: .missingTranslation(locale: code)))
                    }
                    continue
                }
                if loc.stringUnit?.state == "needs_review" {
                    diagnostics.append(CatalogDiagnostic(key: key, kind: .needsReview(locale: code)))
                }
            }
        }
        return diagnostics
    }
}
