(() => {
  const ctx = document.modelContext || navigator.modelContext;
  if (!ctx || typeof ctx.registerTool !== "function") return;
  const controller = new AbortController();
  window.addEventListener("pagehide", () => controller.abort(), { once: true });

  let pagesPromise = null;
  const loadPages = () => {
    if (!pagesPromise) {
      pagesPromise = fetch("/api/pages.json")
        .then((r) => (r.ok ? r.json() : { pages: [] }))
        .then((d) => (Array.isArray(d.pages) ? d.pages : []));
    }
    return pagesPromise;
  };
  const norm = (p) => (!p || p === "/" ? "/" : String(p).replace(/\/+$/, ""));
  const findPage = (pages, target) =>
    pages.find((p) => norm(p.path) === norm(target) || p.markdownPath === target || p.url === target);

  const tools = [
    {
      name: "list_pages",
      description: "List all public pages on this site with titles, descriptions, and Markdown URLs.",
      inputSchema: { type: "object", properties: {}, additionalProperties: false },
      async execute() { return { pages: await loadPages() }; }
    },
    {
      name: "search_pages",
      description: "Search public pages on this site by keyword across titles, descriptions, and paths.",
      inputSchema: {
        type: "object",
        properties: { query: { type: "string", description: "Search keywords" } },
        required: ["query"],
        additionalProperties: false
      },
      async execute({ query } = {}) {
        const q = String(query || "").trim().toLowerCase();
        const pages = await loadPages();
        const matches = q
          ? pages.filter((p) => (p.title + " " + p.description + " " + p.path).toLowerCase().includes(q))
          : pages;
        return { matches };
      }
    },
    {
      name: "read_page",
      description: "Read the Markdown twin of a page on this site by path (for example '/' or '/cv').",
      inputSchema: {
        type: "object",
        properties: { path: { type: "string", description: "Site path starting with '/'" } },
        required: ["path"],
        additionalProperties: false
      },
      async execute({ path } = {}) {
        const page = findPage(await loadPages(), path);
        if (!page) return { error: "Unknown page path" };
        const res = await fetch(page.markdownPath);
        if (!res.ok) return { error: "Unable to load Markdown twin" };
        return { path: page.path, title: page.title, markdown: await res.text() };
      }
    },
    {
      name: "navigate_to_page",
      description: "Navigate the browser to a public page on this site.",
      inputSchema: {
        type: "object",
        properties: { path: { type: "string", description: "Site path starting with '/'" } },
        required: ["path"],
        additionalProperties: false
      },
      async execute({ path } = {}) {
        const page = findPage(await loadPages(), path);
        if (!page) return { error: "Unknown page path" };
        window.location.assign(page.path);
        return { navigatedTo: page.path };
      }
    }
  ];

  for (const tool of tools) {
    try {
      Promise.resolve(ctx.registerTool(tool, { signal: controller.signal })).catch(() => {});
    } catch {}
  }
})();
