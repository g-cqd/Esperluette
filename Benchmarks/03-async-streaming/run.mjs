import { spawn, execSync } from "node:child_process";
import { existsSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { rssMBForPid, waitForURL, withChromePage, runSync } from "../lib/bench-utils.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const NODE_DIR = join(HERE, "react-streaming-node");
const AMP_DIR = join(HERE, "ampersand-swift");

if (!existsSync(join(NODE_DIR, "node_modules"))) {
  runSync("bun", ["install", "--silent"], NODE_DIR);
}
runSync("swift", ["build", "-c", "release", "--product", "PulseApp"], AMP_DIR);
const ampBin = join(execSync("swift build -c release --show-bin-path", { cwd: AMP_DIR }).toString().trim(), "PulseApp");

const nodeProc = spawn("node", [join(NODE_DIR, "server.mjs")], { env: { ...process.env, PORT: "8930" }, stdio: "ignore" });
const ampProc = spawn(ampBin, [], { env: { ...process.env, PORT: "8931" }, stdio: "ignore" });

async function benchStreams(name, url, count) {
  await Promise.all(Array.from({ length: 8 }, () => fetch(url).then((r) => r.text())));
  const ttfbs = [], totals = [];
  let ok = 0, fail = 0;
  const wallStart = performance.now();
  await Promise.all(Array.from({ length: count }, async () => {
    const t0 = performance.now();
    try {
      const res = await fetch(url);
      const reader = res.body.getReader();
      let gotFirst = false, bytes = 0;
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (!gotFirst && value && value.byteLength > 0) { ttfbs.push(performance.now() - t0); gotFirst = true; }
        bytes += value.byteLength;
      }
      totals.push(performance.now() - t0);
      if (res.ok && bytes > 1000) ok++; else fail++;
    } catch { fail++; }
  }));
  const wallMs = Number((performance.now() - wallStart).toFixed(1));
  ttfbs.sort((a, b) => a - b); totals.sort((a, b) => a - b);
  const p = (arr, q) => Number((arr[Math.min(arr.length - 1, Math.floor(arr.length * q))] || 0).toFixed(1));
  return { name, count, ok, fail, wallMs, ttfbP50Ms: p(ttfbs, 0.5), ttfbP99Ms: p(ttfbs, 0.99), completeP99Ms: p(totals, 0.99) };
}

try {
  await Promise.all([waitForURL("http://127.0.0.1:8930/health"), waitForURL("http://127.0.0.1:8931/health")]);

  const streams200 = [
    await benchStreams("Ampersand Streaming (Swift TaskGroup)", "http://127.0.0.1:8931/", 200),
    await benchStreams("Node 26 + React 19 renderToPipeableStream", "http://127.0.0.1:8930/", 200),
    await benchStreams("Node 26 + Blocking MERN renderToString", "http://127.0.0.1:8930/blocking", 200),
  ];
  const streams500 = [
    await benchStreams("Ampersand Streaming (Swift TaskGroup)", "http://127.0.0.1:8931/", 500),
    await benchStreams("Node 26 + React 19 renderToPipeableStream", "http://127.0.0.1:8930/", 500),
  ];
  const rssAfter500MB = { ampersand: rssMBForPid(ampProc.pid), nodeReact: rssMBForPid(nodeProc.pid) };

  const chromeTimeline = (url, port) => withChromePage(port, async ({ send, errors }) => {
    await send("Page.addScriptToEvaluateOnNewDocument", {
      source: `(() => {
        window.__slotTimes = {};
        const check = () => {
          for (const el of document.querySelectorAll("[data-slot-ready]")) {
            const k = el.getAttribute("data-slot-ready");
            if (!(k in window.__slotTimes)) window.__slotTimes[k] = Number(performance.now().toFixed(1));
          }
        };
        new MutationObserver(check).observe(document, { childList: true, subtree: true });
      })();`,
    });
    await send("Page.navigate", { url });
    await new Promise((r) => setTimeout(r, 900));
    const r = await send("Runtime.evaluate", {
      returnByValue: true,
      expression: `(() => {
        const nav = performance.getEntriesByType("navigation")[0];
        const fcp = performance.getEntriesByType("paint").find(p => p.name === "first-contentful-paint");
        return {
          ttfbMs: Number((nav.responseStart - nav.startTime).toFixed(1)),
          fcpMs: fcp ? Number(fcp.startTime.toFixed(1)) : 0,
          slotTimes: window.__slotTimes,
          heapMB: Number((performance.memory.usedJSHeapSize / 1048576).toFixed(2)),
        };
      })()`,
    });
    return { errors, ...r.result.value };
  });

  const chrome = {
    ampersand: await chromeTimeline("http://127.0.0.1:8931/", 8935),
    reactStream: await chromeTimeline("http://127.0.0.1:8930/", 8936),
    blockingMern: await chromeTimeline("http://127.0.0.1:8930/blocking", 8937),
  };

  console.log(JSON.stringify({ suite: "03-async-streaming", streams200, streams500, rssAfter500MB, chrome }, null, 2));
} finally {
  ampProc.kill(); nodeProc.kill();
}
