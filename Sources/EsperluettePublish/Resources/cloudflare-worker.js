const MCP_TOOLS = [
  {
    name: "list_pages",
    description: "List all public pages on this site with titles, descriptions, and Markdown URLs.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false }
  },
  {
    name: "search_pages",
    description: "Search public pages on this site by keyword across titles, descriptions, and paths.",
    inputSchema: {
      type: "object",
      properties: { query: { type: "string", description: "Search keywords" } },
      required: ["query"],
      additionalProperties: false
    }
  },
  {
    name: "read_page",
    description: "Read the Markdown content of a page by its site path (for example '/' or '/cv').",
    inputSchema: {
      type: "object",
      properties: { path: { type: "string", description: "Site path starting with '/'" } },
      required: ["path"],
      additionalProperties: false
    }
  }
];

function applyHeaders(headers, addVaryAccept, pathname, status) {
  for (const [k, v] of BASE_HEADERS) {
    if (!headers.has(k)) headers.set(k, v);
  }
  const routeCSP =
    (status === 404 ? ROUTE_CSPS["/404.html"] : null) ||
    (pathname ? ROUTE_CSPS[pathname] || ROUTE_CSPS[normalizePath(pathname)] : null);
  if (routeCSP) headers.set("Content-Security-Policy", routeCSP);
  if (!headers.has("Link")) {
    for (const link of LINK_HEADERS) headers.append("Link", link);
  }
  if (addVaryAccept) {
    const vary = headers.get("Vary") || "";
    if (!vary.toLowerCase().split(",").map((s) => s.trim()).includes("accept")) {
      headers.append("Vary", "Accept");
    }
  }
}

function normalizePath(p) {
  if (!p || p === "/") return "/";
  return p.endsWith("/") ? p.slice(0, -1) : p;
}

function twinPath(pathname) {
  const p = pathname.endsWith("/") ? pathname.slice(0, -1) : pathname;
  if (p === "") return "/index.md";
  const last = p.slice(p.lastIndexOf("/") + 1);
  return last.includes(".") ? null : p + ".md";
}

function prefersMarkdown(header) {
  if (!header) return false;
  let md = -1, mdPos = 1e9, html = -1, htmlPos = 1e9, any = -1;
  header.split(",").forEach((part, pos) => {
    const [raw, ...params] = part.trim().split(";");
    const type = raw.trim().toLowerCase();
    let q = 1;
    for (const p of params) {
      const m = /^\s*q\s*=\s*([0-9.]+)\s*$/i.exec(p);
      if (m) q = Math.min(1, Math.max(0, parseFloat(m[1]) || 0));
    }
    if (type === "text/markdown") { if (q > md) { md = q; mdPos = pos; } }
    else if (type === "text/html" || type === "application/xhtml+xml") { if (q > html) { html = q; htmlPos = pos; } }
    else if (type === "*/*" || type === "text/*") any = Math.max(any, q);
  });
  if (md <= 0) return false;
  const other = html >= 0 ? html : any;
  if (other < 0 || md > other) return true;
  return md === other && html >= 0 && mdPos < htmlPos;
}

async function loadPages(url, env) {
  const res = await env.ASSETS.fetch(new Request(new URL("/api/pages.json", url)));
  if (!res.ok) return [];
  const data = await res.json();
  return Array.isArray(data.pages) ? data.pages : [];
}

function findPage(pages, target) {
  const norm = normalizePath(String(target || ""));
  return pages.find((p) => normalizePath(p.path) === norm || p.markdownPath === target || p.markdownUrl === target || p.url === target);
}

function jsonRPCResponse(payload, status = 200) {
  return new Response(payload === null ? null : JSON.stringify(payload), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, Accept, Mcp-Session-Id",
      "Cache-Control": "no-store"
    }
  });
}

async function handleMCPMessage(msg, url, env) {
  if (!msg || typeof msg !== "object" || msg.jsonrpc !== "2.0" || typeof msg.method !== "string") {
    return { jsonrpc: "2.0", id: msg?.id ?? null, error: { code: -32600, message: "Invalid Request" } };
  }
  const { id, method, params = {} } = msg;
  if (method === "notifications/initialized") return null;
  if (method === "ping") return { jsonrpc: "2.0", id, result: {} };
  if (method === "initialize") {
    return {
      jsonrpc: "2.0",
      id,
      result: {
        protocolVersion: "2025-03-26",
        serverInfo: SERVER_INFO,
        capabilities: { tools: { listChanged: false }, resources: { subscribe: false, listChanged: false }, prompts: { listChanged: false } }
      }
    };
  }
  if (method === "tools/list") return { jsonrpc: "2.0", id, result: { tools: MCP_TOOLS } };
  if (method === "prompts/list") return { jsonrpc: "2.0", id, result: { prompts: [] } };
  if (method === "resources/list") {
    const pages = await loadPages(url, env);
    return {
      jsonrpc: "2.0",
      id,
      result: {
        resources: pages.map((p) => ({ uri: p.markdownUrl, name: p.title, description: p.description, mimeType: "text/markdown" }))
      }
    };
  }
  if (method === "resources/read") {
    const pages = await loadPages(url, env);
    const page = findPage(pages, params.uri);
    if (!page) return { jsonrpc: "2.0", id, error: { code: -32602, message: "Unknown resource URI" } };
    const mdRes = await env.ASSETS.fetch(new Request(new URL(page.markdownPath, url)));
    if (!mdRes.ok) return { jsonrpc: "2.0", id, error: { code: -32603, message: "Resource unavailable" } };
    return { jsonrpc: "2.0", id, result: { contents: [{ uri: page.markdownUrl, mimeType: "text/markdown", text: await mdRes.text() }] } };
  }
  if (method === "tools/call") {
    const pages = await loadPages(url, env);
    const name = params.name;
    const args = params.arguments || {};
    if (name === "list_pages") {
      return { jsonrpc: "2.0", id, result: { content: [{ type: "text", text: JSON.stringify(pages, null, 2) }] } };
    }
    if (name === "search_pages") {
      const q = String(args.query || "").trim().toLowerCase();
      if (!q) return { jsonrpc: "2.0", id, error: { code: -32602, message: "Missing query" } };
      const hits = pages.filter((p) => (p.title + " " + p.description + " " + p.path).toLowerCase().includes(q));
      return { jsonrpc: "2.0", id, result: { content: [{ type: "text", text: JSON.stringify(hits, null, 2) }] } };
    }
    if (name === "read_page") {
      const page = findPage(pages, args.path);
      if (!page) return { jsonrpc: "2.0", id, error: { code: -32602, message: "Unknown page path" } };
      const mdRes = await env.ASSETS.fetch(new Request(new URL(page.markdownPath, url)));
      if (!mdRes.ok) return { jsonrpc: "2.0", id, error: { code: -32603, message: "Markdown twin unavailable" } };
      return { jsonrpc: "2.0", id, result: { content: [{ type: "text", text: await mdRes.text() }] } };
    }
    return { jsonrpc: "2.0", id, error: { code: -32602, message: "Unknown tool" } };
  }
  return { jsonrpc: "2.0", id, error: { code: -32601, message: "Method not found" } };
}

async function handleMCP(request, url, env) {
  if (request.method === "OPTIONS") return jsonRPCResponse(null, 204);
  if (request.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405, headers: { Allow: "POST, OPTIONS" } });
  }
  let body;
  try { body = await request.json(); } catch {
    return jsonRPCResponse({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }, 400);
  }
  if (Array.isArray(body)) {
    const results = (await Promise.all(body.map((m) => handleMCPMessage(m, url, env)))).filter(Boolean);
    return results.length ? jsonRPCResponse(results, 200) : jsonRPCResponse(null, 202);
  }
  const result = await handleMCPMessage(body, url, env);
  return result === null ? jsonRPCResponse(null, 202) : jsonRPCResponse(result, 200);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/mcp") return handleMCP(request, url, env);
    if (request.method !== "GET" && request.method !== "HEAD") return env.ASSETS.fetch(request);

    const rule = REDIRECTS[url.pathname] || REDIRECTS[normalizePath(url.pathname)];
    if (rule) {
      if (rule.status === 200) {
        const rewritten = await env.ASSETS.fetch(new Request(new URL(rule.to, url), { method: request.method, headers: request.headers }));
        const out = new Response(rewritten.body, rewritten);
        applyHeaders(out.headers, false, rule.to, rewritten.status);
        return out;
      }
      return Response.redirect(new URL(rule.to, url).toString(), rule.status);
    }

    const twin = twinPath(url.pathname);
    if (twin && prefersMarkdown(request.headers.get("Accept") || "")) {
      const res = await env.ASSETS.fetch(new Request(new URL(twin, url), { method: request.method, headers: request.headers }));
      if (res.ok) {
        const text = await res.text();
        const headers = new Headers(res.headers);
        headers.set("Content-Type", "text/markdown; charset=utf-8");
        headers.set("x-markdown-tokens", String(Math.ceil(text.length / 4)));
        headers.delete("Content-Length");
        headers.delete("Content-Encoding");
        applyHeaders(headers, true);
        return new Response(request.method === "HEAD" ? null : text, { status: 200, headers });
      }
    }

    const res = await env.ASSETS.fetch(request);
    const isHTML = (res.headers.get("Content-Type") || "").startsWith("text/html");
    const out = new Response(res.body, res);
    applyHeaders(out.headers, isHTML, url.pathname, res.status);
    return out;
  }
};
