import type { AuditGroupSpec } from "../types.ts";

/**
 * Group 3: Performance & Core Web Vitals (15 checks)
 * Parity with Google Lighthouse 13 Performance & Insights, Chrome MWG, and Esperluette budgets.
 */
export const performanceGroup: AuditGroupSpec = {
    name: "Performance & Core Web Vitals",
    fileName: "Performance.audit",
    description:
        "Measures TTFB, FCP/LCP, CLS, DOM size, transfer budgets, image sizing/aspect ratio/codecs, duplicate image loads, HTTP/2-3, immutable Cache-Control, font-display, JS/3P footprint, and Speculation Rules.",
    supports: 1,
    tests: [
        {
            name: "navigationAndTTFB",
            description: "Check navigation TTFB (<= 200ms pass, <= 800ms warn) and avoid redirect chains (Lighthouse: server-response-time, redirects, document-latency-insight).",
            supports: 1,
            test: () => {
                const nav = performance.getEntriesByType("navigation")[0] as PerformanceNavigationTiming | undefined;
                if (!nav) return { level: "unsupported", reason: "PerformanceNavigationTiming unavailable" };
                const ttfbMs = Math.round(nav.responseStart - nav.requestStart);
                const redirectCount = nav.redirectCount || 0;
                const level = ttfbMs > 800 || redirectCount > 1 ? "fail" : ttfbMs > 200 || redirectCount > 0 ? "warn" : "pass";
                return {
                    level,
                    ttfbMs,
                    domContentLoadedMs: Math.round(nav.domContentLoadedEventEnd),
                    loadMs: Math.round(nav.loadEventEnd),
                    redirectCount,
                    protocol: nav.nextHopProtocol || "unknown"
                };
            }
        },
        {
            name: "paintTimingFCPAndLCP",
            description: "Inspect FCP (<= 1800ms), LCP (<= 2500ms), and verify above-the-fold images are not lazy-loaded (Lighthouse: fcp, lcp, lcp-discovery-insight).",
            supports: 1,
            test: () => {
                const fcpEntry = performance.getEntriesByType("paint").find((e) => e.name === "first-contentful-paint");
                const fcpMs = fcpEntry ? Math.round(fcpEntry.startTime) : null;
                const lcpEntries = performance.getEntriesByType("largest-contentful-paint");
                const lcpMs = lcpEntries.length ? Math.round(lcpEntries[lcpEntries.length - 1].startTime) : null;
                const lazyAboveFold = Array.from(document.querySelectorAll("img[loading='lazy']")).filter((img) => {
                    const r = img.getBoundingClientRect();
                    return r.width > 0 && r.height > 0 && r.top < window.innerHeight && r.bottom > 0;
                });
                const level =
                    (fcpMs !== null && fcpMs > 3000) || (lcpMs !== null && lcpMs > 4000) || lazyAboveFold.length
                        ? "fail"
                        : (fcpMs !== null && fcpMs > 1800) || (lcpMs !== null && lcpMs > 2500)
                          ? "warn"
                          : "pass";
                return { level, domNodes: lazyAboveFold, domAttributes: ["loading", "fetchpriority"], fcpMs, lcpMs };
            }
        },
        {
            name: "cumulativeLayoutShift",
            description: "Verify Cumulative Layout Shift (CLS <= 0.1 pass, <= 0.25 warn) (Lighthouse: cumulative-layout-shift).",
            supports: 1,
            test: () => {
                const shifts = performance.getEntriesByType("layout-shift") as Array<
                    PerformanceEntry & { hadRecentInput?: boolean; value?: number }
                >;
                let raw = 0;
                for (const s of shifts) {
                    if (!s.hadRecentInput) raw += s.value || 0;
                }
                const cls = Math.round(raw * 10000) / 10000;
                return { level: cls > 0.25 ? "fail" : cls > 0.1 ? "warn" : "pass", cls, shiftEntries: shifts.length };
            }
        },
        {
            name: "domSizeBudget",
            description: "Verify DOM element count (<= 800 pass, <= 1500 warn), max depth (<= 32), and max children per parent (<= 60) (Lighthouse: dom-size-insight).",
            supports: 1,
            test: () => {
                const total = document.getElementsByTagName("*").length;
                let maxDepth = 0;
                let maxChildren = 0;
                let deepest: Element | null = null;
                let widest: Element | null = null;
                const walk = (node: Element, depth: number): void => {
                    if (depth > maxDepth) {
                        maxDepth = depth;
                        deepest = node;
                    }
                    if (node.children.length > maxChildren) {
                        maxChildren = node.children.length;
                        widest = node;
                    }
                    for (const child of node.children) walk(child, depth + 1);
                };
                if (document.documentElement) walk(document.documentElement, 1);
                const level =
                    total > 1500 || maxDepth > 40 || maxChildren > 120
                        ? "fail"
                        : total > 800 || maxDepth > 32 || maxChildren > 60
                          ? "warn"
                          : "pass";
                const domNodes: Element[] = [];
                if (level !== "pass") {
                    if (deepest) domNodes.push(deepest);
                    if (widest && widest !== deepest) domNodes.push(widest);
                }
                return { level, domNodes, totalElements: total, maxDepth, maxChildren };
            }
        },
        {
            name: "htmlAndTotalTransferByteWeight",
            description: "Check HTML document size against Esperluette's 100 KiB budget and total transfer weight (Esperluette: budget.htmlBytes, Lighthouse: total-byte-weight).",
            supports: 1,
            test: () => {
                const nav = performance.getEntriesByType("navigation")[0] as PerformanceNavigationTiming | undefined;
                const htmlDecodedBytes = nav?.decodedBodySize || document.documentElement.outerHTML.length;
                const htmlTransferBytes = nav?.transferSize || 0;
                const resources = performance.getEntriesByType("resource") as PerformanceResourceTiming[];
                const totalTransferBytes = resources.reduce((sum, r) => sum + (r.transferSize || 0), htmlTransferBytes);
                const level =
                    htmlDecodedBytes > 100 * 1024 || totalTransferBytes > 1600 * 1024
                        ? "fail"
                        : htmlTransferBytes > 50 * 1024 || totalTransferBytes > 500 * 1024
                          ? "warn"
                          : "pass";
                return {
                    level,
                    htmlDecodedBytes,
                    htmlTransferBytes,
                    totalTransferBytes,
                    requestCount: resources.length + 1
                };
            }
        },
        {
            name: "imageDimensionsAndAspectRatio",
            description: "Ensure every <img> has explicit width & height, loaded cleanly, matches natural aspect ratio, and is not massively oversized (Esperluette + Lighthouse).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const failNodes: Element[] = [];
                const warnNodes: Element[] = [];
                const issues: string[] = [];
                const dpr = window.devicePixelRatio || 1;
                for (const img of document.querySelectorAll("img")) {
                    if (H.isHiddenByCSS(img)) continue;
                    if (!img.hasAttribute("width") || !img.hasAttribute("height")) {
                        failNodes.push(img);
                        issues.push("<img> missing explicit width/height: " + (img.currentSrc || img.src));
                    }
                    if (img.complete && img.naturalWidth === 0) {
                        failNodes.push(img);
                        issues.push("Broken image (naturalWidth=0): " + (img.currentSrc || img.src));
                        continue;
                    }
                    const r = img.getBoundingClientRect();
                    if (img.naturalWidth > 0 && img.naturalHeight > 0 && r.width > 1 && r.height > 1) {
                        const natAR = img.naturalWidth / img.naturalHeight;
                        const dispAR = r.width / r.height;
                        const arDiff = Math.abs(natAR - dispAR) / Math.max(natAR, dispAR);
                        const fit = getComputedStyle(img).objectFit;
                        if (arDiff > 0.12 && fit !== "cover" && fit !== "contain") {
                            warnNodes.push(img);
                            issues.push("Aspect ratio mismatch (" + natAR.toFixed(2) + " natural vs " + dispAR.toFixed(2) + " displayed)");
                        }
                        const expectedW = r.width * dpr;
                        if (img.naturalWidth > expectedW * 4 && img.naturalWidth > 512) {
                            warnNodes.push(img);
                            issues.push("Oversized image (" + img.naturalWidth + "px natural for " + Math.round(expectedW) + "px DPR-adjusted)");
                        }
                    }
                }
                return {
                    level: failNodes.length ? "fail" : warnNodes.length ? "warn" : "pass",
                    domNodes: [...failNodes, ...warnNodes],
                    domAttributes: ["width", "height", "src", "srcset", "sizes"],
                    issues
                };
            }
        },
        {
            name: "modernImageCodecsAndNoDuplicateLoads",
            description: "Verify raster images offer modern codecs (JXL/AVIF/WebP), serve image/* MIME types, and avoid duplicate network image fetches (Lighthouse + Esperluette).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const warnNodes: Element[] = [];
                const failNodes: Element[] = [];
                const issues: string[] = [];
                const imgCounts = new Map<string, number>();
                for (const e of performance.getEntriesByType("resource") as PerformanceResourceTiming[]) {
                    if ((e.initiatorType === "img" || e.initiatorType === "css") && !e.name.startsWith("data:")) {
                        imgCounts.set(e.name, (imgCounts.get(e.name) || 0) + 1);
                    }
                }
                for (const img of document.querySelectorAll("img")) {
                    const src = img.currentSrc || img.getAttribute("src") || "";
                    if (!src || src.startsWith("data:") || /\.svg(\?|$)/i.test(src)) continue;
                    const pic = img.closest("picture");
                    const hasModern =
                        /\.(jxl|avif|webp)(\?|$)/i.test(src) ||
                        Boolean(pic?.querySelector("source[type='image/jxl'],source[type='image/avif'],source[type='image/webp']"));
                    if (!hasModern) {
                        warnNodes.push(img);
                        issues.push("Raster image lacks modern codec (JXL/AVIF/WebP): " + src);
                    }
                    try {
                        const u = new URL(src, location.href);
                        if (u.origin === location.origin) {
                            const head = await H.fetchCached(u.href, { method: "HEAD" });
                            const ct = (head.headers["content-type"] || "").toLowerCase();
                            if (head.ok && ct && !ct.startsWith("image/")) {
                                failNodes.push(img);
                                issues.push("Wrong MIME type '" + ct + "' for image " + u.pathname + " (expected image/*)");
                            }
                        }
                    } catch {
                        // Ignore malformed image URL
                    }
                }
                const duplicateImageRequests: string[] = [];
                for (const [url, count] of imgCounts.entries()) {
                    if (count > 1) {
                        duplicateImageRequests.push(url + " (x" + count + ")");
                        issues.push("Image fetched " + count + " times: " + url);
                    }
                }
                return {
                    level: failNodes.length ? "fail" : warnNodes.length || duplicateImageRequests.length ? "warn" : "pass",
                    domNodes: [...failNodes, ...warnNodes],
                    duplicateImageRequests,
                    issues
                };
            }
        },
        {
            name: "renderBlockingResources",
            description: "Identify render-blocking stylesheets and synchronous scripts in <head> (Lighthouse: render-blocking-insight).",
            supports: 1,
            test: () => {
                const styles = Array.from(document.querySelectorAll("head link[rel='stylesheet']")).filter((link) => {
                    const media = (link.getAttribute("media") || "").trim().toLowerCase();
                    return !media || media === "all" || media === "screen";
                });
                const scripts = Array.from(
                    document.querySelectorAll("head script[src]:not([async]):not([defer]):not([type='module'])")
                );
                const blocking = [...styles, ...scripts];
                return {
                    level: scripts.length ? "fail" : blocking.length > 1 ? "warn" : "pass",
                    domNodes: blocking,
                    domAttributes: ["href", "src", "rel", "async", "defer"],
                    blockingStylesheets: styles.length,
                    blockingScripts: scripts.length
                };
            }
        },
        {
            name: "modernHttpProtocol",
            description: "Ensure same-origin resources are delivered over HTTP/2 or HTTP/3 (Lighthouse: modern-http-insight).",
            supports: 1,
            test: () => {
                if (WebInspectorAudit.H.isLocalhost()) {
                    return { level: "pass", note: "Localhost development server exempted from HTTP/2+ check" };
                }
                const entries = [
                    ...performance.getEntriesByType("navigation"),
                    ...performance.getEntriesByType("resource")
                ] as PerformanceResourceTiming[];
                const http1Resources = entries
                    .filter((e) => (e.nextHopProtocol || "").toLowerCase().startsWith("http/1"))
                    .map((e) => e.name + " (" + e.nextHopProtocol + ")");
                return { level: http1Resources.length ? "warn" : "pass", http1Resources: http1Resources.slice(0, 15) };
            }
        },
        {
            name: "cacheControlOnStaticAssets",
            description: "Verify /assets/* subresources send long-lived immutable Cache-Control without conflicting duplicate max-age=0 directives (Lighthouse: cache-insight).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted from edge Cache-Control policy" };
                const urls = new Set<string>();
                for (const r of performance.getEntriesByType("resource")) {
                    try {
                        const u = new URL(r.name);
                        if (u.origin === location.origin && u.pathname.startsWith("/assets/")) urls.add(u.href);
                    } catch {
                        // Ignore non-URL resource entries
                    }
                }
                if (!urls.size) return { level: "pass", checkedAssets: 0 };
                const issues: string[] = [];
                const checked: Array<{ url: string; cacheControl: string | null }> = [];
                for (const url of Array.from(urls).slice(0, 12)) {
                    const r = await H.fetchCached(url, { method: "HEAD" });
                    const cc = (r.headers["cache-control"] || "").toLowerCase();
                    checked.push({ url, cacheControl: cc || null });
                    if (!cc) issues.push(url + " missing Cache-Control header");
                    else if (/max-age\s*=\s*0|no-cache|no-store/.test(cc)) {
                        issues.push(url + " has conflicting/zero Cache-Control: " + cc);
                    } else {
                        const m = cc.match(/max-age\s*=\s*(\d+)/);
                        if (!m || parseInt(m[1], 10) < 86400) issues.push(url + " short Cache-Control TTL: " + cc);
                    }
                }
                return { level: issues.length ? "fail" : "pass", checked, issues };
            }
        },
        {
            name: "fontDisplayStrategy",
            description: "Ensure all @font-face declarations specify font-display: swap, optional, or fallback (Lighthouse: font-display-insight).",
            supports: 1,
            test: () => {
                const issues: string[] = [];
                let fontFaceCount = 0;
                for (const sheet of Array.from(document.styleSheets)) {
                    let rules: CSSRuleList;
                    try {
                        rules = sheet.cssRules;
                    } catch {
                        continue;
                    }
                    for (const rule of Array.from(rules)) {
                        if (rule.type === 5) {
                            fontFaceCount++;
                            const st = (rule as CSSFontFaceRule).style;
                            const fd = (st.getPropertyValue("font-display") || "").trim().toLowerCase();
                            if (!["swap", "optional", "fallback"].includes(fd)) {
                                issues.push(st.getPropertyValue("font-family") + " (font-display: " + (fd || "auto") + ")");
                            }
                        }
                    }
                }
                return { level: issues.length ? "warn" : "pass", fontFaceCount, issues };
            }
        },
        {
            name: "javascriptAndThirdPartyFootprint",
            description: "Audit executable JavaScript count, bytes, and third-party hosts (Lighthouse: bootup-time, third-parties-insight, Esperluette zero-JS-by-default).",
            supports: 1,
            test: () => {
                const execScripts = WebInspectorAudit.H.executableScripts();
                const inlineScriptBytes = execScripts
                    .filter((s) => !s.src)
                    .reduce((sum, s) => sum + (s.textContent || "").length, 0);
                let externalScriptTransferBytes = 0;
                const thirdParty = new Set<string>();
                for (const r of performance.getEntriesByType("resource") as PerformanceResourceTiming[]) {
                    if (r.initiatorType === "script") externalScriptTransferBytes += r.transferSize || 0;
                    try {
                        const u = new URL(r.name);
                        if (u.origin !== location.origin) thirdParty.add(u.hostname);
                    } catch {
                        // Ignore non-URL resource names
                    }
                }
                const thirdPartyHosts = Array.from(thirdParty);
                return {
                    level: externalScriptTransferBytes > 150 * 1024 || thirdPartyHosts.length > 5 ? "warn" : "pass",
                    executableScripts: execScripts.length,
                    inlineScriptBytes,
                    externalScriptTransferBytes,
                    thirdPartyHosts
                };
            }
        },
        {
            name: "longTasksOnMainThread",
            description: "Inspect buffered main-thread long tasks (> 50ms) that degrade interactivity (Lighthouse: long-tasks, total-blocking-time).",
            supports: 1,
            test: () => {
                const tasks = performance.getEntriesByType("longtask");
                const tbt = tasks.reduce((sum, t) => sum + (t.duration > 50 ? t.duration - 50 : 0), 0);
                return {
                    level: tbt > 600 ? "fail" : tbt > 200 ? "warn" : "pass",
                    longTaskCount: tasks.length,
                    estimatedTbtMs: Math.round(tbt)
                };
            }
        },
        {
            name: "speculationRulesAndPreloadValidity",
            description: "Validate <script type='speculationrules'> JSON syntax and check <link rel='preload'> as attributes (Chrome MWG).",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                const specs = document.querySelectorAll("script[type='speculationrules']");
                for (const spec of specs) {
                    try {
                        const parsed = JSON.parse(spec.textContent || "") as Record<string, unknown>;
                        if (!parsed.prefetch && !parsed.prerender) {
                            domNodes.push(spec);
                            issues.push("speculationrules JSON has neither prefetch nor prerender");
                        }
                    } catch (e) {
                        domNodes.push(spec);
                        issues.push("Invalid speculationrules JSON: " + String((e as Error)?.message || e));
                    }
                }
                const preloads = document.querySelectorAll("link[rel='preload']");
                for (const pl of preloads) {
                    if (!(pl.getAttribute("as") || "").trim()) {
                        domNodes.push(pl);
                        issues.push("<link rel='preload'> missing 'as' attribute");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    speculationRulesCount: specs.length,
                    preloadCount: preloads.length,
                    issues
                };
            }
        },
        {
            name: "mobileViewportTapOptimization",
            description: "Verify <meta name='viewport'> includes width=device-width to avoid 300ms mobile tap delay (Lighthouse: viewport-insight).",
            supports: 1,
            test: () => {
                const meta = document.querySelector("meta[name='viewport']");
                const ok = Boolean(meta && (meta.getAttribute("content") || "").toLowerCase().includes("width=device-width"));
                return { level: ok ? "pass" : "fail", domNodes: meta ? [meta] : [], domAttributes: ["content"] };
            }
        }
    ]
};
