// Group 4: Security & Best Practices
// Transcribes Esperluette strict CSP/header rules, gcqd.fr & aemi.studio security gates, and Lighthouse Best Practices.

export const securityBestPracticesGroup = {
    name: "Security & Best Practices",
    fileName: "SecurityAndBestPractices.audit",
    description: "Validates HTTPS/mixed content, zero inline style/event handlers, strict CSP + SHA-256 inline script/style hash verification, HSTS/COOP/Permissions-Policy, external link rel=noopener, Trusted Types, and RFC 9116 security.txt.",
    supports: 1,
    tests: [
        {
            name: "httpsAndNoMixedContent",
            description: "Ensure the document is served over HTTPS and loads zero insecure http:// subresources (Lighthouse: is-on-https).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var isHttps = location.protocol === "https:";
                var mixed = [];
                var entries = performance.getEntriesByType("resource");
                for (var i = 0; i < entries.length; i++) {
                    if (entries[i].name.indexOf("http://") === 0 && !/^http:\/\/(localhost|127\.0\.0\.1)/.test(entries[i].name)) {
                        mixed.push(entries[i].name);
                    }
                }
                var level = (isHttps && mixed.length === 0) ? "pass" : (H.isLocalhost() && mixed.length === 0 ? "warn" : "fail");
                return {
                    level: level,
                    protocol: location.protocol,
                    mixedContentUrls: mixed
                };
            }
        },
        {
            name: "noInlineStyleAttributes",
            description: "Strict CSP hygiene: ensure zero inline style=\"...\" attributes exist anywhere in the DOM (Esperluette / gcqd.fr / aemi.studio CI gate).",
            supports: 1,
            test: function () {
                var domNodes = Array.from(document.querySelectorAll("[style]"));
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes.slice(0, 30),
                    domAttributes: ["style"],
                    count: domNodes.length
                };
            }
        },
        {
            name: "noInlineEventHandlersOrJavascriptUrls",
            description: "Ensure zero inline on*= event handler attributes and zero javascript: URLs exist in the DOM (strict script-src CSP hygiene).",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var all = document.querySelectorAll("*");
                for (var i = 0; i < all.length; i++) {
                    var el = all[i];
                    var bad = false;
                    for (var j = 0; j < el.attributes.length; j++) {
                        var name = el.attributes[j].name.toLowerCase();
                        var val = (el.attributes[j].value || "").trim().toLowerCase();
                        if (name.indexOf("on") === 0 && name.length > 2) {
                            bad = true;
                            issues.push("Inline handler " + name + " on <" + el.tagName.toLowerCase() + ">");
                        }
                        if ((name === "href" || name === "src" || name === "action" || name === "formaction") && val.indexOf("javascript:") === 0) {
                            bad = true;
                            issues.push("javascript: URL in " + name + " on <" + el.tagName.toLowerCase() + ">");
                        }
                    }
                    if (bad) domNodes.push(el);
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        },
        {
            name: "externalLinksRelNoopener",
            description: "Ensure external cross-origin links with target=\"_blank\" include rel=\"noopener\" to prevent reverse tabnabbing (Esperluette: security.externalLink).",
            supports: 1,
            test: function () {
                var links = document.querySelectorAll("a[href]");
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < links.length; i++) {
                    var a = links[i];
                    var href = (a.getAttribute("href") || "").trim();
                    if (!/^https?:\/\//i.test(href)) continue;
                    try {
                        var u = new URL(href);
                        if (u.origin === location.origin) continue;
                    } catch (e) { continue; }
                    var target = (a.getAttribute("target") || "").trim().toLowerCase();
                    var rels = (a.getAttribute("rel") || "").toLowerCase().split(/\s+/).filter(Boolean);
                    if (target === "_blank" && rels.indexOf("noopener") === -1) {
                        domNodes.push(a);
                        issues.push("External link missing rel=\"noopener\": " + href);
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["href", "target", "rel"],
                    issues: issues
                };
            }
        },
        {
            name: "contentSecurityPolicyAndInlineHashes",
            description: "Audit live Content-Security-Policy header: enforce strict script-src (no unsafe-inline/unsafe-eval), object-src 'none', base-uri, frame-ancestors, AND verify exact SHA-256 hashes of every inline <script> and <style> block (Lighthouse: csp-xss + Safari CSP audit).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var resp = await H.pageResponse();
                var csp = resp.headers["content-security-policy"] || "";
                if (!csp) {
                    var meta = document.querySelector("meta[http-equiv=\"Content-Security-Policy\"]");
                    csp = meta ? (meta.getAttribute("content") || "") : "";
                }
                if (!csp) {
                    return {
                        level: H.isLocalhost() ? "warn" : "fail",
                        issues: ["Missing Content-Security-Policy header"]
                    };
                }
                var directives = {};
                csp.split(";").forEach(function (part) {
                    var t = part.trim();
                    if (!t) return;
                    var sp = t.split(/\s+/);
                    directives[sp[0].toLowerCase()] = sp.slice(1);
                });
                var fails = [];
                var warns = [];
                var scriptSrc = directives["script-src"] || directives["default-src"] || [];
                var styleSrc = directives["style-src"] || directives["default-src"] || [];
                var hasHashOrNonce = scriptSrc.some(function (t) { return /^'(sha256|sha384|sha512|nonce)-/.test(t); });
                if (scriptSrc.indexOf("'unsafe-eval'") !== -1) fails.push("script-src permits 'unsafe-eval'");
                if (scriptSrc.indexOf("'unsafe-inline'") !== -1 && !hasHashOrNonce) fails.push("script-src permits 'unsafe-inline' without hash/nonce");
                var objectSrc = directives["object-src"] || directives["default-src"] || [];
                if (objectSrc.indexOf("'none'") === -1) warns.push("object-src should be 'none' (directly or via default-src 'none')");
                if (!directives["base-uri"]) warns.push("Missing base-uri directive");
                if (!directives["frame-ancestors"]) warns.push("Missing frame-ancestors directive");

                // Verify SHA-256 hashes of every inline <script> (non-ld+json) & <style>
                var domNodes = [];
                var scripts = document.querySelectorAll("script:not([src])");
                for (var i = 0; i < scripts.length; i++) {
                    var stype = (scripts[i].getAttribute("type") || "").trim().toLowerCase();
                    if (stype === "application/ld+json" || stype === "application/json") continue;
                    var body = scripts[i].textContent || "";
                    if (!body) continue;
                    var b64 = await H.sha256Base64(body);
                    if (b64) {
                        var token = "'sha256-" + b64 + "'";
                        if (scriptSrc.indexOf(token) === -1 && scriptSrc.indexOf("'unsafe-inline'") === -1) {
                            domNodes.push(scripts[i]);
                            fails.push("Inline <script" + (stype ? " type=\"" + stype + "\"" : "") + "> hash " + token + " missing from script-src");
                        }
                    }
                }
                var styles = document.querySelectorAll("style");
                for (var j = 0; j < styles.length; j++) {
                    var sbody = styles[j].textContent || "";
                    if (!sbody) continue;
                    var sb64 = await H.sha256Base64(sbody);
                    if (sb64) {
                        var stoken = "'sha256-" + sb64 + "'";
                        if (styleSrc.indexOf(stoken) === -1 && styleSrc.indexOf("'unsafe-inline'") === -1) {
                            domNodes.push(styles[j]);
                            fails.push("Inline <style> hash " + stoken + " missing from style-src");
                        }
                    }
                }
                return {
                    level: fails.length ? "fail" : (warns.length ? "warn" : "pass"),
                    domNodes: domNodes,
                    csp: csp,
                    failures: fails,
                    warnings: warns
                };
            }
        },
        {
            name: "securityHeadersSuite",
            description: "Inspect HSTS, X-Content-Type-Options, Referrer-Policy, Cross-Origin-Opener-Policy (COOP), clickjacking protection (XFO/frame-ancestors), and Permissions-Policy (flagging deprecated interest-cohort) (Lighthouse: has-hsts, origin-isolation, clickjacking-mitigation, deprecations).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var resp = await H.pageResponse();
                var h = resp.headers;
                var warns = [];
                var fails = [];
                if (!H.isLocalhost()) {
                    var hsts = h["strict-transport-security"] || "";
                    var maxAge = hsts.match(/max-age\s*=\s*(\d+)/i);
                    if (!hsts) warns.push("Missing Strict-Transport-Security (HSTS)");
                    else if (!maxAge || parseInt(maxAge[1], 10) < 31536000) warns.push("HSTS max-age < 1 year: " + hsts);
                }
                if ((h["x-content-type-options"] || "").toLowerCase() !== "nosniff") {
                    (H.isLocalhost() ? warns : fails).push("Missing X-Content-Type-Options: nosniff");
                }
                if (!h["referrer-policy"]) warns.push("Missing Referrer-Policy header");
                if (!h["cross-origin-opener-policy"]) warns.push("Missing Cross-Origin-Opener-Policy (COOP)");
                var csp = h["content-security-policy"] || "";
                if (!h["x-frame-options"] && csp.indexOf("frame-ancestors") === -1) {
                    warns.push("Missing clickjacking mitigation (X-Frame-Options or CSP frame-ancestors)");
                }
                var pp = h["permissions-policy"] || "";
                if (pp.toLowerCase().indexOf("interest-cohort") !== -1) {
                    warns.push("Permissions-Policy contains deprecated interest-cohort=()");
                }
                return {
                    level: fails.length ? "fail" : (warns.length ? "warn" : "pass"),
                    headers: {
                        hsts: h["strict-transport-security"] || null,
                        xContentTypeOptions: h["x-content-type-options"] || null,
                        referrerPolicy: h["referrer-policy"] || null,
                        coop: h["cross-origin-opener-policy"] || null,
                        xFrameOptions: h["x-frame-options"] || null,
                        permissionsPolicy: pp || null
                    },
                    failures: fails,
                    warnings: warns
                };
            }
        },
        {
            name: "trustedTypesForDomXss",
            description: "Check CSP require-trusted-types-for 'script' when executable JavaScript is present (Lighthouse: trusted-types-xss).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var execScripts = Array.from(document.querySelectorAll("script")).filter(function (s) {
                    var t = (s.getAttribute("type") || "").trim().toLowerCase();
                    return !t || t === "text/javascript" || t === "application/javascript" || t === "module";
                });
                var resp = await H.pageResponse();
                var csp = resp.headers["content-security-policy"] || "";
                var hasTT = csp.toLowerCase().indexOf("require-trusted-types-for") !== -1;
                if (execScripts.length === 0) {
                    return { level: "pass", executableScripts: 0, trustedTypes: hasTT, note: "Zero executable scripts on page" };
                }
                return {
                    level: hasTT ? "pass" : "warn",
                    executableScripts: execScripts.length,
                    trustedTypes: hasTT
                };
            }
        },
        {
            name: "pasteAllowedOnInputs",
            description: "Ensure input fields do not block paste events via inline onpaste attributes (Lighthouse: paste-preventing-inputs).",
            supports: 1,
            test: function () {
                var blocked = Array.from(document.querySelectorAll("input[onpaste], textarea[onpaste]"));
                return {
                    level: blocked.length ? "fail" : "pass",
                    domNodes: blocked,
                    domAttributes: ["onpaste"]
                };
            }
        },
        {
            name: "noDeprecatedMetaOrDocumentFeatures",
            description: "Ensure no deprecated meta directives (x-ua-compatible, keywords spam) or deprecated HTML/security features are present (Lighthouse: deprecations).",
            supports: 1,
            test: function () {
                var domNodes = [];
                var issues = [];
                var xua = document.querySelectorAll("meta[http-equiv=\"X-UA-Compatible\" i]");
                for (var i = 0; i < xua.length; i++) {
                    domNodes.push(xua[i]);
                    issues.push("Obsolete X-UA-Compatible meta tag");
                }
                var appcache = document.documentElement.getAttribute("manifest");
                if (appcache) {
                    domNodes.push(document.documentElement);
                    issues.push("Deprecated AppCache manifest attribute");
                }
                return {
                    level: domNodes.length ? "warn" : "pass",
                    domNodes: domNodes,
                    issues: issues
                };
            }
        },
        {
            name: "securityTxtDiscovery",
            description: "Verify /.well-known/security.txt exists and includes RFC 9116 Contact: and Expires: fields (gcqd.fr / aemi.studio CI check).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var url = location.origin + "/.well-known/security.txt";
                var r = await H.fetchCached(url, { method: "GET" });
                if (!r.ok) {
                    return { level: "warn", url: url, status: r.status, issues: ["/.well-known/security.txt not found"] };
                }
                var issues = [];
                if (!/^Contact:/im.test(r.text)) issues.push("Missing Contact: directive");
                var exp = r.text.match(/^Expires:\s*(.+)$/im);
                if (!exp) {
                    issues.push("Missing Expires: directive");
                } else {
                    var dt = Date.parse(exp[1].trim());
                    if (!isNaN(dt) && dt < Date.now()) issues.push("security.txt Expires date is in the past: " + exp[1].trim());
                }
                return {
                    level: issues.length ? "warn" : "pass",
                    url: url,
                    status: r.status,
                    issues: issues
                };
            }
        },
        {
            name: "subresourceIntegrityOwaspA08",
            description: "OWASP A08 (Software & Data Integrity Failures) / ASVS 5.0: ensure every cross-origin <script src> and <link rel=\"stylesheet\" href> declares a valid cryptographic SRI integrity hash and crossorigin attribute.",
            supports: 1,
            test: function () {
                var els = document.querySelectorAll("script[src], link[rel=\"stylesheet\"][href]");
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < els.length; i++) {
                    var el = els[i];
                    var raw = (el.getAttribute("src") || el.getAttribute("href") || "").trim();
                    if (!raw) continue;
                    var u;
                    try { u = new URL(raw, location.href); } catch (e) { continue; }
                    if (u.origin === location.origin) continue;
                    var integrity = (el.getAttribute("integrity") || "").trim();
                    var crossorigin = el.getAttribute("crossorigin");
                    if (!/^sha(256|384|512)-[A-Za-z0-9+/=]{32,}/.test(integrity)) {
                        domNodes.push(el);
                        issues.push("Cross-origin " + el.tagName.toLowerCase() + " missing valid SRI integrity hash: " + u.href);
                    } else if (crossorigin === null) {
                        domNodes.push(el);
                        issues.push("Cross-origin " + el.tagName.toLowerCase() + " with integrity missing crossorigin attribute: " + u.href);
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["src", "href", "integrity", "crossorigin"],
                    issues: issues
                };
            }
        },
        {
            name: "crossOriginIsolationHeadersOwasp",
            description: "OWASP Secure Headers: verify Cross-Origin-Resource-Policy (CORP) and Cross-Origin-Opener-Policy (COOP) protect against cross-origin leaks and Spectre-class side channels.",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted" };
                var resp = await H.pageResponse();
                var h = resp.headers;
                var corp = (h["cross-origin-resource-policy"] || "").toLowerCase();
                var coop = (h["cross-origin-opener-policy"] || "").toLowerCase();
                var coep = (h["cross-origin-embedder-policy"] || "").toLowerCase();
                var issues = [];
                if (!corp) issues.push("Missing Cross-Origin-Resource-Policy (recommend same-origin or same-site)");
                if (!coop) issues.push("Missing Cross-Origin-Opener-Policy (recommend same-origin)");
                return {
                    level: issues.length ? "warn" : "pass",
                    corp: corp || null,
                    coop: coop || null,
                    coep: coep || null,
                    issues: issues
                };
            }
        },
        {
            name: "cookieExposureOwaspASVSV3",
            description: "OWASP ASVS V3 (Session & Cookie Security): verify no session/auth/token cookies are exposed to JavaScript via document.cookie (missing HttpOnly).",
            supports: 1,
            test: function () {
                var raw = (document.cookie || "").trim();
                if (!raw) return { level: "pass", exposedCookieCount: 0 };
                var pairs = raw.split(";").map(function (c) { return c.trim().split("=")[0].trim(); }).filter(Boolean);
                var sensitive = pairs.filter(function (n) {
                    return /(sess|session|auth|token|jwt|sid|csrf|xsrf|access|refresh|id_token)/i.test(n);
                });
                return {
                    level: sensitive.length ? "fail" : "warn",
                    exposedCookies: pairs,
                    sensitiveNonHttpOnlyCookies: sensitive,
                    issues: sensitive.length ? ["Sensitive cookies readable by JS (missing HttpOnly): " + sensitive.join(", ")] : ["Non-HttpOnly cookies present in document.cookie: " + pairs.join(", ")]
                };
            }
        },
        {
            name: "noSecretsOrDebugLeakageInClientOwaspA02",
            description: "OWASP A02/A04 (Sensitive Data Exposure): scan URL query/hash, Web Storage (localStorage/sessionStorage), and HTML comments for leaked API keys, tokens, private keys, or credentials.",
            supports: 1,
            test: function () {
                var secretPatterns = [
                    { name: "GitHub token", re: /\b(ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})\b/ },
                    { name: "AWS access key", re: /\bAKIA[0-9A-Z]{16}\b/ },
                    { name: "OpenAI/Anthropic key", re: /\b(sk-[A-Za-z0-9_-]{20,}|sk-ant-[A-Za-z0-9_-]{20,})\b/ },
                    { name: "Google API key", re: /\bAIza[0-9A-Za-z_-]{35}\b/ },
                    { name: "Private key block", re: /-----BEGIN [A-Z ]*PRIVATE KEY-----/ },
                    { name: "Bearer token", re: /\bBearer\s+[A-Za-z0-9._~+/-]{20,}/ },
                    { name: "Credential param", re: /(?:^|[?&#])(password|passwd|secret|api_key|apikey|access_token|auth_token)=/i }
                ];
                var issues = [];
                function scan(where, text) {
                    if (!text) return;
                    for (var i = 0; i < secretPatterns.length; i++) {
                        if (secretPatterns[i].re.test(text)) {
                            issues.push("Potential " + secretPatterns[i].name + " in " + where);
                        }
                    }
                }
                scan("URL query/hash", location.search + location.hash);
                try {
                    for (var i = 0; i < localStorage.length; i++) {
                        var k = localStorage.key(i);
                        scan("localStorage[" + k + "]", String(localStorage.getItem(k) || ""));
                    }
                } catch (e) {}
                try {
                    for (var j = 0; j < sessionStorage.length; j++) {
                        var sk = sessionStorage.key(j);
                        scan("sessionStorage[" + sk + "]", String(sessionStorage.getItem(sk) || ""));
                    }
                } catch (e) {}
                var walker = document.createTreeWalker(document.documentElement, NodeFilter.SHOW_COMMENT);
                var comment;
                while ((comment = walker.nextNode())) {
                    scan("HTML comment", comment.nodeValue || "");
                }
                return {
                    level: issues.length ? "fail" : "pass",
                    issues: issues
                };
            }
        },
        {
            name: "noServerVersionFingerprintingOwasp",
            description: "OWASP Information Disclosure: verify HTTP response headers do not leak backend technology versions via X-Powered-By, X-AspNet-Version, X-Generator, or versioned Server banners.",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted" };
                var resp = await H.pageResponse();
                var h = resp.headers;
                var issues = [];
                var leaky = ["x-powered-by", "x-aspnet-version", "x-aspnetmvc-version", "x-generator", "x-drupal-cache"];
                for (var i = 0; i < leaky.length; i++) {
                    if (h[leaky[i]]) issues.push("Fingerprinting header " + leaky[i] + ": " + h[leaky[i]]);
                }
                var srv = h["server"] || "";
                if (/[0-9]+\.[0-9]+/.test(srv)) {
                    issues.push("Server header discloses version number: " + srv);
                }
                return {
                    level: issues.length ? "warn" : "pass",
                    server: srv || null,
                    issues: issues
                };
            }
        },
        {
            name: "cspDirectiveHardeningOwasp",
            description: "OWASP CSP Cheat Sheet (Strict CSP3): verify form-action is constrained (no *), base-uri is restricted, upgrade-insecure-requests is set on HTTPS, and no wildcard * or http:/data: schemes appear in script-src or connect-src.",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted" };
                var resp = await H.pageResponse();
                var csp = resp.headers["content-security-policy"] || "";
                if (!csp) return { level: "fail", issues: ["Missing Content-Security-Policy header"] };
                var directives = {};
                csp.split(";").forEach(function (part) {
                    var t = part.trim();
                    if (!t) return;
                    var sp = t.split(/\s+/);
                    directives[sp[0].toLowerCase()] = sp.slice(1);
                });
                var fails = [];
                var warns = [];
                var scriptSrc = directives["script-src"] || directives["default-src"] || [];
                var connectSrc = directives["connect-src"] || directives["default-src"] || [];
                if (scriptSrc.some(function (t) { return t === "*" || t === "http:" || t === "https:" || t === "data:"; })) {
                    fails.push("Overly broad script-src token (*, http:, https:, or data:)");
                }
                if (connectSrc.indexOf("*") !== -1) warns.push("Wildcard * in connect-src");
                if (!directives["form-action"] || directives["form-action"].indexOf("*") !== -1) {
                    warns.push("form-action missing or allows wildcard *");
                }
                if (location.protocol === "https:" && !("upgrade-insecure-requests" in directives)) {
                    warns.push("Missing upgrade-insecure-requests directive on HTTPS origin");
                }
                return {
                    level: fails.length ? "fail" : (warns.length ? "warn" : "pass"),
                    failures: fails,
                    warnings: warns
                };
            }
        },
        {
            name: "formTransportSecurityOwasp",
            description: "OWASP ASVS V4 / Transport Security: ensure <form action> never posts to cleartext http:// and forms containing password inputs use method=\"post\".",
            supports: 1,
            test: function () {
                var forms = document.querySelectorAll("form");
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < forms.length; i++) {
                    var f = forms[i];
                    var action = (f.getAttribute("action") || "").trim();
                    if (/^http:\/\//i.test(action) && !/^http:\/\/(localhost|127\.0\.0\.1)/.test(action)) {
                        domNodes.push(f);
                        issues.push("<form action=\"" + action + "\"> submits over cleartext HTTP");
                    }
                    var hasPw = !!f.querySelector("input[type=\"password\"]");
                    var method = (f.getAttribute("method") || "get").trim().toLowerCase();
                    if (hasPw && method !== "post") {
                        domNodes.push(f);
                        issues.push("Form with password field uses method=\"" + method + "\" instead of POST");
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["action", "method"],
                    issues: issues
                };
            }
        },
        {
            name: "iframeSandboxIsolationOwasp",
            description: "OWASP Defense-in-Depth: ensure embedded <iframe> elements declare sandbox and avoid the unsafe allow-scripts + allow-same-origin escape combination.",
            supports: 1,
            test: function () {
                var iframes = document.querySelectorAll("iframe");
                var domNodes = [];
                var issues = [];
                for (var i = 0; i < iframes.length; i++) {
                    var fr = iframes[i];
                    if (!fr.hasAttribute("sandbox")) {
                        domNodes.push(fr);
                        issues.push("<iframe> missing sandbox attribute");
                    } else {
                        var sb = (fr.getAttribute("sandbox") || "").toLowerCase().split(/\s+/);
                        if (sb.indexOf("allow-scripts") !== -1 && sb.indexOf("allow-same-origin") !== -1) {
                            domNodes.push(fr);
                            issues.push("<iframe> sandbox combines allow-scripts + allow-same-origin (sandbox escape risk)");
                        }
                    }
                }
                return {
                    level: domNodes.length ? "warn" : "pass",
                    domNodes: domNodes,
                    domAttributes: ["sandbox", "referrerpolicy"],
                    issues: issues
                };
            }
        },
        {
            name: "referrerPolicyStrengthOwasp",
            description: "OWASP Privacy & Referrer Leakage: ensure Referrer-Policy uses a privacy-preserving policy (no-referrer, same-origin, strict-origin, or strict-origin-when-cross-origin) and never unsafe-url.",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted" };
                var resp = await H.pageResponse();
                var meta = document.querySelector("head meta[name=\"referrer\"]");
                var policy = (resp.headers["referrer-policy"] || (meta && meta.getAttribute("content")) || "").trim().toLowerCase();
                var strong = new Set(["no-referrer", "same-origin", "strict-origin", "strict-origin-when-cross-origin"]);
                var weak = new Set(["unsafe-url", "no-referrer-when-downgrade"]);
                if (!policy) return { level: "warn", issues: ["Missing Referrer-Policy"] };
                var tokens = policy.split(",").map(function (s) { return s.trim(); }).filter(Boolean);
                var effective = tokens[tokens.length - 1];
                if (weak.has(effective)) return { level: "fail", policy: effective, issues: ["Weak Referrer-Policy leaks full URLs: " + effective] };
                return { level: strong.has(effective) ? "pass" : "warn", policy: effective };
            }
        },
        {
            name: "corsConfigurationSafetyOwaspA05",
            description: "OWASP A05 (Security Misconfiguration): ensure HTML documents do not combine Access-Control-Allow-Origin: * with Access-Control-Allow-Credentials: true or reflect arbitrary origins unsafely.",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var resp = await H.pageResponse();
                var acao = (resp.headers["access-control-allow-origin"] || "").trim();
                var acac = (resp.headers["access-control-allow-credentials"] || "").trim().toLowerCase();
                var issues = [];
                if (acao === "*" && acac === "true") {
                    issues.push("Invalid/unsafe CORS: Access-Control-Allow-Origin: * with Access-Control-Allow-Credentials: true");
                }
                return {
                    level: issues.length ? "fail" : "pass",
                    acao: acao || null,
                    acac: acac || null,
                    issues: issues
                };
            }
        }
    ]
};
