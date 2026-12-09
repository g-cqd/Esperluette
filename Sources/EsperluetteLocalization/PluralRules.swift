public import EsperluetteCore

/// CLDR cardinal plural category matching `.xcstrings` `variations.plural` keys.
public enum PluralCategory: String, Sendable, Hashable, CaseIterable {
    case zero
    case one
    case two
    case few
    case many
    case other
}

/// Pure-Swift CLDR cardinal plural selector.
public enum PluralRules {
    /// Returns the CLDR cardinal plural category for integer `count` in `locale`.
    ///
    /// Note the critical English vs French difference: in French `0` and `1` are both `.one`
    /// (`0 commit`, `1 commit`, `2 commits`), whereas in English `0` is `.other` (`0 commits`).
    public static func category(for count: Int64, locale: LocaleIdentifier) -> PluralCategory {
        let absCount = count == Int64.min ? UInt64(Int64.max) + 1 : UInt64(count < 0 ? -count : count)
        switch locale.languageCode {
            case "fr":
                return (absCount == 0 || absCount == 1) ? .one : .other
            case "en", "de", "nl", "es", "it", "pt", "sv", "da", "nb", "no", "fi", "el", "hu", "tr":
                return absCount == 1 ? .one : .other
            case "pl":
                return polishCategory(absCount)
            case "ru", "uk":
                return eastSlavicCategory(absCount)
            case "ar":
                return arabicCategory(absCount)
            case "ja", "zh", "ko", "vi", "th", "id":
                return .other
            default:
                return absCount == 1 ? .one : .other
        }
    }

    private static func polishCategory(_ n: UInt64) -> PluralCategory {
        if n == 1 { return .one }
        let mod10 = n % 10
        let mod100 = n % 100
        if (2 ... 4).contains(mod10) && !(12 ... 14).contains(mod100) { return .few }
        return .many
    }

    private static func eastSlavicCategory(_ n: UInt64) -> PluralCategory {
        let mod10 = n % 10
        let mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return .one }
        if (2 ... 4).contains(mod10) && !(12 ... 14).contains(mod100) { return .few }
        return .many
    }

    private static func arabicCategory(_ n: UInt64) -> PluralCategory {
        if n == 0 { return .zero }
        if n == 1 { return .one }
        if n == 2 { return .two }
        let mod100 = n % 100
        if (3 ... 10).contains(mod100) { return .few }
        if (11 ... 99).contains(mod100) { return .many }
        return .other
    }
}
