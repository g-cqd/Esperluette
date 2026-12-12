const MAX_MCP_BODY_BYTES = 32768;
const MAX_MCP_BATCH_SIZE = 16;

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

function canonicalPath(raw) {
  if (!raw) return "/";
  let decoded = raw;
  try { decoded = decodeURIComponent(raw); } catch {}
  return normalizePath(decoded);
}

function applyHeaders(headers, addVaryAccept, pathname, status) {
  for (const [k, v] of BASE_HEADERS) {
    if (!headers.has(k)) headers.set(k, v);
  }
  if (!status || status < 500) {
    const canon = pathname ? canonicalPath(pathname) : null;
    const routeCSP =
      (status === 404 ? ROUTE_CSPS["/404.html"] : null) ||
      (pathname ? ROUTE_CSPS[pathname] || (canon ? ROUTE_CSPS[canon] : null) : null);
    if (routeCSP) headers.set("Content-Security-Policy", routeCSP);
  }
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

function isAllowedMCPOrigin(origin, url) {
  if (!origin) return true; // Non-browser CLI/agent clients omit Origin.
  if (origin === url.origin) return true;
  try {
    const parsed = new URL(origin);
    const h = parsed.hostname;
    if (h === "localhost" || h === "127.0.0.1" || h === "[::1]") return true;
  } catch {
    return false;
  }
  return false;
}

async function loadPages(url, env, cache) {
  if (cache && cache.pages) return cache.pages;
  const res = await env.ASSETS.fetch(new Request(new URL("/api/pages.json", url)));
  const pages = res.ok ? (await res.json()).pages : [];
  const list = Array.isArray(pages) ? pages : [];
  if (cache) cache.pages = list;
  return list;
}

function findPage(pages, target) {
  const norm = normalizePath(String(target || ""));
  return pages.find((p) => normalizePath(p.path) === norm || p.markdownPath === target || p.markdownUrl === target || p.url === target);
}

function jsonRPCResponse(payload, status = 200, origin = null) {
  const headers = {
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, Accept, Mcp-Session-Id, Mcp-Protocol-Version",
    "Vary": "Origin",
    "Cache-Control": "no-store"
  };
  if (origin) headers["Access-Control-Allow-Origin"] = origin;
  return new Response(payload === null ? null : JSON.stringify(payload), { status, headers });
}

async function handleMCPMessage(msg, url, env, cache) {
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
    const pages = await loadPages(url, env, cache);
    return {
      jsonrpc: "2.0",
      id,
      result: {
        resources: pages.map((p) => ({ uri: p.markdownUrl, name: p.title, description: p.description, mimeType: "text/markdown" }))
      }
    };
  }
  if (method === "resources/read") {
    const pages = await loadPages(url, env, cache);
    const page = findPage(pages, params.uri);
    if (!page) return { jsonrpc: "2.0", id, error: { code: -32602, message: "Unknown resource URI" } };
    const mdRes = await env.ASSETS.fetch(new Request(new URL(page.markdownPath, url)));
    if (!mdRes.ok) return { jsonrpc: "2.0", id, error: { code: -32603, message: "Resource unavailable" } };
    return { jsonrpc: "2.0", id, result: { contents: [{ uri: page.markdownUrl, mimeType: "text/markdown", text: await mdRes.text() }] } };
  }
  if (method === "tools/call") {
    const pages = await loadPages(url, env, cache);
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
  const origin = request.headers.get("Origin");
  if (!isAllowedMCPOrigin(origin, url)) {
    return new Response("Forbidden Origin", { status: 403, headers: { "Vary": "Origin", "Cache-Control": "no-store" } });
  }
  if (request.method === "OPTIONS") return jsonRPCResponse(null, 204, origin);
  if (request.method !== "POST") {
    return new Response("Method Not Allowed", { status: 405, headers: { Allow: "POST, OPTIONS" } });
  }
  const declaredLen = parseInt(request.headers.get("Content-Length") || "0", 10);
  if (Number.isFinite(declaredLen) && declaredLen > MAX_MCP_BODY_BYTES) {
    return new Response("Content Too Large", { status: 413, headers: { "Cache-Control": "no-store" } });
  }
  let rawText;
  try { rawText = await request.text(); } catch {
    return jsonRPCResponse({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }, 400, origin);
  }
  if (rawText.length > MAX_MCP_BODY_BYTES) {
    return new Response("Content Too Large", { status: 413, headers: { "Cache-Control": "no-store" } });
  }
  let body;
  try { body = JSON.parse(rawText); } catch {
    return jsonRPCResponse({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }, 400, origin);
  }
  const cache = {};
  if (Array.isArray(body)) {
    if (body.length === 0 || body.length > MAX_MCP_BATCH_SIZE) {
      return jsonRPCResponse(
        { jsonrpc: "2.0", id: null, error: { code: -32600, message: "Invalid batch size" } },
        400,
        origin
      );
    }
    const results = (await Promise.all(body.map((m) => handleMCPMessage(m, url, env, cache)))).filter(Boolean);
    return results.length ? jsonRPCResponse(results, 200, origin) : jsonRPCResponse(null, 202, origin);
  }
  const result = await handleMCPMessage(body, url, env, cache);
  return result === null ? jsonRPCResponse(null, 202, origin) : jsonRPCResponse(result, 200, origin);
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
