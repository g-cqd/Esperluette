/// An extra `<head>` element contributed upward by any view via ``HeadPreferenceKey``.
public enum HeadContribution: Sendable, Hashable {
    case meta(name: String, content: String)
    case link(rel: String, href: String, type: String? = nil, hreflang: String? = nil, sizes: String? = nil)
    case jsonLD(String)
}

/// Upward preference key collecting `<head>` contributions from anywhere in the view tree.
public enum HeadPreferenceKey: ArrayPreferenceKey {
    public typealias Element = HeadContribution
}
