import { readFileSync, existsSync } from "node:fs";
import { readdirSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { gzipSize, median, withChromePage, runSync } from "../lib/bench-utils.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(HERE, "../..");
const REACT_DIR = join(HERE, "react-virtual");

if (!existsSync(join(REACT_DIR, "dist"))) {
  runSync("bun", ["install", "--silent"], REACT_DIR);
  runSync("bun", ["run", "build"], REACT_DIR);
}

// Extract exact AmpersandKernel.source from Sources/Ampersand/AmpersandKernel.swift
const kernelSwift = readFileSync(join(REPO, "Sources/Ampersand/AmpersandKernel.swift"), "utf8");
const m = kernelSwift.match(/public static let source: String = #"""\n([\s\S]*?)\n\s*"""#/);
if (!m) throw new Error("Failed to extract AmpersandKernel.source");
const kernelJS = m[1];

const ampersandHTML = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>100k Virtual List (Ampersand)</title>
<style>
body{margin:0;font-family:system-ui}
#viewport{height:560px;overflow:auto;position:relative;border:1px solid #333}
#list{position:absolute;inset:0}
.v-row{display:grid;grid-template-columns:110px 1fr 70px;align-items:center;padding:0 12px;border-bottom:1px solid #222;box-sizing:border-box}
</style></head><body>
<div id="viewport"><div id="spacer"></div><div id="list"></div></div>
<template id="tpl-row"><div class="v-row"><span data-f="id"></span><span data-f="title"></span><span data-f="status"></span></div></template>
<script type="module" src="/app.js"></script>
</body></html>`;

const ampersandAppJS = `
import { mountVirtualList } from "/es-kernel.js";
const COUNT = 100_000;
const ITEMS = Array.from({ length: COUNT }, (_, i) => ({
  id: "ROW-" + String(i).padStart(6, "0"),
  title: "Event log entry #" + i + " · shard-" + (i % 16),
  status: i % 5 === 0 ? "WARN" : "OK",
}));
const vp = document.getElementById("viewport");
const ctrl = mountVirtualList({
  viewport: vp,
  spacer: document.getElementById("spacer"),
  listEl: document.getElementById("list"),
  templateEl: document.getElementById("tpl-row"),
  rowHeight: 36,
  overscan: 6,
  getTotal: () => COUNT,
  getRow: (i) => ITEMS[i],
  bindRow: (el, item) => {
    let r = el.__r;
    if (!r) { r = [el.children[0], el.children[1], el.children[2]]; el.__r = r; }
    if (r[0].textContent !== item.id) r[0].textContent = item.id;
    if (r[1].textContent !== item.title) r[1].textContent = item.title;
    if (r[2].textContent !== item.status) r[2].textContent = item.status;
  },
});
window.__scrollToY = (y) => { vp.scrollTop = y; ctrl.refresh(); };
`;

const ampSrv = Bun.serve({
  hostname: "127.0.0.1", port: 8940,
  fetch(req) {
    const p = new URL(req.url).pathname;
    if (p === "/") return new Response(ampersandHTML, { headers: { "Content-Type": "text/html; charset=utf-8" } });
    if (p === "/es-kernel.js") return new Response(kernelJS, { headers: { "Content-Type": "text/javascript; charset=utf-8" } });
    if (p === "/app.js") return new Response(ampersandAppJS, { headers: { "Content-Type": "text/javascript; charset=utf-8" } });
    return new Response(null, { status: 204 });
  },
});

const reactSrv = Bun.serve({
  hostname: "127.0.0.1", port: 8941,
  fetch(req) {
    const p = new URL(req.url).pathname;
    if (p === "/favicon.ico") return new Response(null, { status: 204 });
    return new Response(Bun.file(join(REACT_DIR, "dist", p === "/" ? "index.html" : p.replace(/^\/+/, ""))));
  },
});

try {
  let reactRaw = 0, reactGzip = 0;
  for (const f of readdirSync(join(REACT_DIR, "dist/assets"))) {
    if (f.endsWith(".js")) {
      const b = readFileSync(join(REACT_DIR, "dist/assets", f));
      reactRaw += b.byteLength; reactGzip += gzipSize(b);
    }
  }

  const runScrollBench = (url, port) => withChromePage(port, async ({ send, errors }) => {
    await send("Page.navigate", { url });
    await new Promise((r) => setTimeout(r, 700));
    const r = await send("Runtime.evaluate", {
      returnByValue: true,
      expression: `(() => {
        const vp = document.getElementById("viewport");
        // Sweep 60 positions across all 100,000 rows (3,600,000px total height)
        const steps = 60;
        const maxY = 3_590_000;
        // Warmup
        window.__scrollToY(500_000); void vp.offsetHeight;
        window.__scrollToY(0); void vp.offsetHeight;
        const times = [];
        let maxDomRows = 0;
        for (let i = 1; i <= steps; i++) {
          const y = Math.floor((maxY / steps) * i);
          const t0 = performance.now();
          window.__scrollToY(y);
          void vp.offsetHeight;
          times.push(performance.now() - t0);
          const count = document.querySelectorAll(".v-row").length;
          if (count > maxDomRows) maxDomRows = count;
        }
        times.sort((a, b) => a - b);
        const lastVisible = document.querySelector(".v-row:last-child")?.textContent || "";
        return {
          maxDomRows,
          scrollStepP50Ms: Number(times[Math.floor(times.length * 0.5)].toFixed(2)),
          scrollStepP95Ms: Number(times[Math.floor(times.length * 0.95)].toFixed(2)),
          scrollStepMaxMs: Number(times[times.length - 1].toFixed(2)),
          totalSweepMs: Number(times.reduce((a, b) => a + b, 0).toFixed(2)),
          heapMB: Number((performance.memory.usedJSHeapSize / 1048576).toFixed(2)),
          lastVisible,
        };
      })()`,
    });
    return { errors, ...r.result.value };
  });

  const amp = await runScrollBench("http://127.0.0.1:8940/", 8945);
  const react = await runScrollBench("http://127.0.0.1:8941/", 8946);

  console.log(JSON.stringify({
    suite: "04-virtual-list-100k",
    jsPayloads: {
      ampersand: { rawB: Buffer.byteLength(kernelJS) + Buffer.byteLength(ampersandAppJS), gzipB: gzipSize(kernelJS) + gzipSize(ampersandAppJS) },
      reactVirtual: { rawB: reactRaw, gzipB: reactGzip },
    },
    ampersand100k: amp,
    reactVirtual100k: react,
  }, null, 2));
} finally {
  ampSrv.stop(); reactSrv.stop();
}
