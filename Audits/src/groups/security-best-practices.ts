import type { AuditGroupSpec } from "../types.ts";

/**
 * Group 4: Security & Best Practices — OWASP Top 10:2025 / ASVS 5.0 + Lighthouse Best Practices (20 checks)
 */
export const securityBestPracticesGroup: AuditGroupSpec = {
    name: "Security & Best Practices",
    fileName: "SecurityAndBestPractices.audit",
    description:
        "Validates HTTPS/mixed content, zero inline style/event handlers, strict CSP + live SHA-256 inline hashes, HSTS/COOP/CORP/Permissions-Policy, Trusted Types, SRI (OWASP A08), HttpOnly cookies (ASVS V3), secret leakage (OWASP A02), form/iframe/CORS safety, and RFC 9116 security.txt.",
    supports: 1,
    tests: [
        {
            name: "httpsAndNoMixedContent",
            description: "Ensure the document is served over HTTPS and loads zero insecure http:// subresources (Lighthouse: is-on-https).",
            supports: 1,
            test: () => {
                const isHttps = location.protocol === "https:";
                const mixed = performance
                    .getEntriesByType("resource")
                    .map((e) => e.name)
                    .filter((u) => u.startsWith("http://") && !/^http:\/\/(localhost|127\.0\.0\.1)/.test(u));
                const level =
                    isHttps && !mixed.length ? "pass" : WebInspectorAudit.H.isLocalhost() && !mixed.length ? "warn" : "fail";
                return { level, protocol: location.protocol, mixedContentUrls: mixed };
            }
        },
        {
            name: "noInlineStyleAttributes",
            description: "Strict CSP hygiene: ensure zero inline style attributes exist in the DOM (Esperluette CI gate).",
            supports: 1,
            test: () => {
                const domNodes = Array.from(document.querySelectorAll("[style]"));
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
            description: "Ensure zero inline on*= event handler attributes and zero javascript: URLs exist in the DOM.",
            supports: 1,
            test: () => {
                const urlAttrs = new Set(["href", "src", "action", "formaction"]);
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("*")) {
                    let bad = false;
                    for (const attr of Array.from(el.attributes)) {
                        const name = attr.name.toLowerCase();
                        const val = (attr.value || "").trim().toLowerCase();
                        if (name.startsWith("on") && name.length > 2) {
                            bad = true;
                            issues.push("Inline handler " + name + " on <" + el.tagName.toLowerCase() + ">");
                        }
                        if (urlAttrs.has(name) && val.startsWith("javascript:")) {
                            bad = true;
                            issues.push("javascript: URL in " + name + " on <" + el.tagName.toLowerCase() + ">");
                        }
                    }
                    if (bad) domNodes.push(el);
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, issues };
            }
        },
        {
            name: "externalLinksRelNoopener",
            description: "Ensure external cross-origin links with target='_blank' include rel='noopener' (Esperluette: security.externalLink).",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const a of document.querySelectorAll("a[href]")) {
                    const href = (a.getAttribute("href") || "").trim();
                    if (!/^https?:\/\//i.test(href)) continue;
                    try {
                        if (new URL(href).origin === location.origin) continue;
                    } catch {
                        continue;
                    }
                    const target = (a.getAttribute("target") || "").trim().toLowerCase();
                    const rels = (a.getAttribute("rel") || "").toLowerCase().split(/\s+/).filter(Boolean);
                    if (target === "_blank" && !rels.includes("noopener")) {
                        domNodes.push(a);
                        issues.push("External link missing rel='noopener': " + href);
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["href", "target", "rel"], issues };
            }
        },
        {
            name: "contentSecurityPolicyAndInlineHashes",
            description: "Audit live Content-Security-Policy header and verify exact SHA-256 hashes of every inline <script> and <style> block (Lighthouse: csp-xss + Safari CSP).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const resp = await H.pageResponse();
                const meta = document.querySelector("meta[http-equiv='Content-Security-Policy']");
                const csp = resp.headers["content-security-policy"] || meta?.getAttribute("content") || "";
                if (!csp) return { level: H.isLocalhost() ? "warn" : "fail", issues: ["Missing Content-Security-Policy header"] };
                const d = H.parseCsp(csp);
                const scriptSrc = d["script-src"] || d["default-src"] || [];
                const styleSrc = d["style-src"] || d["default-src"] || [];
                const objectSrc = d["object-src"] || d["default-src"] || [];
                const hasHashOrNonce = scriptSrc.some((t) => /^'(sha256|sha384|sha512|nonce)-/.test(t));
                const failures: string[] = [];
                const warnings: string[] = [];
                if (scriptSrc.includes("'unsafe-eval'")) failures.push("script-src permits 'unsafe-eval'");
                if (scriptSrc.includes("'unsafe-inline'") && !hasHashOrNonce) {
                    failures.push("script-src permits 'unsafe-inline' without hash/nonce");
                }
                if (!objectSrc.includes("'none'")) warnings.push("object-src should be 'none' (directly or via default-src 'none')");
                if (!d["base-uri"]) warnings.push("Missing base-uri directive");
                if (!d["frame-ancestors"]) warnings.push("Missing frame-ancestors directive");

                const domNodes: Element[] = [];
                for (const s of document.querySelectorAll("script:not([src])")) {
                    const stype = (s.getAttribute("type") || "").trim().toLowerCase();
                    if (stype === "application/ld+json" || stype === "application/json") continue;
                    const body = s.textContent || "";
                    if (!body) continue;
                    const b64 = await H.sha256Base64(body);
                    const token = b64 ? "'sha256-" + b64 + "'" : null;
                    if (token && !scriptSrc.includes(token) && !scriptSrc.includes("'unsafe-inline'")) {
                        domNodes.push(s);
                        failures.push("Inline <script> hash " + token + " missing from script-src");
                    }
                }
                for (const st of document.querySelectorAll("style")) {
                    const body = st.textContent || "";
                    if (!body) continue;
                    const b64 = await H.sha256Base64(body);
                    const token = b64 ? "'sha256-" + b64 + "'" : null;
                    if (token && !styleSrc.includes(token) && !styleSrc.includes("'unsafe-inline'")) {
                        domNodes.push(st);
                        failures.push("Inline <style> hash " + token + " missing from style-src");
                    }
                }
                return {
                    level: failures.length ? "fail" : warnings.length ? "warn" : "pass",
                    domNodes,
                    csp,
                    failures,
                    warnings
                };
            }
        },
        {
            name: "securityHeadersSuite",
            description: "Inspect HSTS, X-Content-Type-Options, Referrer-Policy, COOP, clickjacking protection, and Permissions-Policy (flagging deprecated interest-cohort) (Lighthouse).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const h = (await H.pageResponse()).headers;
                const warnings: string[] = [];
                const failures: string[] = [];
                if (!H.isLocalhost()) {
                    const hsts = h["strict-transport-security"] || "";
                    const maxAge = hsts.match(/max-age\s*=\s*(\d+)/i);
                    if (!hsts) warnings.push("Missing Strict-Transport-Security (HSTS)");
                    else if (!maxAge || parseInt(maxAge[1], 10) < 31536000) warnings.push("HSTS max-age < 1 year: " + hsts);
                }
                if ((h["x-content-type-options"] || "").toLowerCase() !== "nosniff") {
                    (H.isLocalhost() ? warnings : failures).push("Missing X-Content-Type-Options: nosniff");
                }
                if (!h["referrer-policy"]) warnings.push("Missing Referrer-Policy header");
                if (!h["cross-origin-opener-policy"]) warnings.push("Missing Cross-Origin-Opener-Policy (COOP)");
                if (!h["x-frame-options"] && !(h["content-security-policy"] || "").includes("frame-ancestors")) {
                    warnings.push("Missing clickjacking mitigation (X-Frame-Options or CSP frame-ancestors)");
                }
                const pp = h["permissions-policy"] || "";
                if (pp.toLowerCase().includes("interest-cohort")) {
                    warnings.push("Permissions-Policy contains deprecated interest-cohort=()");
                }
                return {
                    level: failures.length ? "fail" : warnings.length ? "warn" : "pass",
                    headers: {
                        hsts: h["strict-transport-security"] || null,
                        xContentTypeOptions: h["x-content-type-options"] || null,
                        referrerPolicy: h["referrer-policy"] || null,
                        coop: h["cross-origin-opener-policy"] || null,
                        xFrameOptions: h["x-frame-options"] || null,
                        permissionsPolicy: pp || null
                    },
                    failures,
                    warnings
                };
            }
        },
        {
            name: "trustedTypesForDomXss",
            description: "Check CSP require-trusted-types-for 'script' when executable JavaScript is present (Lighthouse: trusted-types-xss).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const execCount = H.executableScripts().length;
                const csp = (await H.pageResponse()).headers["content-security-policy"] || "";
                const trustedTypes = csp.toLowerCase().includes("require-trusted-types-for");
                if (execCount === 0) return { level: "pass", executableScripts: 0, trustedTypes };
                return { level: trustedTypes ? "pass" : "warn", executableScripts: execCount, trustedTypes };
            }
        },
        {
            name: "pasteAllowedOnInputs",
            description: "Ensure input fields do not block paste events via inline onpaste attributes (Lighthouse: paste-preventing-inputs).",
            supports: 1,
            test: () => {
                const domNodes = Array.from(document.querySelectorAll("input[onpaste],textarea[onpaste]"));
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["onpaste"] };
            }
        },
        {
            name: "noDeprecatedMetaOrDocumentFeatures",
            description: "Ensure no deprecated X-UA-Compatible meta or AppCache manifest attributes are present (Lighthouse: deprecations).",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const m of document.querySelectorAll("meta[http-equiv]")) {
                    if ((m.getAttribute("http-equiv") || "").trim().toLowerCase() === "x-ua-compatible") {
                        domNodes.push(m);
                        issues.push("Obsolete X-UA-Compatible meta tag");
                    }
                }
                if (document.documentElement.getAttribute("manifest")) {
                    domNodes.push(document.documentElement);
                    issues.push("Deprecated AppCache manifest attribute");
                }
                return { level: domNodes.length ? "warn" : "pass", domNodes, issues };
            }
        },
        {
            name: "securityTxtDiscovery",
            description: "Verify /.well-known/security.txt exists with valid RFC 9116 Contact: and non-expired Expires: fields.",
            supports: 1,
            test: async () => {
                const url = location.origin + "/.well-known/security.txt";
                const r = await WebInspectorAudit.H.fetchCached(url);
                if (!r.ok) return { level: "warn", url, status: r.status, issues: ["/.well-known/security.txt not found"] };
                const issues: string[] = [];
                if (!/^Contact:/im.test(r.text)) issues.push("Missing Contact: directive");
                const exp = r.text.match(/^Expires:\s*(.+)$/im);
                if (!exp) issues.push("Missing Expires: directive");
                else {
                    const ts = Date.parse(exp[1].trim());
                    if (!Number.isNaN(ts) && ts < Date.now()) issues.push("security.txt Expires date is in the past: " + exp[1].trim());
                }
                return { level: issues.length ? "warn" : "pass", url, status: r.status, issues };
            }
        },
        {
            name: "subresourceIntegrityOwaspA08",
            description: "OWASP A08 / ASVS 5.0: ensure every cross-origin <script src> and <link rel='stylesheet' href> declares valid SRI integrity and crossorigin.",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const el of document.querySelectorAll("script[src],link[rel='stylesheet'][href]")) {
                    const raw = (el.getAttribute("src") || el.getAttribute("href") || "").trim();
                    if (!raw) continue;
                    let u: URL;
                    try {
                        u = new URL(raw, location.href);
                    } catch {
                        continue;
                    }
                    if (u.origin === location.origin) continue;
                    const integrity = (el.getAttribute("integrity") || "").trim();
                    if (!/^sha(256|384|512)-[A-Za-z0-9+/=]{32,}/.test(integrity)) {
                        domNodes.push(el);
                        issues.push("Cross-origin " + el.tagName.toLowerCase() + " missing valid SRI integrity hash: " + u.href);
                    } else if (el.getAttribute("crossorigin") === null) {
                        domNodes.push(el);
                        issues.push("Cross-origin " + el.tagName.toLowerCase() + " with integrity missing crossorigin: " + u.href);
                    }
                }
                return {
                    level: domNodes.length ? "fail" : "pass",
                    domNodes,
                    domAttributes: ["src", "href", "integrity", "crossorigin"],
                    issues
                };
            }
        },
        {
            name: "crossOriginIsolationHeadersOwasp",
            description: "OWASP Secure Headers: verify Cross-Origin-Resource-Policy (CORP) and Cross-Origin-Opener-Policy (COOP).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted" };
                const h = (await H.pageResponse()).headers;
                const corp = (h["cross-origin-resource-policy"] || "").toLowerCase();
                const coop = (h["cross-origin-opener-policy"] || "").toLowerCase();
                const coep = (h["cross-origin-embedder-policy"] || "").toLowerCase();
                const issues: string[] = [];
                if (!corp) issues.push("Missing Cross-Origin-Resource-Policy");
                if (!coop) issues.push("Missing Cross-Origin-Opener-Policy");
                return { level: issues.length ? "warn" : "pass", corp: corp || null, coop: coop || null, coep: coep || null, issues };
            }
        },
        {
            name: "cookieExposureOwaspASVSV3",
            description: "OWASP ASVS V3: verify no session/auth/token cookies are exposed to JavaScript via document.cookie (missing HttpOnly).",
            supports: 1,
            test: () => {
                const raw = (document.cookie || "").trim();
                if (!raw) return { level: "pass", exposedCookieCount: 0 };
                const exposedCookies = raw.split(";").map((c) => c.trim().split("=")[0].trim()).filter(Boolean);
                const sensitive = exposedCookies.filter((n) => /(sess|session|auth|token|jwt|sid|csrf|xsrf|access|refresh|id_token)/i.test(n));
                return {
                    level: sensitive.length ? "fail" : "warn",
                    exposedCookies,
                    sensitiveNonHttpOnlyCookies: sensitive,
                    issues: sensitive.length
                        ? ["Sensitive cookies readable by JS (missing HttpOnly): " + sensitive.join(", ")]
                        : ["Non-HttpOnly cookies present in document.cookie: " + exposedCookies.join(", ")]
                };
            }
        },
        {
            name: "noSecretsOrDebugLeakageInClientOwaspA02",
            description: "OWASP A02/A04: scan URL query/hash, Web Storage, and HTML comments for leaked API keys, tokens, private keys, or credentials.",
            supports: 1,
            test: () => {
                const patterns: ReadonlyArray<readonly [string, RegExp]> = [
                    ["GitHub token", /\b(ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})\b/],
                    ["AWS access key", /\bAKIA[0-9A-Z]{16}\b/],
                    ["OpenAI/Anthropic key", /\b(sk-[A-Za-z0-9_-]{20,}|sk-ant-[A-Za-z0-9_-]{20,})\b/],
                    ["Google API key", /\bAIza[0-9A-Za-z_-]{35}\b/],
                    ["Private key block", /-----BEGIN [A-Z ]*PRIVATE KEY-----/],
                    ["Bearer token", /\bBearer\s+[A-Za-z0-9._~+/-]{20,}/],
                    ["Credential param", /(?:^|[?&#])(password|passwd|secret|api_key|apikey|access_token|auth_token)=/i]
                ];
                const issues: string[] = [];
                const scan = (where: string, text: string): void => {
                    if (!text) return;
                    for (const [label, re] of patterns) {
                        if (re.test(text)) issues.push("Potential " + label + " in " + where);
                    }
                };
                scan("URL query/hash", location.search + location.hash);
                for (const [label, store] of [["localStorage", localStorage], ["sessionStorage", sessionStorage]] as const) {
                    try {
                        for (let i = 0; i < store.length; i++) {
                            const k = store.key(i);
                            if (k) scan(label + "[" + k + "]", String(store.getItem(k) || ""));
                        }
                    } catch {
                        // Storage access denied
                    }
                }
                const walker = document.createTreeWalker(document.documentElement, NodeFilter.SHOW_COMMENT);
                let comment: Node | null;
                while ((comment = walker.nextNode())) scan("HTML comment", comment.nodeValue || "");
                return { level: issues.length ? "fail" : "pass", issues };
            }
        },
        {
            name: "noServerVersionFingerprintingOwasp",
            description: "OWASP Information Disclosure: verify HTTP headers do not leak backend versions via X-Powered-By, X-Generator, or versioned Server banners.",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted" };
                const h = (await H.pageResponse()).headers;
                const issues: string[] = [];
                for (const name of ["x-powered-by", "x-aspnet-version", "x-aspnetmvc-version", "x-generator", "x-drupal-cache"]) {
                    if (h[name]) issues.push("Fingerprinting header " + name + ": " + h[name]);
                }
                const server = h["server"] || "";
                if (/[0-9]+\.[0-9]+/.test(server)) issues.push("Server header discloses version number: " + server);
                return { level: issues.length ? "warn" : "pass", server: server || null, issues };
            }
        },
        {
            name: "cspDirectiveHardeningOwasp",
            description: "OWASP Strict CSP3: verify form-action is constrained, upgrade-insecure-requests is set on HTTPS, and no wildcard/scheme tokens appear in script-src or connect-src.",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted" };
                const csp = (await H.pageResponse()).headers["content-security-policy"] || "";
                if (!csp) return { level: "fail", issues: ["Missing Content-Security-Policy header"] };
                const d = H.parseCsp(csp);
                const scriptSrc = d["script-src"] || d["default-src"] || [];
                const connectSrc = d["connect-src"] || d["default-src"] || [];
                const failures: string[] = [];
                const warnings: string[] = [];
                if (scriptSrc.some((t) => ["*", "http:", "https:", "data:"].includes(t))) {
                    failures.push("Overly broad script-src token (*, http:, https:, or data:)");
                }
                if (connectSrc.includes("*")) warnings.push("Wildcard * in connect-src");
                if (!d["form-action"] || d["form-action"].includes("*")) warnings.push("form-action missing or allows wildcard *");
                if (location.protocol === "https:" && !("upgrade-insecure-requests" in d)) {
                    warnings.push("Missing upgrade-insecure-requests directive on HTTPS origin");
                }
                return { level: failures.length ? "fail" : warnings.length ? "warn" : "pass", failures, warnings };
            }
        },
        {
            name: "formTransportSecurityOwasp",
            description: "OWASP ASVS V4: ensure <form action> never posts over cleartext http:// and forms with password inputs use method='post'.",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const f of document.querySelectorAll("form")) {
                    const action = (f.getAttribute("action") || "").trim();
                    if (/^http:\/\//i.test(action) && !/^http:\/\/(localhost|127\.0\.0\.1)/.test(action)) {
                        domNodes.push(f);
                        issues.push("<form action='" + action + "'> submits over cleartext HTTP");
                    }
                    const method = (f.getAttribute("method") || "get").trim().toLowerCase();
                    if (f.querySelector("input[type='password']") && method !== "post") {
                        domNodes.push(f);
                        issues.push("Form with password field uses method='" + method + "' instead of POST");
                    }
                }
                return { level: domNodes.length ? "fail" : "pass", domNodes, domAttributes: ["action", "method"], issues };
            }
        },
        {
            name: "iframeSandboxIsolationOwasp",
            description: "OWASP Defense-in-Depth: ensure embedded <iframe> elements declare sandbox and avoid allow-scripts + allow-same-origin escape combinations.",
            supports: 1,
            test: () => {
                const domNodes: Element[] = [];
                const issues: string[] = [];
                for (const fr of document.querySelectorAll("iframe")) {
                    if (!fr.hasAttribute("sandbox")) {
                        domNodes.push(fr);
                        issues.push("<iframe> missing sandbox attribute");
                    } else {
                        const tokens = (fr.getAttribute("sandbox") || "").toLowerCase().split(/\s+/);
                        if (tokens.includes("allow-scripts") && tokens.includes("allow-same-origin")) {
                            domNodes.push(fr);
                            issues.push("<iframe> sandbox combines allow-scripts + allow-same-origin");
                        }
                    }
                }
                return { level: domNodes.length ? "warn" : "pass", domNodes, domAttributes: ["sandbox", "referrerpolicy"], issues };
            }
        },
        {
            name: "referrerPolicyStrengthOwasp",
            description: "OWASP Privacy: ensure Referrer-Policy uses a privacy-preserving policy and never unsafe-url or no-referrer-when-downgrade.",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                if (H.isLocalhost()) return { level: "pass", note: "Localhost dev server exempted" };
                const h = (await H.pageResponse()).headers;
                const meta = document.querySelector("head meta[name='referrer']");
                const policy = (h["referrer-policy"] || meta?.getAttribute("content") || "").trim().toLowerCase();
                if (!policy) return { level: "warn", issues: ["Missing Referrer-Policy"] };
                const tokens = policy.split(",").map((s) => s.trim()).filter(Boolean);
                const effective = tokens[tokens.length - 1];
                const strong = new Set(["no-referrer", "same-origin", "strict-origin", "strict-origin-when-cross-origin"]);
                if (effective === "unsafe-url" || effective === "no-referrer-when-downgrade") {
                    return { level: "fail", policy: effective, issues: ["Weak Referrer-Policy leaks full URLs: " + effective] };
                }
                return { level: strong.has(effective) ? "pass" : "warn", policy: effective };
            }
        },
        {
            name: "corsConfigurationSafetyOwaspA05",
            description: "OWASP A05: ensure HTML documents never combine Access-Control-Allow-Origin: * with Access-Control-Allow-Credentials: true.",
            supports: 1,
            test: async () => {
                const h = (await WebInspectorAudit.H.pageResponse()).headers;
                const acao = (h["access-control-allow-origin"] || "").trim();
                const acac = (h["access-control-allow-credentials"] || "").trim().toLowerCase();
                const unsafe = acao === "*" && acac === "true";
                return {
                    level: unsafe ? "fail" : "pass",
                    acao: acao || null,
                    acac: acac || null,
                    issues: unsafe ? ["Unsafe CORS: Access-Control-Allow-Origin: * with Access-Control-Allow-Credentials: true"] : []
                };
            }
        }
    ]
};
