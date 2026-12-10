/// Controls whether the site's default locale omits its language prefix in canonical URLs.
public enum LocalePrefixStrategy: Sendable, Hashable {
    /// Default locale uses unprefixed canonical URLs (`"/"`, `"/about"`), while non-default locales
    /// are prefixed (`"/fr/"`, `"/fr/about"`). Pair with ``RouteAliasGenerator/localePrefixes``
    /// so default-locale prefixed URLs (`"/en"`, `"/en/about"`) redirect cleanly to canonical paths.
    case omitDefault
    /// Every supported locale uses an explicit language prefix (`"/en/"`, `"/en/about"`, `"/fr/"`, `"/fr/about"`).
    case always
}
