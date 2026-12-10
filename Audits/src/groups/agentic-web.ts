import type { AuditGroupSpec } from "../types.ts";

/**
 * Group 6: Agentic Web & AI Discovery (8 checks)
 * Parity with Google Lighthouse 13.7 Agentic Browsing (llms.txt, ARD 1.0, WebMCP, Agent A11y Tree)
 * and Esperluette AgentDiscovery (MCP Server Card, Agent Skills, API Catalog, Markdown negotiation).
 */
export const agenticWebGroup: AuditGroupSpec = {
    name: "Agentic Web & AI Discovery",
    fileName: "AgenticWeb.audit",
    description:
        "Validates llms.txt, Markdown content negotiation, ARD 1.0 catalog (agent-skills profile + 2-5 representativeQueries), MCP Server Card (SEP-1649), Agent Skills Index (RFC v0.2.0), API Catalog (RFC 9727), WebMCP, and Agent Accessibility Tree.",
    supports: 1,
    tests: [
        {
            name: "llmsTxtConformance",
            description: "Fetch /llms.txt and verify Markdown H1 heading and structured links (Lighthouse: llms-txt).",
            supports: 1,
            test: async () => {
                const url = location.origin + "/llms.txt";
                const r = await WebInspectorAudit.H.fetchCached(url);
                if (!r.ok) return { level: "warn", url, status: r.status, issues: ["/llms.txt not found (HTTP " + r.status + ")"] };
                const issues: string[] = [];
                if (!/^#\s+\S+/m.test(r.text)) issues.push("/llms.txt missing top-level H1 heading (# Title)");
                if (!/\[[^\]]+\]\(https?:\/\/[^)]+\)/m.test(r.text)) issues.push("/llms.txt contains no Markdown links");
                return { level: issues.length ? "fail" : "pass", url, bytes: r.text.length, issues };
            }
        },
        {
            name: "markdownTwinAndContentNegotiation",
            description: "Check <link rel='alternate' type='text/markdown'> and test Accept: text/markdown content negotiation on the current URL (Esperluette Markdown twin).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const alt = document.querySelector("head link[rel='alternate'][type='text/markdown']");
                const altHref = (alt?.getAttribute("href") || "").trim();
                let alternateReachable = false;
                if (altHref) {
                    const altResp = await H.fetchCached(new URL(altHref, location.href).href);
                    alternateReachable =
                        altResp.ok && altResp.text.trim().length > 0 && !altResp.text.trim().startsWith("<!DOCTYPE");
                }
                const negResp = await H.fetchCached(location.href, { headers: { Accept: "text/markdown" } });
                const acceptHeaderNegotiated = negResp.ok && (negResp.headers["content-type"] || "").toLowerCase().includes("text/markdown");
                return {
                    level: alternateReachable || acceptHeaderNegotiated ? "pass" : "warn",
                    domNodes: alt ? [alt] : [],
                    alternateMarkdownHref: altHref || null,
                    alternateReachable,
                    acceptHeaderNegotiated
                };
            }
        },
        {
            name: "ardCatalogSchema",
            description: "Validate ARD 1.0 manifest at /.well-known/ai-catalog.json, /.well-known/ard.json, or <link rel='ard'> — enforcing text/markdown profile='urn:air:agent-skills' and 2-5 representativeQueries (Lighthouse + Esperluette).",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const link = document.querySelector("head link[rel='ard']");
                const candidates: string[] = [];
                if (link?.getAttribute("href")) candidates.push(new URL(link.getAttribute("href") || "", location.href).href);
                candidates.push(location.origin + "/.well-known/ai-catalog.json", location.origin + "/.well-known/ard.json");
                let found = null;
                for (const url of candidates) {
                    const r = await H.fetchCached(url);
                    if (r.ok) {
                        found = r;
                        break;
                    }
                }
                if (!found) {
                    return {
                        level: "warn",
                        checkedUrls: candidates,
                        issues: ["No ARD manifest found at /.well-known/ai-catalog.json or /.well-known/ard.json"]
                    };
                }
                let obj: Record<string, unknown>;
                try {
                    obj = JSON.parse(found.text) as Record<string, unknown>;
                } catch (e) {
                    return { level: "fail", url: found.url, issues: ["Invalid ARD JSON: " + String((e as Error)?.message || e)] };
                }
                const failures: string[] = [];
                const warnings: string[] = [];
                const host = obj.host as Record<string, unknown> | undefined;
                if (!obj.specVersion) failures.push("Missing specVersion");
                if (!host?.displayName || !host?.identifier) failures.push("Missing host.displayName or host.identifier");
                const entries = Array.isArray(obj.entries) ? (obj.entries as Array<Record<string, unknown>>) : [];
                if (!entries.length) failures.push("entries array is missing or empty");
                entries.forEach((e, idx) => {
                    const label = String(e.displayName || e.identifier || "entry#" + idx);
                    if (!e.identifier || !e.url || !e.type) failures.push(label + " missing identifier, url, or type");
                    const t = String(e.type || "").trim().toLowerCase();
                    if (t === "text/markdown" || (t.startsWith("text/markdown") && !t.includes("urn:air:agent-skills"))) {
                        warnings.push(label + ": text/markdown missing profile='urn:air:agent-skills'");
                    }
                    const queries = Array.isArray(e.representativeQueries) ? e.representativeQueries : [];
                    if (queries.length < 2 || queries.length > 5) {
                        warnings.push(label + ": representativeQueries has " + queries.length + " item(s) (recommended 2 to 5)");
                    }
                });
                return {
                    level: failures.length ? "fail" : warnings.length ? "warn" : "pass",
                    url: found.url,
                    specVersion: (obj.specVersion as string) || null,
                    entryCount: entries.length,
                    failures,
                    warnings
                };
            }
        },
        {
            name: "mcpServerCard",
            description: "Validate /.well-known/mcp/server-card.json (SEP-1649) JSON schema, serverInfo, and capabilities (Esperluette: AgentDiscovery).",
            supports: 1,
            test: async () => {
                const url = location.origin + "/.well-known/mcp/server-card.json";
                const r = await WebInspectorAudit.H.fetchCached(url);
                if (!r.ok) return { level: "warn", url, status: r.status, issues: ["MCP server-card.json not found"] };
                try {
                    const obj = JSON.parse(r.text) as Record<string, unknown>;
                    const info = obj.serverInfo as Record<string, unknown> | undefined;
                    const issues: string[] = [];
                    if (!info?.name) issues.push("Missing serverInfo.name");
                    if (!obj.capabilities) issues.push("Missing capabilities object");
                    return { level: issues.length ? "fail" : "pass", url, serverName: (info?.name as string) || null, issues };
                } catch (e) {
                    return { level: "fail", url, issues: ["Invalid JSON: " + String((e as Error)?.message || e)] };
                }
            }
        },
        {
            name: "agentSkillsIndex",
            description: "Validate /.well-known/agent-skills/index.json (RFC v0.2.0) and verify listed SKILL.md endpoints are reachable with sha256 digests.",
            supports: 1,
            test: async () => {
                const H = WebInspectorAudit.H;
                const url = location.origin + "/.well-known/agent-skills/index.json";
                const r = await H.fetchCached(url);
                if (!r.ok) return { level: "warn", url, status: r.status, issues: ["Agent Skills index.json not found"] };
                let obj: Record<string, unknown>;
                try {
                    obj = JSON.parse(r.text) as Record<string, unknown>;
                } catch (e) {
                    return { level: "fail", url, issues: ["Invalid JSON: " + String((e as Error)?.message || e)] };
                }
                const skills = Array.isArray(obj.skills) ? (obj.skills as Array<Record<string, unknown>>) : [];
                const issues: string[] = [];
                if (!skills.length) issues.push("skills array is empty");
                for (let i = 0; i < Math.min(skills.length, 10); i++) {
                    const s = skills[i];
                    if (!s.name || !s.url) {
                        issues.push("Skill #" + i + " missing name or url");
                        continue;
                    }
                    if (!String(s.digest || "").startsWith("sha256:")) {
                        issues.push("Skill '" + String(s.name) + "' missing sha256 digest");
                    }
                    try {
                        const su = new URL(String(s.url), location.origin).href;
                        const sr = await H.fetchCached(su, { method: "HEAD" });
                        if (!sr.ok) issues.push("Skill '" + String(s.name) + "' URL unreachable: " + su);
                    } catch {
                        // Ignore malformed skill URL
                    }
                }
                return { level: issues.length ? "fail" : "pass", url, skillCount: skills.length, issues };
            }
        },
        {
            name: "apiCatalogLinkset",
            description: "Validate /.well-known/api-catalog (RFC 9727 linkset JSON) (Esperluette: AgentDiscovery).",
            supports: 1,
            test: async () => {
                const url = location.origin + "/.well-known/api-catalog";
                const r = await WebInspectorAudit.H.fetchCached(url);
                if (!r.ok) return { level: "warn", url, status: r.status, issues: ["/.well-known/api-catalog not found"] };
                try {
                    const obj = JSON.parse(r.text) as Record<string, unknown>;
                    const list = Array.isArray(obj.linkset) ? obj.linkset : [];
                    return { level: list.length ? "pass" : "fail", url, linksetCount: list.length };
                } catch (e) {
                    return { level: "fail", url, issues: ["Invalid JSON: " + String((e as Error)?.message || e)] };
                }
            }
        },
        {
            name: "webMcpSupportAndFormCoverage",
            description: "Inspect WebMCP declarative form annotations (toolname/tooldescription) on <form> elements and navigator.modelContext availability (Lighthouse).",
            supports: 1,
            test: () => {
                const forms = Array.from(document.querySelectorAll("form"));
                const annotated = forms.filter((f) => f.hasAttribute("toolname") || f.hasAttribute("tooldescription"));
                const webMcpApiPresent = typeof navigator !== "undefined" && "modelContext" in navigator;
                if (!forms.length) return { level: "pass", formCount: 0, webMcpApiPresent };
                return {
                    level: annotated.length === forms.length ? "pass" : "warn",
                    domNodes: forms.filter((f) => !annotated.includes(f)),
                    formCount: forms.length,
                    annotatedForms: annotated.length,
                    webMcpApiPresent
                };
            }
        },
        {
            name: "agentAccessibilityTreeHealth",
            description: "Ensure the accessibility tree has zero critical blockers for AI browser agents (Lighthouse: agent-accessibility-tree).",
            supports: 1,
            test: () => {
                const H = WebInspectorAudit.H;
                const blockers: string[] = [];
                const domNodes: Element[] = [];
                if (!(document.title || "").trim()) blockers.push("Missing document <title>");
                if (!H.getElementsByRole("main").length) blockers.push("Missing main landmark");
                const exempt = new Set(["hidden", "submit", "reset", "button", "image"]);
                for (const el of document.querySelectorAll("input, select, textarea")) {
                    if (el.tagName === "INPUT" && exempt.has((el.getAttribute("type") || "text").toLowerCase())) continue;
                    if (!H.isHiddenFromAT(el) && !H.accessibleName(el)) {
                        domNodes.push(el);
                        blockers.push("Unlabeled control in AX tree: " + H.selectorHint(el));
                    }
                }
                for (const btn of H.getElementsByRole("button")) {
                    if (!H.isHiddenFromAT(btn) && !H.accessibleName(btn)) {
                        domNodes.push(btn);
                        blockers.push("Unnamed button in AX tree: " + H.selectorHint(btn));
                    }
                }
                return { level: blockers.length ? "fail" : "pass", domNodes, blockers };
            }
        }
    ]
};
