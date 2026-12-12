---
title: "Security, Scoped Scripts & Deployment"
summary: "Plain-English guide to CSP, SRI, Trusted Types, COOP/COEP, per-route SiteScript, hosting presets, and Agent Discovery."
order: 6
category: "Operations"
---
Web security headers often look like opaque strings of keywords, so they are frequently copied carelessly or disabled altogether. Esperluette generates them directly from your typed site graph — and understanding what each header protects against takes only a minute:

| Header / Mechanism | Threat It Prevents | Esperluette Default |
| --- | --- | --- |
| **CSP (`Content-Security-Policy`)** | Cross-Site Scripting (XSS): tells the browser which scripts, styles, and connections are allowed to execute | `script-src 'none'` on every static page |
| **SRI (`integrity="sha256-..."`)** | Compromised CDN or tampered script file: browser refuses to run the file if its SHA-256 hash does not match | Automatic on every external `SiteScript` and `ReactiveJSCompiler` module |
| **Trusted Types (`require-trusted-types-for 'script'`)** | DOM-based XSS via dangerous sinks like `innerHTML` or arbitrary `new Worker(untrustedURL)` | Enforced on Ampersand apps (`trusted-types esperluette`) |
| **COOP / COEP / CORP** | Cross-origin side-channel leaks; also required by browsers before enabling `SharedArrayBuffer` and high-resolution timers | Optional `crossOriginIsolated: true` on `ReactiveStreamingSSR` & `AmpersandHTTP` |

## Zero-JS Global CSP & Per-Route `SiteScript`

By default, every static Esperluette page ships with `Content-Security-Policy: script-src 'none'` — even if an attacker somehow injected a `<script>` tag, the browser would refuse to run it.

When one specific static page (such as `/404` using `NotFoundPlayground`) needs a small progressive-enhancement script, opt in on that page alone via `PageMetadata.scripts`:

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

    var body: some View {
        h1("404")
    }
}
```

- External scripts are written to content-hashed paths (`/assets/js/<stem>.<hash>.js`) with automatic `integrity="sha256-..."` and `crossorigin="anonymous"`.
- Inline scripts escape `</script>` breakouts via `AemiHTML.HTMLScriptEscape` and contribute exact `'sha256-...'` CSP hashes.
- `_headers` and `_worker.js` scope the relaxed CSP strictly to that route (including HTTP `404` → `"/404.html"`), leaving every other page locked at `script-src 'none'`.

## Hosting Presets

Choose the preset matching your deployment platform in `SiteConfiguration`:

| Preset | Emitted Edge Artifacts | Subpath & Redirect Handling |
| --- | --- | --- |
| `.cloudflarePages` | `_headers`, `_redirects`, optional `_worker.js` | Native edge 301 redirects & route-scoped CSP |
| `.githubPages` | `.nojekyll`, HTML `<meta http-equiv="refresh">` stubs | Auto-mounts `siteBaseURL` subpaths (for example `/Esperluette`) |
| `.genericStatic` | Precompressed `.zst`, `.br`, `.gz` sidecars | Standard static file server layout |

## Agent Discovery & Artifact Auto-Discovery

Enable `AgentDiscoveryConfig` to make your site cleanly consumable by both humans and automated agents:

- RFC 9727 `/.well-known/api-catalog`
- MCP Server Card and Agent Skills manifests
- Clean Markdown page twins served automatically on `Accept: text/markdown`

Any extra files staged via `.mergeDirectory`, `.copyItem`, `.cachedPDFs`, or `.customOutput(paths:)` are automatically registered with `SiteAuditor`, so internal links to generated artifacts are verified without maintaining manual allowlists.
