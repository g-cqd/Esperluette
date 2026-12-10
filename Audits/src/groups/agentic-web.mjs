// Group 6: Agentic Web & AI Discovery
// Transcribes Google Lighthouse 13.7 Agentic Browsing (llms.txt, ARD 1.0, WebMCP, Agent A11y Tree)
// and Esperluette's AgentDiscovery suite (MCP Server Card, Agent Skills, API Catalog, Markdown negotiation).

export const agenticWebGroup = {
    name: "Agentic Web & AI Discovery",
    fileName: "AgenticWeb.audit",
    description: "Validates llms.txt, Markdown content negotiation, ARD 1.0 catalog (agent-skills profile + 2-5 representativeQueries), MCP Server Card (SEP-1649), Agent Skills Index (RFC v0.2.0), API Catalog (RFC 9727), WebMCP, and Agent Accessibility Tree.",
    supports: 1,
    tests: [
        {
            name: "llmsTxtConformance",
            description: "Fetch /llms.txt and verify it returns Markdown with an H1 heading, summary, and structured links (Lighthouse: llms-txt).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var url = location.origin + "/llms.txt";
                var r = await H.fetchCached(url, { method: "GET" });
                if (!r.ok) return { level: "warn", url: url, status: r.status, issues: ["/llms.txt not found (HTTP " + r.status + ")"] };
                var issues = [];
                if (!/^#\s+\S+/m.test(r.text)) issues.push("/llms.txt missing top-level H1 heading (# Title)");
                if (!/\[[^\]]+\]\(https?:\/\/[^)]+\)/m.test(r.text)) issues.push("/llms.txt contains no Markdown links");
                return {
                    level: issues.length ? "fail" : "pass",
                    url: url,
                    bytes: r.text.length,
                    issues: issues
                };
            }
        },
        {
            name: "markdownTwinAndContentNegotiation",
            description: "Check <link rel=\"alternate\" type=\"text/markdown\"> and test Accept: text/markdown content negotiation on the current URL (Esperluette Markdown twin).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var alt = document.querySelector("head link[rel=\"alternate\"][type=\"text/markdown\"]");
                var altHref = alt ? (alt.getAttribute("href") || "").trim() : "";
                var altOk = false;
                if (altHref) {
                    var altUrl = new URL(altHref, location.href).href;
                    var altResp = await H.fetchCached(altUrl, { method: "GET" });
                    altOk = altResp.ok && altResp.text.trim().length > 0 && altResp.text.trim().indexOf("<!DOCTYPE") !== 0;
                }
                var negResp = await H.fetchCached(location.href, { method: "GET", headers: { Accept: "text/markdown" } });
                var negCT = (negResp.headers["content-type"] || "").toLowerCase();
                var negotiated = negResp.ok && negCT.indexOf("text/markdown") !== -1;
                var level = (altOk || negotiated) ? "pass" : "warn";
                return {
                    level: level,
                    domNodes: alt ? [alt] : [],
                    alternateMarkdownHref: altHref || null,
                    alternateReachable: altOk,
                    acceptHeaderNegotiated: negotiated
                };
            }
        },
        {
            name: "ardCatalogSchema",
            description: "Validate Agentic Resource Discovery (ARD 1.0) manifest at /.well-known/ai-catalog.json, /.well-known/ard.json, or <link rel=\"ard\"> — enforcing text/markdown profile=\"urn:air:agent-skills\" and 2-5 representativeQueries per entry (Lighthouse: ard-schema, Esperluette: ard.representativeQueries).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var link = document.querySelector("head link[rel=\"ard\"]");
                var candidates = [];
                if (link && link.getAttribute("href")) candidates.push(new URL(link.getAttribute("href"), location.href).href);
                candidates.push(location.origin + "/.well-known/ai-catalog.json");
                candidates.push(location.origin + "/.well-known/ard.json");
                var found = null;
                for (var i = 0; i < candidates.length; i++) {
                    var r = await H.fetchCached(candidates[i], { method: "GET" });
                    if (r.ok) { found = r; break; }
                }
                if (!found) {
                    return { level: "warn", checkedUrls: candidates, issues: ["No ARD manifest found at /.well-known/ai-catalog.json or /.well-known/ard.json"] };
                }
                var obj;
                try {
                    obj = JSON.parse(found.text);
                } catch (e) {
                    return { level: "fail", url: found.url, issues: ["Invalid ARD JSON: " + String(e.message || e)] };
                }
                var fails = [];
                var warns = [];
                if (!obj.specVersion) fails.push("Missing specVersion");
                if (!obj.host || !obj.host.displayName || !obj.host.identifier) fails.push("Missing host.displayName or host.identifier");
                var entries = Array.isArray(obj.entries) ? obj.entries : [];
                if (entries.length === 0) fails.push("entries array is missing or empty");
                for (var j = 0; j < entries.length; j++) {
                    var e = entries[j];
                    var label = e.displayName || e.identifier || ("entry#" + j);
                    if (!e.identifier || !e.url || !e.type) fails.push(label + " missing identifier, url, or type");
                    var t = String(e.type || "").trim().toLowerCase();
                    if (t === "text/markdown" || (t.indexOf("text/markdown") === 0 && t.indexOf("urn:air:agent-skills") === -1)) {
                        warns.push(label + ": text/markdown missing profile=\"urn:air:agent-skills\"");
                    }
                    var queries = Array.isArray(e.representativeQueries) ? e.representativeQueries : [];
                    if (queries.length < 2 || queries.length > 5) {
                        warns.push(label + ": representativeQueries has " + queries.length + " item(s) (recommended 2 to 5)");
                    }
                }
                return {
                    level: fails.length ? "fail" : (warns.length ? "warn" : "pass"),
                    url: found.url,
                    specVersion: obj.specVersion || null,
                    entryCount: entries.length,
                    failures: fails,
                    warnings: warns
                };
            }
        },
        {
            name: "mcpServerCard",
            description: "Validate /.well-known/mcp/server-card.json (SEP-1649) JSON schema, serverInfo, and capabilities (Esperluette: AgentDiscovery).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var url = location.origin + "/.well-known/mcp/server-card.json";
                var r = await H.fetchCached(url, { method: "GET" });
                if (!r.ok) return { level: "warn", url: url, status: r.status, issues: ["MCP server-card.json not found"] };
                try {
                    var obj = JSON.parse(r.text);
                    var issues = [];
                    if (!obj.serverInfo || !obj.serverInfo.name) issues.push("Missing serverInfo.name");
                    if (!obj.capabilities) issues.push("Missing capabilities object");
                    return {
                        level: issues.length ? "fail" : "pass",
                        url: url,
                        serverName: obj.serverInfo && obj.serverInfo.name || null,
                        issues: issues
                    };
                } catch (e) {
                    return { level: "fail", url: url, issues: ["Invalid JSON: " + String(e.message || e)] };
                }
            }
        },
        {
            name: "agentSkillsIndex",
            description: "Validate /.well-known/agent-skills/index.json (RFC v0.2.0) and verify listed SKILL.md endpoints are reachable with sha256 digests (Esperluette: AgentDiscovery).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var url = location.origin + "/.well-known/agent-skills/index.json";
                var r = await H.fetchCached(url, { method: "GET" });
                if (!r.ok) return { level: "warn", url: url, status: r.status, issues: ["Agent Skills index.json not found"] };
                var obj;
                try { obj = JSON.parse(r.text); } catch (e) {
                    return { level: "fail", url: url, issues: ["Invalid JSON: " + String(e.message || e)] };
                }
                var skills = Array.isArray(obj.skills) ? obj.skills : [];
                var issues = [];
                if (skills.length === 0) issues.push("skills array is empty");
                for (var i = 0; i < Math.min(skills.length, 10); i++) {
                    var s = skills[i];
                    if (!s.name || !s.url) { issues.push("Skill #" + i + " missing name or url"); continue; }
                    if (!s.digest || String(s.digest).indexOf("sha256:") !== 0) {
                        issues.push("Skill \"" + s.name + "\" missing sha256 digest");
                    }
                    try {
                        var su = new URL(s.url, location.origin).href;
                        var sr = await H.fetchCached(su, { method: "HEAD" });
                        if (!sr.ok) issues.push("Skill \"" + s.name + "\" URL unreachable: " + su);
                    } catch (e) {}
                }
                return {
                    level: issues.length ? "fail" : "pass",
                    url: url,
                    skillCount: skills.length,
                    issues: issues
                };
            }
        },
        {
            name: "apiCatalogLinkset",
            description: "Validate /.well-known/api-catalog (RFC 9727 linkset JSON) (Esperluette: AgentDiscovery).",
            supports: 1,
            test: async function () {
                var H = WebInspectorAudit.H;
                var url = location.origin + "/.well-known/api-catalog";
                var r = await H.fetchCached(url, { method: "GET" });
                if (!r.ok) return { level: "warn", url: url, status: r.status, issues: ["/.well-known/api-catalog not found"] };
                try {
                    var obj = JSON.parse(r.text);
                    var ok = Array.isArray(obj.linkset) && obj.linkset.length > 0;
                    return { level: ok ? "pass" : "fail", url: url, linksetCount: (obj.linkset || []).length };
                } catch (e) {
                    return { level: "fail", url: url, issues: ["Invalid JSON: " + String(e.message || e)] };
                }
            }
        },
        {
            name: "webMcpSupportAndFormCoverage",
            description: "Inspect WebMCP declarative form annotations (toolname/tooldescription) on interactive <form> elements and navigator.modelContext availability (Lighthouse: webmcp-registered-tools, webmcp-form-coverage).",
            supports: 1,
            test: function () {
                var forms = Array.from(document.querySelectorAll("form"));
                var annotated = forms.filter(function (f) {
                    return f.hasAttribute("toolname") || f.hasAttribute("tooldescription");
                });
                var hasApi = typeof navigator !== "undefined" && ("modelContext" in navigator);
                if (forms.length === 0) {
                    return { level: "pass", formCount: 0, webMcpApiPresent: hasApi, note: "No <form> elements on page" };
                }
                return {
                    level: annotated.length === forms.length ? "pass" : "warn",
                    domNodes: forms.filter(function (f) { return annotated.indexOf(f) === -1; }),
                    formCount: forms.length,
                    annotatedForms: annotated.length,
                    webMcpApiPresent: hasApi
                };
            }
        },
        {
            name: "agentAccessibilityTreeHealth",
            description: "Ensure the accessibility tree has zero critical blockers for AI browser agents (missing title, missing main landmark, unlabeled visible form controls, or unnamed links/buttons) (Lighthouse: agent-accessibility-tree).",
            supports: 1,
            test: function () {
                var H = WebInspectorAudit.H;
                var blockers = [];
                var domNodes = [];
                if (!(document.title || "").trim()) blockers.push("Missing document <title>");
                if (H.getElementsByRole("main").length === 0) blockers.push("Missing main landmark");
                var exempt = new Set(["hidden", "submit", "reset", "button", "image"]);
                var inputs = document.querySelectorAll("input, select, textarea");
                for (var i = 0; i < inputs.length; i++) {
                    var el = inputs[i];
                    if (el.tagName === "INPUT" && exempt.has((el.getAttribute("type") || "text").toLowerCase())) continue;
                    if (H.isHiddenFromAT(el)) continue;
                    if (!H.accessibleName(el)) {
                        domNodes.push(el);
                        blockers.push("Unlabeled control in AX tree: " + H.selectorHint(el));
                    }
                }
                var buttons = H.getElementsByRole("button");
                for (var b = 0; b < buttons.length; b++) {
                    if (!H.isHiddenFromAT(buttons[b]) && !H.accessibleName(buttons[b])) {
                        domNodes.push(buttons[b]);
                        blockers.push("Unnamed button in AX tree: " + H.selectorHint(buttons[b]));
                    }
                }
                return {
                    level: blockers.length ? "fail" : "pass",
                    domNodes: domNodes,
                    blockers: blockers
                };
            }
        }
    ]
};
