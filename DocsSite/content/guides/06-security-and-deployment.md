---
title: "Security, Scoped Scripts & Deployment"
summary: "Zero-JS global CSP, per-route SiteScript with SRI, Cloudflare artifacts, and Agent Discovery."
order: 6
category: "Operations"
---
## Zero-JS Default & Per-Route `SiteScript`

By default, every emitted route receives `Content-Security-Policy: script-src 'none'`. When a specific page (such as `/404` with `NotFoundPlayground`) attaches a `SiteScript` via `PageMetadata.scripts`:

- External scripts are content-hashed under `/assets/js/<stem>.<hash>.js` with automatic `integrity="sha256-..."` and `crossorigin="anonymous"`.
- Inline scripts escape `</script>` breakouts and contribute exact `'sha256-...'` hashes.
- `_headers` and `_worker.js` emit a route-scoped CSP override strictly for that route (including HTTP `404` -> `"/404.html"`), keeping every other page at `script-src 'none'`.

## Agent Discovery & Static Artifact Auto-Discovery

Enable `AgentDiscoveryConfig` to emit RFC 9727 `/.well-known/api-catalog`, MCP Server Card, Agent Skills, and Markdown twins (`Accept: text/markdown`). Staged files in `assets/`, `public/`, `.well-known/`, `.cachedPDFs`, and `.customOutput(paths:)` are auto-registered with `SiteAuditor` — zero manual `additionalKnownPaths` bookkeeping.
