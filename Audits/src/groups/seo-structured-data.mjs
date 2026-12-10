// Group 5: SEO, Links & Structured Data
// Transcribes Google Lighthouse SEO, Esperluette SEOArtifacts / SiteAuditor link+asset checks, and OG/JSON-LD gates.

export const seoStructuredDataGroup = {
    name: "SEO, Links & Structured Data",
    fileName: "SEOAndStructuredData.audit",
    description: "Validates meta description, canonical, hreflang, crawlability, descriptive crawlable links, robots.txt + Content-Signal, sitemap.xml, OpenGraph cards, JSON-LD Schema.org, and live same-origin link/asset reachability.",
    supports: 1,
    tests: [
        {
            name: "metaDescription",
            description: "Ensure <meta name=\"description\"> exists, is non-empty, and has a sensible length (50-160 chars recommended) (Lighthouse: meta-description).",
            supports: 1,
            test: function () {
                var meta = document.querySelector("head meta[name=\"description\"]");
                var text = (meta && meta.getAttribute("content") || "").trim();
                var level = "pass";
                var issues = [];
                if (!meta || !text) {
                    level = "fail";
                    issues.push("Missing or empty <meta name=\"description\">");
                } else if (text.length < 40 || text.length > 175) {
                    level = "warn";
                    issues.push("Meta description length is " + text.length + " chars (recommended 50-160)");
                }
                return {
                    level: level,
                    domNodes: meta ? [meta] : [],
                    domAttributes: ["content"],
                    length: text.length,
                    issues: issues
                };
            }
        },
        {
            name: "canonicalUrlValid",
            description: "Ensure <link rel=\"canonical\"> is present, unique, and uses an absolute URL (Lighthouse: canonical).",
            supports: 1,
            test: function () {
                var links = Array.from(document.querySelectorAll("head link[rel=\"canonical\"]"));
                var issues = [];
                if (links.length === 0) issues.push("Missing <link rel=\"canonical\">");
                else if (links.length > 1) issues.push("Multiple <link rel=\"canonical\"> elements (" + links.length + ")");
                var href = links[0] ? (links[0].getAttribute("href") || "").trim() : "";
                if (links[0] && !/^https?:\/\//i.test(href)) {
                    issues.push("Canonical href must be an absolute URL: \"" + href + "\"");
                }
                return {
                    level: issues.length ? "fail" : "pass",
                    domNodes: links,
                    domAttributes: ["href"],
                    canonical: href || null,
                    issues: issues
                };
            }
        },
        {
            name: "hreflangAlternatesValid",
            description: "Validate <link rel=\"alternate\" hreflang=\"...\"> codes (BCP 47 or x-default) and absolute URLs (Lighthouse: hreflang).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var links = Array.from(document.querySelectorAll("head link[rel=\"alternate\"][hreflang]"));
                if (links.length === 0) return { level: "pass", hreflangCount: 0 };
                var domNodes = [];
                var issues = [];
                var seenLangs = new Set();
                for (var i = 0; i < links.length; i++) {
                    var hl = (links[i].getAttribute("hreflang") || "").trim();
                    var href = (links[i].getAttribute("href") || "").trim();
                    if (hl !== "x-default" && !H.isBCP47(hl)) {
                        domNodes.push(links[i]);
                        issues.push("Invalid hreflang code: \"" + hl + "\"");
                    }
                    if (!/^https?:\/\//i.test(href)) {
                        domNodes.push(links[i]);
                        issues.push("Relative hreflang URL for " + hl + ": \"" + href + "\"");
                    }
                    if (seenLangs.has(hl.toLowerCase())) {
                        domNodes.push(links[i]);
                        issues.push("Duplicate hreflang: " + hl);
                    }
                    seenLangs.add(hl.toLowerCase());
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["hreflang", "href"],
                    hreflangs: Array.from(seenLangs),
                    issues: issues
                };
            }
        },
        {
            name: "crawlabilityAndHttpStatus",
            description: "Verify HTTP 200 status and that the page is not accidentally blocked by noindex in <meta name=\"robots\"> or X-Robots-Tag (Lighthouse: is-crawlable, http-status-code).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var resp = await H.pageResponse();
                var metaRobots = document.querySelector("head meta[name=\"robots\"]");
                var metaVal = (metaRobots && metaRobots.getAttribute("content") || "").toLowerCase();
                var headerVal = (resp.headers["x-robots-tag"] || "").toLowerCase();
                var issues = [];
                if (resp.status && resp.status >= 400) issues.push("HTTP error status " + resp.status);
                if (metaVal.indexOf("noindex") !== -1) issues.push("<meta name=\"robots\"> contains noindex");
                if (headerVal.indexOf("noindex") !== -1) issues.push("X-Robots-Tag header contains noindex");
                return {
                    level: issues.length ? "warn" : "pass",
                    domNodes: metaRobots && metaVal.indexOf("noindex") !== -1 ? [metaRobots] : [],
                    status: resp.status,
                    metaRobots: metaVal || null,
                    xRobotsTag: headerVal || null,
                    issues: issues
                };
            }
        },
        {
            name: "descriptiveCrawlableLinks",
            description: "Ensure links have crawlable href values and avoid generic non-descriptive anchor text like 'click here' or 'learn more' (Lighthouse: crawlable-anchors, link-text).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var generic = new Set(["click here", "click this", "go", "here", "this", "start", "right here", "more", "learn more", "read more", "cliquez ici", "en savoir plus"]);
                var links = document.querySelectorAll("a");
                var failNodes = [];
                var warnNodes = [];
                var issues = [];
                for (var i = 0; i < links.length; i++) {
                    var a = links[i];
                    if (H.isHiddenFromAT(a)) continue;
                    var href = a.getAttribute("href");
                    if (href === null || href.trim() === "" || href.trim().toLowerCase().indexOf("javascript:") === 0) {
                        if (!a.id && !a.getAttribute("name")) {
                            failNodes.push(a);
                            issues.push("Uncrawlable <a> without valid href");
                        }
                        continue;
                    }
                    var name = H.accessibleName(a).toLowerCase().replace(/[^\p{L}\p{N}\s]+/gu, " ").replace(/\s+/g, " ").trim();
                    if (name && generic.has(name)) {
                        warnNodes.push(a);
                        issues.push("Generic link text: \"" + name + "\" -> " + href);
                    }
                }
                return {
                    level: failNodes.length ? "fail" : (warnNodes.length ? "warn" : "pass"),
                    domNodes: failNodes.concat(warnNodes),
                    domAttributes: ["href", "aria-label"],
                    issues: issues
                };
            }
        },
        {
            name: "robotsTxtAndContentSignals",
            description: "Fetch /robots.txt and verify valid syntax, Sitemap directive, and optional Content-Signal directives (Lighthouse: robots-txt, Esperluette: SEOArtifacts).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var url = location.origin + "/robots.txt";
                var r = await H.fetchCached(url, { method: "GET" });
                if (!r.ok) return { level: "fail", url: url, status: r.status, issues: ["/robots.txt returned HTTP " + r.status] };
                var hasUA = /^User-agent:/im.test(r.text);
                var hasSitemap = /^Sitemap:\s*https?:\/\//im.test(r.text);
                var hasSignal = /^Content-Signal:/im.test(r.text);
                var issues = [];
                if (!hasUA) issues.push("robots.txt missing User-agent directive");
                if (!hasSitemap) issues.push("robots.txt missing absolute Sitemap: URL");
                return {
                    level: !hasUA ? "fail" : (issues.length ? "warn" : "pass"),
                    url: url,
                    hasSitemap: hasSitemap,
                    hasContentSignal: hasSignal,
                    issues: issues
                };
            }
        },
        {
            name: "sitemapXmlReachable",
            description: "Verify /sitemap.xml is reachable and contains valid XML <urlset> or <sitemapindex> entries (Esperluette: SEOArtifacts).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var url = location.origin + "/sitemap.xml";
                var r = await H.fetchCached(url, { method: "GET" });
                if (!r.ok) return { level: "warn", url: url, status: r.status, issues: ["/sitemap.xml returned HTTP " + r.status] };
                var hasRoot = /<(urlset|sitemapindex)\b/i.test(r.text);
                var locs = (r.text.match(/<loc>[^<]+<\/loc>/gi) || []).length;
                return {
                    level: (hasRoot && locs > 0) ? "pass" : "fail",
                    url: url,
                    locCount: locs
                };
            }
        },
        {
            name: "openGraphAndSocialCards",
            description: "Verify og:title, og:description, og:type, og:url, and og:image metadata (plus HEAD reachability of same-origin og:image) (gcqd.fr / aemi.studio OG card CI gate).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var required = ["og:title", "og:description", "og:type", "og:url", "og:image"];
                var found = {};
                var missing = [];
                for (var i = 0; i < required.length; i++) {
                    var m = document.querySelector("head meta[property=\"" + required[i] + "\"]");
                    var v = (m && m.getAttribute("content") || "").trim();
                    found[required[i]] = v || null;
                    if (!v) missing.push(required[i]);
                }
                var imageOk = null;
                if (found["og:image"]) {
                    try {
                        var u = new URL(found["og:image"], location.href);
                        if (u.origin === location.origin) {
                            var head = await H.fetchCached(u.href, { method: "HEAD" });
                            imageOk = head.ok;
                            if (!head.ok) missing.push("og:image unreachable (HTTP " + head.status + ")");
                        }
                    } catch (e) {}
                }
                return {
                    level: missing.length ? "warn" : "pass",
                    openGraph: found,
                    ogImageReachable: imageOk,
                    issues: missing
                };
            }
        },
        {
            name: "structuredDataJsonLd",
            description: "Parse every <script type=\"application/ld+json\"> block and verify valid JSON with @context and @type (Lighthouse: structured-data, Esperluette: JSONLDEncoder).",
            supports: 1,
            test: function () {
                var blocks = Array.from(document.querySelectorAll("script[type=\"application/ld+json\"]"));
                if (blocks.length === 0) return { level: "warn", count: 0, issues: ["No Schema.org JSON-LD structured data found"] };
                var domNodes = [];
                var issues = [];
                var types = [];
                for (var i = 0; i < blocks.length; i++) {
                    try {
                        var obj = JSON.parse(blocks[i].textContent || "");
                        if (!obj["@context"]) {
                            domNodes.push(blocks[i]);
                            issues.push("JSON-LD block #" + (i + 1) + " missing @context");
                        }
                        if (!obj["@type"] && !Array.isArray(obj["@graph"])) {
                            domNodes.push(blocks[i]);
                            issues.push("JSON-LD block #" + (i + 1) + " missing @type or @graph");
                        }
                        if (obj["@type"]) types.push(String(obj["@type"]));
                        if (Array.isArray(obj["@graph"])) {
                            obj["@graph"].forEach(function (g) { if (g && g["@type"]) types.push(String(g["@type"])); });
                        }
                    } catch (e) {
                        domNodes.push(blocks[i]);
                        issues.push("Invalid JSON-LD syntax in block #" + (i + 1) + ": " + String(e.message || e));
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    blockCount: blocks.length,
                    schemaTypes: types,
                    issues: issues
                };
            }
        },
        {
            name: "internalLinksAndAssetsReachable",
            description: "HEAD-check unique same-origin internal page links and icon/stylesheet/media assets for 404s (Esperluette: links.brokenInternal, assets.missing).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var targets = new Map();
                var links = document.querySelectorAll("a[href], link[rel~=\"icon\"][href], link[rel=\"stylesheet\"][href]");
                for (var i = 0; i < links.length; i++) {
                    var raw = (links[i].getAttribute("href") || "").trim();
                    if (!raw || raw.indexOf("#") === 0 || /^(mailto:|tel:|javascript:|data:)/i.test(raw)) continue;
                    try {
                        var u = new URL(raw, location.href);
                        if (u.origin === location.origin) {
                            u.hash = "";
                            if (!targets.has(u.href)) targets.set(u.href, links[i]);
                        }
                    } catch (e) {}
                }
                var entries = Array.from(targets.entries()).slice(0, 35);
                var broken = [];
                var domNodes = [];
                var results = await Promise.all(entries.map(async function (pair) {
                    var r = await H.fetchCached(pair[0], { method: "HEAD" });
                    if (!r.ok && r.status === 405) r = await H.fetchCached(pair[0], { method: "GET" });
                    return { url: pair[0], el: pair[1], status: r.status, ok: r.ok };
                }));
                for (var j = 0; j < results.length; j++) {
                    if (!results[j].ok) {
                        broken.push(results[j].url + " (HTTP " + results[j].status + ")");
                        domNodes.push(results[j].el);
                    }
                }
                return {
                    level: broken.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["href"],
                    checkedCount: entries.length,
                    brokenUrls: broken
                };
            }
        }
    ]
};
