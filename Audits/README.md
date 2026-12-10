# safari-web-audit

A modular, zero-dependency, shareable **Safari Web Inspector Audit** (`.audit`) framework with **118 automated checks across 7 pillars**, combining:

- **W3C / WHATWG HTML5 & SVG 2 Conformance** (24 checks) — Nu HTML Checker & Esperluette `WHATWGValidator` parity (`doctype`, early UTF-8 charset, duplicate head metadata, BCP 47 `lang`/`xml:lang`, obsolete elements, unique valid IDs, dangling IDREFs, interactive/landmark/sectioning/list/`<dl>`/`<p>`/`<picture>`/`<figure>`/`<label>` content models, `<form>`/`<input>`/`<button>` attributes, `href`/`src`/`srcset` syntax, table column-count consistency, SVG `viewBox` & `<use>` targets, `<time datetime>`, Web App Manifest & `theme-color`).
- **Accessibility — WCAG 2.1 / 2.2 AA & AAA, WAI-ARIA 1.2, Apple Safari `Accessibility.audit` & axe-core 4.14** (31 checks) — all WAI-ARIA required children/parents/attributes/allowed-attributes, valid/non-deprecated roles, `aria-labeledby` spelling, naming-prohibited & presentation conflicts, `aria-hidden` focusable/body rules, landmarks + unique landmark naming (WCAG 1.3.1), skip links, live regions, single `<h1>` & heading hierarchy, link/button/dialog/widget/media alt names, identical-links-same-purpose (WCAG 2.4.4), form labels & hidden-label detection (WCAG 4.1.2), fieldset/legend & `aria-invalid` error linkage (WCAG 3.3.1), Label-in-Name (WCAG 2.5.3), composited AA & advisory AAA color contrast (WCAG 1.4.3 / 1.4.6), non-text UI control contrast (WCAG 1.4.11), text spacing & reflow clipping (WCAG 1.4.10 / 1.4.12), focus-visible outline preservation (WCAG 2.4.7), keyboard reachability (WCAG 2.1.1), touch target size with 24px spacing exception (WCAG 2.2 SC 2.5.8), autoplay media & motion safety (WCAG 1.4.2 / 2.2.2), tables/frames, and descendant `[lang]`.
- **Performance & Core Web Vitals — Google Lighthouse 13 & Chrome MWG** (15 checks) — TTFB/redirects, FCP/LCP & above-the-fold lazy loading, CLS, DOM size/depth/width, 100 KiB HTML & transfer weight budgets, explicit image dimensions & aspect ratio/oversizing, modern codecs (JXL/AVIF/WebP) + MIME & duplicate image fetch detection, render-blocking resources, HTTP/2-3, `/assets/*` immutable `Cache-Control` (catching conflicting `max-age=0`), `@font-face` `font-display`, JS/3P footprint, long tasks, Speculation Rules & preload validity, and mobile viewport.
- **Security & OWASP Top 10:2025 / ASVS 5.0 + Best Practices** (20 checks) — HTTPS/mixed content, zero inline `style="..."`/`on*=`/`javascript:`, external `rel="noopener"`, strict CSP + live SHA-256 inline `<script>`/`<style>` hash verification, deep CSP3 directive hardening, Trusted Types (`require-trusted-types-for`), HSTS/nosniff/COOP/CORP/clickjacking/`Permissions-Policy` (`interest-cohort` deprecation), Referrer-Policy strength, Subresource Integrity (SRI, OWASP A08), cookie `HttpOnly` exposure (ASVS V3), client-side secret/token leakage scan (OWASP A02), server version fingerprinting, form HTTPS/POST transport security, `<iframe>` sandbox isolation, CORS safety (OWASP A05), paste allowed, deprecated meta/AppCache, and RFC 9116 `/.well-known/security.txt`.
- **SEO, Links & Structured Data** (10 checks) — meta description, canonical, `hreflang`, HTTP 200 & crawlability, descriptive crawlable links, `/robots.txt` + `Content-Signal`, `/sitemap.xml`, OpenGraph + `og:url` + `og:image` reachability, Schema.org JSON-LD validation, and live HEAD reachability of same-origin internal links & assets.
- **Agentic Web & AI Discovery — Lighthouse 13.7 + ARD 1.0 + WebMCP + MCP** (8 checks) — `/llms.txt`, Markdown twin + `Accept: text/markdown` negotiation, ARD 1.0 (`/.well-known/ai-catalog.json` / `ard.json` enforcing `profile="urn:air:agent-skills"` and 2–5 `representativeQueries`), MCP Server Card (SEP-1649), Agent Skills Index (RFC v0.2.0 + `SKILL.md` reachability), API Catalog (RFC 9727), WebMCP form coverage, and Agent Accessibility Tree health.
- **CSS, Visual Polish & Design System — W3C CSS + `AemiCSSLinter`** (10 checks) — balanced CSS delimiters/strings/comments, `color-scheme` dark mode, `prefers-reduced-motion` & `prefers-reduced-transparency`, zero horizontal viewport overflow, SVG hygiene & un-deduplicated inline SVG detection, zero broken media/fonts, `AemiCSSLinter` anti-patterns (`@import`, `transition: all`, extreme `z-index`, excessive `!important`), `@media print` readiness, `forced-colors` / `prefers-contrast` readiness, and `decoding="async"` on raster images.

## Import into Safari Web Inspector

1. Enable **Safari → Settings → Advanced → Show features for web developers**.
2. Open **Develop → Show Web Inspector** (`⌥⌘I`) and switch to the **Audit** tab.
3. Click **Import…** (or drag and drop):
   - **`dist/WebQualitySuite.audit`** — the full 7-pillar suite (**118 checks** in 7 collapsible groups).
   - Or any standalone category pack in `dist/`:
     - `dist/HTMLAndW3C.audit` (24 checks)
     - `dist/Accessibility.audit` (31 checks)
     - `dist/Performance.audit` (15 checks)
     - `dist/SecurityAndBestPractices.audit` (20 checks)
     - `dist/SEOAndStructuredData.audit` (10 checks)
     - `dist/AgenticWeb.audit` (8 checks)
     - `dist/CSSAndDesignQuality.audit` (10 checks)
4. Click **Start** (`▶`). Failing/warning DOM nodes highlight directly in the Safari Elements inspector.

## Run from the Terminal in Real macOS WebKit (`WKWebView`)

```bash
swift scripts/run-webkit.swift dist/WebQualitySuite.audit https://gcqd.fr/
swift scripts/run-webkit.swift dist/WebQualitySuite.audit https://gcqd.fr/ --width 390 --height 844
swift scripts/run-webkit.swift dist/WebQualitySuite.audit https://aemi.studio/
```

## Build, Test & Extend (Bun + Strict TypeScript)

Requires [Bun](https://bun.sh) (`>= 1.1`) with zero external dependencies (`node_modules` is not needed):

```bash
bun run build   # Compiles src/**/*.ts -> dist/*.audit with WebKit template-literal escaping & verification
bun test        # Runs schema, escaping round-trip, WCAG/CSP helper, freshness, and source-discipline tests
bun run check   # Runs build + test together
```

Every check is authored in strict TypeScript (`src/groups/*.ts`) with shared helpers in `src/setup.ts`. `scripts/build.ts` automatically escapes `\` and `${` for WebKit's `InspectorAuditAgent::run()` template-literal `eval` wrapper and validates every `setup` and `test` through WebKit's exact wrapper before writing `dist/*.audit`.
