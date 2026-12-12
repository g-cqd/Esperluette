import { spawn, execSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { rssMBForPid, waitForURL, withChromePage, runSync } from "../lib/bench-utils.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(HERE, "../..");
const PULSE_DIR = join(REPO, "Benchmarks/03-async-streaming/ampersand-swift");

runSync("swift", ["build", "-c", "release", "--product", "PulseApp"], PULSE_DIR);
const pulseBin = join(execSync("swift build -c release --show-bin-path", { cwd: PULSE_DIR }).toString().trim(), "PulseApp");

const pulseProc = spawn(pulseBin, [], { env: { ...process.env, PORT: "8950" }, stdio: "ignore" });

// Serve an offline-first test harness page on the same origin via proxy or dedicated offline demo
const syncWorkerSwift = readFileSync(join(REPO, "Sources/Ampersand/SyncWorkerRuntime.swift"), "utf8");
const m = syncWorkerSwift.match(/public static let source: String = #"""\n([\s\S]*?)\n\s*"""#/);
if (!m) throw new Error("Failed to extract SyncWorkerRuntime.source");
const syncWorkerJS = m[1];

const harnessHTML = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>Offline Sync E2E Harness</title></head>
<body>
<div id="status">boot</div>
<script type="module">
const DB_NAME = "amp_offline_bench_v1";
function openDB() {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, 1);
    req.onupgradeneeded = () => { if (!req.result.objectStoreNames.contains("q")) req.result.createObjectStore("q", { keyPath: "mutationID" }); };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}
async function enqueue(item) {
  const db = await openDB();
  return new Promise((res, rej) => {
    const tx = db.transaction("q", "readwrite");
    tx.objectStore("q").put(item);
    tx.oncomplete = () => res();
    tx.onerror = () => rej(tx.error);
  });
}
async function readAll() {
  const db = await openDB();
  return new Promise((res, rej) => {
    const tx = db.transaction("q", "readonly");
    const r = tx.objectStore("q").getAll();
    r.onsuccess = () => res(r.result);
    r.onerror = () => rej(r.error);
  });
}
async function clearAll() {
  const db = await openDB();
  return new Promise((res, rej) => {
    const tx = db.transaction("q", "readwrite");
    tx.objectStore("q").clear();
    tx.oncomplete = () => res();
    tx.onerror = () => rej(tx.error);
  });
}
async function flushToServer() {
  const items = await readAll();
  let synced = 0;
  for (const it of items) {
    const res = await fetch("/api/incidents/edit", {
      method: "POST",
      headers: { "Content-Type": "application/json", "X-Role": "oncall" },
      body: JSON.stringify(it),
    });
    if (res.ok) synced++;
  }
  if (synced === items.length) await clearAll();
  return { attempted: items.length, synced };
}
window.__offlineBench = { enqueue, readAll, flushToServer };
document.getElementById("status").textContent = "ready";
</script>
</body></html>`;

// Tiny reverse proxy on :8951 so the harness page & /api/incidents/* share one origin
const proxySrv = Bun.serve({
  hostname: "127.0.0.1", port: 8951,
  async fetch(req) {
    const u = new URL(req.url);
    if (u.pathname === "/") return new Response(harnessHTML, { headers: { "Content-Type": "text/html; charset=utf-8" } });
    if (u.pathname === "/es-sync-worker.js") return new Response(syncWorkerJS, { headers: { "Content-Type": "text/javascript; charset=utf-8" } });
    if (u.pathname.startsWith("/api/")) {
      return fetch(`http://127.0.0.1:8950${u.pathname}`, {
        method: req.method,
        headers: req.headers,
        body: req.method === "POST" ? await req.arrayBuffer() : undefined,
      });
    }
    return new Response(null, { status: 204 });
  },
});

try {
  await waitForURL("http://127.0.0.1:8950/health");

  // Part A: Real Chrome Offline Mode -> 10 offline edits -> IndexedDB persistence -> Peer B concurrent edit -> Reconnect & Reconcile!
  const offlineResult = await withChromePage(8955, async ({ send, errors }) => {
    await send("Page.navigate", { url: "http://127.0.0.1:8951/" });
    await new Promise((r) => setTimeout(r, 400));

    // Go OFFLINE in Chrome!
    await send("Network.emulateNetworkConditions", { offline: true, latency: 0, downloadThroughput: 0, uploadThroughput: 0 });
    const queued = await send("Runtime.evaluate", {
      awaitPromise: true, returnByValue: true,
      expression: `(async () => {
        const t0 = performance.now();
        for (let i = 0; i < 10; i++) {
          const hlc = (1700000200000 + i).toString(16).padStart(16, "0") + ":00000000:offline-tab";
          await window.__offlineBench.enqueue({
            mutationID: "off-" + i, recordID: "INC-401", field: "offline_" + i, value: "saved-" + i, clientHLC: hlc
          });
        }
        const items = await window.__offlineBench.readAll();
        return { queuedCount: items.length, localQueueMs: Number((performance.now() - t0).toFixed(2)) };
      })()`,
    });

    // While Tab A is offline, Peer B writes 5 disjoint fields directly to the server!
    await Promise.all(Array.from({ length: 5 }, (_, j) => {
      const hlc = (1700000200050 + j).toString(16).padStart(16, "0") + ":00000000:online-peer";
      return fetch("http://127.0.0.1:8950/api/incidents/edit", {
        method: "POST", headers: { "Content-Type": "application/json", "X-Role": "oncall" },
        body: JSON.stringify({ mutationID: "peer-" + j, recordID: "INC-401", field: "peer_" + j, value: "live-" + j, clientHLC: hlc }),
      });
    }));

    // Come back ONLINE in Chrome and flush IndexedDB queue!
    await send("Network.emulateNetworkConditions", { offline: false, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
    const flushed = await send("Runtime.evaluate", {
      awaitPromise: true, returnByValue: true,
      expression: `window.__offlineBench.flushToServer()`,
    });

    const serverState = await (await fetch("http://127.0.0.1:8950/api/incidents")).json();
    return {
      errors,
      ...queued.result.value,
      ...flushed.result.value,
      totalMergedFieldsOnServer: Object.keys(serverState).length,
      expectedMergedFields: 15,
    };
  });

  // Part B: Slow-Consumer Backpressure Test
  // 20 stalled/slow clients reading 1 chunk every 120ms while 100 healthy clients stream concurrently!
  const rssBefore = rssMBForPid(pulseProc.pid);
  const slowConsumers = Array.from({ length: 20 }, async () => {
    const res = await fetch("http://127.0.0.1:8950/");
    const reader = res.body.getReader();
    let bytes = 0;
    while (true) {
      await new Promise((r) => setTimeout(r, 120));
      const { done, value } = await reader.read();
      if (done) break;
      bytes += value.byteLength;
    }
    return bytes;
  });

  // Wait 100ms so slow consumers are actively holding streams open, then fire 100 healthy streams!
  await new Promise((r) => setTimeout(r, 100));
  const healthyTtfbs = [];
  let healthyOk = 0;
  const hStart = performance.now();
  await Promise.all(Array.from({ length: 100 }, async () => {
    const t0 = performance.now();
    const res = await fetch("http://127.0.0.1:8950/");
    const reader = res.body.getReader();
    let gotFirst = false;
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!gotFirst && value && value.byteLength > 0) { healthyTtfbs.push(performance.now() - t0); gotFirst = true; }
    }
    if (res.ok) healthyOk++;
  }));
  const healthyWallMs = Number((performance.now() - hStart).toFixed(1));
  const slowBytes = await Promise.all(slowConsumers);
  const rssAfter = rssMBForPid(pulseProc.pid);
  healthyTtfbs.sort((a, b) => a - b);

  console.log(JSON.stringify({
    suite: "05-offline-sync-soak",
    offlineMultiTabMerge: offlineResult,
    slowConsumerBackpressure: {
      slowClientsCompleted: slowBytes.filter((b) => b > 1000).length,
      healthyClientsOk: healthyOk,
      healthyTtfbP50Ms: Number(healthyTtfbs[Math.floor(healthyTtfbs.length * 0.5)].toFixed(1)),
      healthyTtfbP99Ms: Number(healthyTtfbs[Math.floor(healthyTtfbs.length * 0.99)].toFixed(1)),
      healthyWallMs,
      rssBeforeMB: rssBefore,
      rssAfterMB: rssAfter,
    },
  }, null, 2));
} finally {
  pulseProc.kill(); proxySrv.stop();
}
