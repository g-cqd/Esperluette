public import EsperluetteCore

/// Declarative, compile-time parent-checked page collection for `@SiteRouteBuilder` and `.children { ... }`.
///
/// Mounts static or dynamic pages generated from either an in-memory sequence or a preloaded ``SiteStore``
/// while statically enforcing `Page.Parent == RequiredParent`:
/// ```swift
/// ArchivePage()
///     .children {
///         Pages(from: ArchivedPostsStore.self) { post in
///             ArticlePage(post: post)
///         }
///     }
/// ```
public struct Pages<RequiredParent: PageParent>: Sendable {
    let entries: [SitePageEntry]

    /// Expands an in-memory sequence into static or dynamic pages matching `RequiredParent`.
    public init<Items: Sequence, P: Page>(
        _ items: Items,
        make: (Items.Element) throws -> P
    ) rethrows where P.Parent == RequiredParent {
        self.entries = try items.flatMap { SiteBuildContext.resolveAny(try make($0)) }
    }

    /// Expands a preloaded ``SiteStore`` sequence into static or dynamic pages matching `RequiredParent`.
    public init<S: SiteStore, P: Page>(
        from _: S.Type,
        make: (S.Value.Element) throws -> P
    ) rethrows where S.Value: Sequence, P.Parent == RequiredParent {
        let items = SiteBuildContext.current?.store(S.self) ?? S.defaultValue
        try self.init(items, make: make)
    }
}
