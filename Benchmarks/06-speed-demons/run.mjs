import { spawn, execSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { benchHTTP, gzipSize, median, rssMBForPid, waitForURL, withChromePage, runSync } from "../lib/bench-utils.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(HERE, "../..");
const SOLID_DIR = join(HERE, "solid-vite");
const SVELTE_DIR = join(HERE, "svelte5-vite");
const PREACT_DIR = join(HERE, "preact-vite");
const HONO_DIR = join(HERE, "hono-bun");
const FASTIFY_DIR = join(HERE, "fastify-node");
const GO_DIR = join(HERE, "go-http");
const AMP_BOARD_DIR = join(REPO, "Examples/06-ampersand-live-board");
const AMP_PULSE_DIR = join(REPO, "Benchmarks/03-async-streaming/ampersand-swift");

for (const d of [SOLID_DIR, SVELTE_DIR, PREACT_DIR]) {
  if (!existsSync(join(d, "dist"))) {
    runSync("bun", ["install", "--silent"], d);
    runSync("bun", ["run", "build"], d);
  }
}
for (const d of [HONO_DIR, FASTIFY_DIR]) {
  if (!existsSync(join(d, "node_modules"))) {
    runSync("bun", ["install", "--silent"], d);
  }
}

runSync("go", ["build", "-o", "go-server", "main.go"], GO_DIR);
runSync("swift", ["build", "-c", "release", "--product", "App"], AMP_BOARD_DIR);
runSync("swift", ["build", "-c", "release", "--product", "PulseApp"], AMP_PULSE_DIR);
const ampBoardBin = join(execSync("swift build -c release --show-bin-path", { cwd: AMP_BOARD_DIR }).toString().trim(), "App");
const ampPulseBin = join(execSync("swift build -c release --show-bin-path", { cwd: AMP_PULSE_DIR }).toString().trim(), "PulseApp");

function jsBundleSize(distAssetsDir) {
  let rawB = 0, gzipB = 0;
  for (const f of readdirSync(distAssetsDir)) {
    if (f.endsWith(".js")) {
      const b = readFileSync(join(distAssetsDir, f));
      rawB += b.byteLength; gzipB += gzipSize(b);
    }
  }
  return { rawB, gzipB };
}

function serveDist(dir, port) {
  return Bun.serve({
    hostname: "127.0.0.1", port,
    fetch(req) {
      const p = new URL(req.url).pathname;
      if (p === "/favicon.ico") return new Response(null, { status: 204 });
      return new Response(Bun.file(join(dir, "dist", p === "/" ? "index.html" : p.replace(/^\/+/, ""))));
    },
  });
}

const solidSrv = serveDist(SOLID_DIR, 8964);
const svelteSrv = serveDist(SVELTE_DIR, 8965);
const preactSrv = serveDist(PREACT_DIR, 8966);
const ampBoardProc = spawn(ampBoardBin, [], { env: { ...process.env, PORT: "8960" }, stdio: "ignore" });
const honoProc = spawn("bun", [join(HONO_DIR, "server.mjs")], { env: { ...process.env, PORT: "8961" }, stdio: "ignore" });
const fastifyProc = spawn("node", [join(FASTIFY_DIR, "server.mjs")], { env: { ...process.env, PORT: "8962" }, stdio: "ignore" });
const goProc = spawn(join(GO_DIR, "go-server"), [], { env: { ...process.env, PORT: "8963" }, stdio: "ignore" });
const ampPulseProc = spawn(ampPulseBin, [], { env: { ...process.env, PORT: "8967" }, stdio: "ignore" });

async function bench200Streams(name, url) {
  await Promise.all(Array.from({ length: 6 }, () => fetch(url).then((r) => r.text())));
  const ttfbs = [], totals = [];
  let ok = 0;
  const w0 = performance.now();
  await Promise.all(Array.from({ length: 200 }, async () => {
    const t0 = performance.now();
    const res = await fetch(url);
    const reader = res.body.getReader();
    let gotFirst = false;
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!gotFirst && value && value.byteLength > 0) { ttfbs.push(performance.now() - t0); gotFirst = true; }
    }
    totals.push(performance.now() - t0);
    if (res.ok) ok++;
  }));
  ttfbs.sort((a, b) => a - b); totals.sort((a, b) => a - b);
  const p = (a, q) => Number((a[Math.min(a.length - 1, Math.floor(a.length * q))] || 0).toFixed(1));
  return { name, ok, wallMs: Number((performance.now() - w0).toFixed(1)), ttfbP50Ms: p(ttfbs, 0.5), ttfbP99Ms: p(ttfbs, 0.99), completeP99Ms: p(totals, 0.99) };
}

try {
  await Promise.all([
    waitForURL("http://127.0.0.1:8960/"),
    waitForURL("http://127.0.0.1:8961/health"),
    waitForURL("http://127.0.0.1:8962/health"),
    waitForURL("http://127.0.0.1:8963/health"),
    waitForURL("http://127.0.0.1:8967/health"),
  ]);

  // 1. Server SSR Showdown (1,000 req, c=16, median of 3 runs)
  const runHTTP3 = async (url) => {
    const r = [await benchHTTP(url, 1000, 16), await benchHTTP(url, 1000, 16), await benchHTTP(url, 1000, 16)];
    return { rps: median(r.map((x) => x.rps)), p50Ms: median(r.map((x) => x.p50Ms)), p99Ms: median(r.map((x) => x.p99Ms)) };
  };

  const ssrShowdown = {
    ampersandSwift: { ...(await runHTTP3("http://127.0.0.1:8960/")), rssMB: rssMBForPid(ampBoardProc.pid) },
    goNetHTTP: { ...(await runHTTP3("http://127.0.0.1:8963/")), rssMB: rssMBForPid(goProc.pid) },
    honoBun: { ...(await runHTTP3("http://127.0.0.1:8961/")), rssMB: rssMBForPid(honoProc.pid) },
    fastifyNode: { ...(await runHTTP3("http://127.0.0.1:8962/")), rssMB: rssMBForPid(fastifyProc.pid) },
  };

  // 2. 200 Concurrent Async Streaming Showdown (5 staggered slots: 25–480 ms)
  const streamShowdown = [
    await bench200Streams("Ampersand Streaming (Swift)", "http://127.0.0.1:8967/"),
    await bench200Streams("Go net/http Flusher (Goroutines)", "http://127.0.0.1:8963/stream"),
    await bench200Streams("Hono stream() on Bun 1.4", "http://127.0.0.1:8961/stream"),
    await bench200Streams("Fastify 5 on Node 26", "http://127.0.0.1:8962/stream"),
  ];

  // 3. Client 200-Row Keyed Mount & Reverse Showdown (Ampersand vs SolidJS 1.9 vs Svelte 5 vs Preact 10)
  const benchClient = (url, port, mode) => withChromePage(port, async ({ send, errors }) => {
    await send("Page.navigate", { url });
    await new Promise((r) => setTimeout(r, 600));
    const expr = `(async () => {
      const host = document.getElementById("task-list");
      const setFn = ${mode === "ampersand" ? '(arr) => window.__ampBoard.set("tasksList", arr)' : "(arr) => window.__benchSetTasksSync(arr)"};
      const flush = ${mode === "preact" ? "() => new Promise(r => queueMicrotask(() => queueMicrotask(r)))" : "() => Promise.resolve()"};
      const rows = Array.from({ length: 200 }, (_, i) => ({ id: "T-" + i, title: "Task item " + i, status: i % 2 ? "DONE" : "OPEN" }));
      const rev = [...rows].reverse().map(x => ({ ...x, status: x.status === "OPEN" ? "DONE" : "OPEN" }));
      // Warmup
      setFn(rows); await flush(); void host.offsetHeight;
      setFn([]); await flush(); void host.offsetHeight;
      const mounts = [], revs = [];
      for (let k = 0; k < 5; k++) {
        setFn([]); await flush(); void host.offsetHeight;
        const t0 = performance.now(); setFn(rows); await flush(); void host.offsetHeight; mounts.push(performance.now() - t0);
        const t1 = performance.now(); setFn(rev); await flush(); void host.offsetHeight; revs.push(performance.now() - t1);
      }
      const med = a => Number([...a].sort((x, y) => x - y)[2].toFixed(2));
      return {
        domRows: host.children.length,
        mount200Ms: med(mounts),
        reverse200Ms: med(revs),
        heapMB: Number((performance.memory.usedJSHeapSize / 1048576).toFixed(2)),
      };
    })()`;
    const r = await send("Runtime.evaluate", { awaitPromise: true, returnByValue: true, expression: expr });
    return { errors, ...r.result.value };
  });

  const aRaw = Buffer.from(await (await fetch("http://127.0.0.1:8960/assets/js/board-app.js")).arrayBuffer());
  const usesSharedKernel = aRaw.toString("utf8").includes("es-kernel.js");
  const kRaw = usesSharedKernel ? Buffer.from(await (await fetch("http://127.0.0.1:8960/assets/js/es-kernel.js")).arrayBuffer()) : Buffer.alloc(0);

  const clientShowdown = {
    ampersand: { js: { rawB: kRaw.byteLength + aRaw.byteLength, gzipB: (usesSharedKernel ? gzipSize(kRaw) : 0) + gzipSize(aRaw), singleFile: !usesSharedKernel }, ...(await benchClient("http://127.0.0.1:8960/", 8971, "ampersand")) },
    solidJS: { js: jsBundleSize(join(SOLID_DIR, "dist/assets")), ...(await benchClient("http://127.0.0.1:8964/", 8972, "solid")) },
    svelte5: { js: jsBundleSize(join(SVELTE_DIR, "dist/assets")), ...(await benchClient("http://127.0.0.1:8965/", 8973, "svelte")) },
    preact10: { js: jsBundleSize(join(PREACT_DIR, "dist/assets")), ...(await benchClient("http://127.0.0.1:8966/", 8974, "preact")) },
  };

  console.log(JSON.stringify({
    suite: "06-speed-demons",
    ssrShowdown,
    streamShowdown,
    clientShowdown,
  }, null, 2));
} finally {
  ampBoardProc.kill(); honoProc.kill(); fastifyProc.kill(); goProc.kill(); ampPulseProc.kill();
  solidSrv.stop(); svelteSrv.stop(); preactSrv.stop();
}
