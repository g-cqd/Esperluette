---
title: "Security, Scoped Scripts & Deployment"
summary: "Zero-JS global CSP, per-route SiteScript with SRI, HostingTarget presets, and Agent Discovery."
order: 6
category: "Operations"
---
Security headers, Subresource Integrity, and deployment artifacts are generated directly from your typed site graph.

## Zero-JS Global CSP & Per-Route `SiteScript`

By default, every route ships with `Content-Security-Policy: script-src 'none'`. When a specific page (such as `/404` using `NotFoundPlayground`) opts into JavaScript via `PageMetadata.scripts`:

```swift
@Page(error: .notFound)
struct NotFoundPage: Page {
    @Environment(\.route) private var route

    var metadata: PageMetadata {
        PageMetadata(
            title: .metaNotFoundTitle,
            description: .metaNotFoundDescription,
            scripts: [
                NotFoundPlayground.script(
                    host: route.siteHost,
                    routes: [.page(HomePage.self), .page(GuidesIndexPage.self)],
                    mountPrefix: route.mountPrefix
                )
            ]
        )
    }
    ...
}
```

- External scripts are content-hashed under `/assets/js/<stem>.<hash>.js` with automatic `integrity="sha256-..."` and `crossorigin="anonymous"`.
- Inline scripts escape `</script>` breakouts and contribute exact `'sha256-...'` hashes.
- `_headers` and `_worker.js` scope the relaxed CSP strictly to that route (including HTTP `404` -> `"/404.html"`), keeping every other page at `script-src 'none'`.

## Hosting Presets

| Preset | Emitted Edge Artifacts | Subpath & Redirect Handling |
| --- | --- | --- |
| `.cloudflarePages` | `_headers`, `_redirects`, optional `_worker.js` | Native edge 301 redirects & route-scoped CSP |
| `.githubPages` | `.nojekyll`, HTML `<meta http-equiv="refresh">` stubs | Auto-mounts `siteBaseURL` subpaths (e.g. `/Esperluette`) |
| `.genericStatic` | Precompressed `.zst`, `.br`, `.gz` sidecars | Standard static server layout |

## Agent Discovery & Artifact Auto-Discovery

Enable `AgentDiscoveryConfig` to emit RFC 9727 `/.well-known/api-catalog`, MCP Server Card, Agent Skills, and Markdown twins (`Accept: text/markdown`). Files staged via `.mergeDirectory`, `.copyItem`, `.cachedPDFs`, and `.customOutput(paths:)` are auto-registered with `SiteAuditor` without manual `additionalKnownPaths` lists.
