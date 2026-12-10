import type { AuditGroupSpec } from "../types.ts";

/**
 * Group 5: SEO, Links & Structured Data (10 checks)
 * Parity with Google Lighthouse SEO, Esperluette SEOArtifacts/SiteAuditor, OpenGraph, and JSON-LD.
 */
export const seoStructuredDataGroup: AuditGroupSpec = {
    name: "SEO, Links & Structured Data",
    fileName: "SEOAndStructuredData.audit",
    description:
        "Validates meta description, canonical, hreflang, crawlability, descriptive crawlable links, robots.txt + Content-Signal, sitemap.xml, OpenGraph cards, JSON-LD Schema.org, and live same-origin link/asset reachability.",
    supports: 1,
    tests: [
        {
            name: "metaDescription",
            description: "Ensure <meta name='description'> exists, is non-empty, and has a sensible length (40-175 chars) (Lighthouse: meta-description).",
            supports: 1,
            test: () => {
                const meta = document.querySelector("head meta[name='description']");
                const text = (meta?.getAttribute("content") || "").trim();
                const issues: string[] = [];
                let level: "pass" | "warn" | "fail" = "pass";
                if (!meta || !text) {
                    level = "fail";
                    issues.push("Missing or empty <meta name='description'>");
                } else if (text.length < 40 || text.length > 175) {
                    level = "warn";
                    issues.push("Meta description length is " + text.length + " chars (recommended 50-160)");
                }
                return { level, domNodes: meta ? [meta] : [], domAttributes: ["content"], length: text.length, issues };
            }
        },
        {
            name: "canonicalUrlValid",
            description: "Ensure <link rel='canonical'> is present, unique, and uses an absolute URL (Lighthouse: canonical).",
            supports: 1,
            test: () => {
                const links = Array.from(document.querySelectorAll("head link[rel='canonical']"));
                const issues: string[] = [];
                if (links.length === 0) issues.push("Missing <link rel='canonical'>");
                else if (links.length > 1) issues.push("Multiple <link rel='canonical'> elements (" + links.length + ")");
                const href = (links[0]?.getAttribute("href") || "").trim();
                if (links[0] && !/^https?:\/\//i.test(href)) issues.push("Canonical href must be an absolute URL: '" + href + "'");
                return {
                    level: issues.length ? "fail" : "pass",
                    domNodes: links,
                    domAttributes: ["href"],
                    canonical: href || null,
                    issues
                };
            }
        },
        {
            name: "hreflangAlternatesValid",
            description: "Validate <link rel='alternate' hreflang='...'> codes (BCP 47 or x-default) and absolute URLs (Lighthouse: hreflang).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const links = Array.from(document.querySelectorAll("head link[rel='alternate'][hreflang]"));
                if (!links.length) return { level: "pass", hreflangCount: 0 };
                const domNodes: Element[] = [];
                const issues: string[] = [];
                const seen = new Set<string>();
                for (const link of links) {
                    const hl = (link.getAttribute("hreflang") || "").trim();
                    const href = (link.getAttribute("href") || "").trim();
                    if (hl !== "x-default" && !H.isBCP47(hl)) {
                        domNodes.push(link);
                        issues.push("Invalid hreflang code: '" + hl + "'");
                    }
                    if (!/^https?:\/\//i.test(href)) {
                        domNodes.push(link);
                        issues.push("Relative hreflang URL for " + hl + ": '" + href + "'");
                    }
                    if (seen.has(hl.toLowerCase())) {
                        domNodes.push(link);
                        issues.push("Duplicate hreflang: " + hl);
                    }
                    seen.add(hl.toLowerCase());
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["hreflang", "href"],
                    hreflangs: Array.from(seen),
                    issues
                };
            }
        },
        {
            name: "crawlabilityAndHttpStatus",
            description: "Verify HTTP 200 status and that the page is not accidentally blocked by noindex (Lighthouse: is-crawlable, http-status-code).",
            supports: 1,
            test: async () => {
                const resp = await WebInspectorAudit.H.pageResponse();
                const metaRobots = document.querySelector("head meta[name='robots']");
                const metaVal = (metaRobots?.getAttribute("content") || "").toLowerCase();
                const headerVal = (resp.headers["x-robots-tag"] || "").toLowerCase();
                const issues: string[] = [];
                if (resp.status && resp.status >= 400) issues.push("HTTP error status " + resp.status);
                if (metaVal.includes("noindex")) issues.push("<meta name='robots'> contains noindex");
                if (headerVal.includes("noindex")) issues.push("X-Robots-Tag header contains noindex");
                return {
                    level: issues.length ? "warn" : "pass",
                    domNodes: metaRobots && metaVal.includes("noindex") ? [metaRobots] : [],
                    status: resp.status,
                    metaRobots: metaVal || null,
                    xRobotsTag: headerVal || null,
                    issues
                };
            }
        },
        {
            name: "descriptiveCrawlableLinks",
            description: "Ensure links have crawlable href values and avoid generic non-descriptive anchor text (Lighthouse: crawlable-anchors, link-text).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const generic = new Set([
                    "click here", "click this", "go", "here", "this", "start", "right here",
                    "more", "learn more", "read more", "cliquez ici", "en savoir plus"
                ]);
                const failNodes: Element[] = [];
                const warnNodes: Element[] = [];
                const issues: string[] = [];
                for (const a of document.querySelectorAll("a")) {
                    if (H.isHiddenFromAT(a)) continue;
                    const href = a.getAttribute("href");
                    if (href === null || !href.trim() || href.trim().toLowerCase().startsWith("javascript:")) {
                        if (!a.id && !a.getAttribute("name")) {
                            failNodes.push(a);
                            issues.push("Uncrawlable <a> without valid href");
                        }
                        continue;
                    }
                    const name = H.normalizeAlphaNum(H.accessibleName(a));
                    if (name && generic.has(name)) {
                        warnNodes.push(a);
                        issues.push("Generic link text: '" + name + "' -> " + href);
                    }
                }
                return {
                    level: failNodes.length ? "fail" : warnNodes.length ? "warn" : "pass",
                    domNodes: [...failNodes, ...warnNodes],
                    domAttributes: ["href", "aria-label"],
                    issues
                };
            }
        },
        {
            name: "robotsTxtAndContentSignals",
            description: "Fetch /robots.txt and verify User-agent, absolute Sitemap URL, and Content-Signal directives (Lighthouse: robots-txt, Esperluette).",
            supports: 1,
            test: async () => {
                const url = location.origin + "/robots.txt";
                const r = await WebInspectorAudit.H.fetchCached(url);
                if (!r.ok) return { level: "fail", url, status: r.status, issues: ["/robots.txt returned HTTP " + r.status] };
                const hasUA = /^User-agent:/im.test(r.text);
                const hasSitemap = /^Sitemap:\s*https?:\/\//im.test(r.text);
                const hasContentSignal = /^Content-Signal:/im.test(r.text);
                const issues: string[] = [];
                if (!hasUA) issues.push("robots.txt missing User-agent directive");
                if (!hasSitemap) issues.push("robots.txt missing absolute Sitemap: URL");
                return { level: !hasUA ? "fail" : issues.length ? "warn" : "pass", url, hasSitemap, hasContentSignal, issues };
            }
        },
        {
            name: "sitemapXmlReachable",
            description: "Verify /sitemap.xml is reachable and contains valid XML <urlset> or <sitemapindex> entries (Esperluette: SEOArtifacts).",
            supports: 1,
            test: async () => {
                const url = location.origin + "/sitemap.xml";
                const r = await WebInspectorAudit.H.fetchCached(url);
                if (!r.ok) return { level: "warn", url, status: r.status, issues: ["/sitemap.xml returned HTTP " + r.status] };
                const hasRoot = /<(urlset|sitemapindex)\b/i.test(r.text);
                const locCount = (r.text.match(/<loc>[^<]+<\/loc>/gi) || []).length;
                return { level: hasRoot && locCount > 0 ? "pass" : "fail", url, locCount };
            }
        },
        {
            name: "openGraphAndSocialCards",
            description: "Verify og:title, og:description, og:type, og:url, and og:image metadata (plus HEAD reachability of same-origin og:image).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const openGraph: Record<string, string | null> = {};
                const issues: string[] = [];
                for (const prop of ["og:title", "og:description", "og:type", "og:url", "og:image"]) {
                    const v = (document.querySelector("head meta[property='" + prop + "']")?.getAttribute("content") || "").trim();
                    openGraph[prop] = v || null;
                    if (!v) issues.push(prop);
                }
                let ogImageReachable: boolean | null = null;
                if (openGraph["og:image"]) {
                    try {
                        const u = new URL(openGraph["og:image"], location.href);
                        if (u.origin === location.origin) {
                            const head = await H.fetchCached(u.href, { method: "HEAD" });
                            ogImageReachable = head.ok;
                            if (!head.ok) issues.push("og:image unreachable (HTTP " + head.status + ")");
                        }
                    } catch {
                        // Ignore malformed og:image URL
                    }
                }
                return { level: issues.length ? "warn" : "pass", openGraph, ogImageReachable, issues };
            }
        },
        {
            name: "structuredDataJsonLd",
            description: "Parse every <script type='application/ld+json'> block and verify valid JSON with @context and @type/@graph (Lighthouse + Esperluette).",
            supports: 1,
            test: () => {
                const blocks = Array.from(document.querySelectorAll("script[type='application/ld+json']"));
                if (!blocks.length) return { level: "warn", count: 0, issues: ["No Schema.org JSON-LD structured data found"] };
                const domNodes: Element[] = [];
                const issues: string[] = [];
                const schemaTypes: string[] = [];
                blocks.forEach((block, i) => {
                    try {
                        const obj = JSON.parse(block.textContent || "") as Record<string, unknown>;
                        if (!obj["@context"]) {
                            domNodes.push(block);
                            issues.push("JSON-LD block #" + (i + 1) + " missing @context");
                        }
                        if (!obj["@type"] && !Array.isArray(obj["@graph"])) {
                            domNodes.push(block);
                            issues.push("JSON-LD block #" + (i + 1) + " missing @type or @graph");
                        }
                        if (obj["@type"]) schemaTypes.push(String(obj["@type"]));
                        if (Array.isArray(obj["@graph"])) {
                            for (const g of obj["@graph"] as Array<Record<string, unknown>>) {
                                if (g?.["@type"]) schemaTypes.push(String(g["@type"]));
                            }
                        }
                    } catch (e) {
                        domNodes.push(block);
                        issues.push("Invalid JSON-LD syntax in block #" + (i + 1) + ": " + String((e as Error)?.message || e));
                    }
                });
                return { level: domNodes.length ? "fail" : "pass", domNodes, blockCount: blocks.length, schemaTypes, issues };
            }
        },
        {
            name: "internalLinksAndAssetsReachable",
            description: "HEAD-check unique same-origin internal page links and icon/stylesheet assets for 404s (Esperluette: links.brokenInternal, assets.missing).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const targets = new Map<string, Element>();
                for (const el of document.querySelectorAll("a[href],link[rel~='icon'][href],link[rel='stylesheet'][href]")) {
                    const raw = (el.getAttribute("href") || "").trim();
                    if (!raw || raw.startsWith("#") || /^(mailto:|tel:|javascript:|data:)/i.test(raw)) continue;
                    try {
                        const u = new URL(raw, location.href);
                        if (u.origin === location.origin) {
                            u.hash = "";
                            if (!targets.has(u.href)) targets.set(u.href, el);
                        }
                    } catch {
                        // Ignore malformed href
                    }
                }
                const entries = Array.from(targets.entries()).slice(0, 35);
                const results = await Promise.all(
                    entries.map(async ([url, el]) => {
                        let r = await H.fetchCached(url, { method: "HEAD" });
                        if (!r.ok && r.status === 405) r = await H.fetchCached(url, { method: "GET" });
                        return { url, el, status: r.status, ok: r.ok };
                    })
                );
                const brokenUrls: string[] = [];
                const domNodes: Element[] = [];
                for (const item of results) {
                    if (!item.ok) {
                        brokenUrls.push(item.url + " (HTTP " + item.status + ")");
                        domNodes.push(item.el);
                    }
                }
                return {
                    level: brokenUrls.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["href"],
                    checkedCount: entries.length,
                    brokenUrls
                };
            }
        }
    ]
};
