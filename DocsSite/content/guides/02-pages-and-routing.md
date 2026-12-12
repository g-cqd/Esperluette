---
title: "Pages, Typed Routing & Aliases"
summary: "How clean URLs, compile-time @Page hierarchies, dynamic routes, and 301 aliases eliminate broken links."
order: 2
category: "Routing"
---
On the web, every document lives at a URL path (like `/guides` or `/about/ats`). In many toolchains, links are written as plain strings (`href="/abut"`), which means a single typo silently ships a broken 404 page to visitors.

Esperluette models pages, parent-child hierarchies, section anchors, and legacy aliases as Swift types. If you rename a route or move a child page under a different parent, every broken link or misplaced route becomes a **compile-time error**.

## Unified `@Page` Macro

Esperluette always emits clean, extensionless URLs (`/about` writes `dist/about/index.html`) rather than `/about.html`:

| Form | Example | Behavior |
| --- | --- | --- |
| Top-level page | `@Page("/about", aliases: ["/cv"])` | Emits `/about/index.html` and redirects `/cv` → `/about` |
| Relative child | `@Page("ats", parent: AboutPage.self)` | Composes `/about/ats` and enforces `Parent == AboutPage` |
| Dynamic child | `@Page(parent: GuidesIndexPage.self)` | Pairs with `DynamicPage` (`Route: SiteRoute`) for data-driven collections |
| HTTP error page | `@Page(error: .notFound)` | Emits `404.html`, excluded from `sitemap.xml` and `llms.txt` |

```swift
@Page("/about", aliases: ["/cv"])
struct AboutPage: Page {
    var metadata: PageMetadata {
        PageMetadata(title: "About", description: "Background and contact details.")
    }

    var body: some View {
        h1("About")
    }
}

@Page("ats", parent: AboutPage.self)
struct ATSPage: Page {
    var metadata: PageMetadata {
        PageMetadata(title: "Resume (ATS)", description: "Plain-text resume view.")
    }

    var body: some View {
        h1("Resume")
    }
} // routePath == "/about/ats"

@Page(error: .notFound)
struct NotFoundPage: Page {
    var metadata: PageMetadata {
        PageMetadata(title: "404", description: "Page not found.")
    }

    var body: some View {
        h1("Page not found")
    }
} // emits 404.html
```

> **Compile-time diagnostics:** `@Page` rejects `.html`/`.htm` extensions, trailing slashes on non-root paths, double slashes (`//`), query strings, fragments, and whitespace during compilation.

## Dynamic Routes (`SiteRoute` + `DynamicPage`)

When a section has one page per data record (such as blog posts, product specs, or these guides), define a `SiteRoute` struct and pair it with a `DynamicPage`:

```swift
struct GuideRoute: SiteRoute {
    static let parentPath = GuidesIndexPage.routePath
    let slug: String

    var routePath: String { "\(Self.parentPath)/\(slug)" }
}

@Page(parent: GuidesIndexPage.self)
struct GuideDetailPage: DynamicPage {
    let document: MarkdownDocument<GuideFrontMatter>
    var route: GuideRoute { GuideRoute(slug: document.slug) }

    var metadata: PageMetadata {
        PageMetadata(title: document.frontMatter.title, description: document.frontMatter.summary)
    }

    var body: some View {
        MarkdownView(document.bodyMarkdown)
    }
}
```

## Parent-Checked Subtrees

Mount nested hierarchies directly on a parent page with `.children { ... }` and expand collections with `Pages(from:)`:

```swift
@Routes
func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
    HomePage()
    AboutPage()
        .children {
            ATSPage()
        }
    GuidesIndexPage()
        .children {
            Pages(from: GuidesStore.self) { doc in
                GuideDetailPage(document: doc)
            }
        }
    NotFoundPage()
}
```

### Static Guarantees

- Mounting `ATSPage` (`Parent == AboutPage`) at the site root or beneath `GuidesIndexPage` fails to compile.
- `RouteSubtree` automatically propagates ordered `NavigationCrumb` ancestors into every descendant's `RouteContext`, powering `SiteBreadcrumbs` without manually passing parent titles down the tree.

## Typed Links, Anchors & Navigation

Use `SiteLink`, `SiteNavLink`, `SiteBrandLink`, and `SiteBreadcrumbs` so internal links stay synchronized with your routes and automatically respect locale prefixes and mount subpaths:

```swift
// Declare checked in-page section anchors on a Page:
@Page("/")
struct HomePage: Page {
    enum Anchor: String, PageAnchor {
        case quickstart
        case guides
    }
    ...
}

// Link to pages, dynamic routes, or specific section anchors:
SiteNavLink(to: GuidesIndexPage.self) { Text(.navGuides) }
SiteLink(to: HomePage.self, anchor: .quickstart) { "Quick Start" }
SiteLink(to: GuideRoute(slug: "01-getting-started")) { "Read Guide 01" }
SiteBrandLink(mode: .chevronBack) { "Esperluette" }
```

- `SiteNavLink` sets `aria-current="page"` automatically for exact matches and nested descendants (while exact-matching `"/"`), which screen readers announce as the current page and CSS can style directly.
- `SiteBrandLink` defaults to `target: .parent`, navigating one level up on nested pages.

## Aliases & Locale Prefixes

Changing a URL breaks external links and bookmarks unless the old URL redirects to the new one. `SiteConfiguration.localePrefixStrategy` supports `.omitDefault` (clean default locale URLs such as `/guides`) and `.always` (`/en/guides`, `/fr/guides`). Built-in `RouteAliasGenerator` rules preserve legacy URLs automatically:

- `.inheritParentAliases`: propagates ancestor aliases onto nested descendants (`/about` alias `/cv` + child `ats` produces `/cv/ats`, `/en/cv/ats`, `/fr/cv/ats`).
- `.localePrefixes`: ensures every localized and unlocalized path accepts any supported locale prefix via HTTP 301 redirects (or HTML refresh stubs on GitHub Pages).
- `.stripPrefix("/lab")`: emits shorthand redirects such as `/lab/project` → `/project`.
