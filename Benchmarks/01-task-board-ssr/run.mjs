import { spawn, execSync } from "node:child_process";
import { readdirSync, readFileSync, existsSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { benchHTTP, dirStats, gzipSize, median, rssMBForPid, waitForURL, withChromePage, runSync } from "../lib/bench-utils.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(HERE, "../..");
const AMP_DIR = join(REPO, "Examples/06-ampersand-live-board");
const REACT_DIR = join(HERE, "react-vite");
const QWIK_DIR = join(HERE, "qwik-vite");
const MERN_DIR = join(HERE, "mern-ssr");

if (!existsSync(join(REACT_DIR, "dist"))) {
  runSync("bun", ["install", "--silent"], REACT_DIR);
  runSync("bun", ["run", "build"], REACT_DIR);
}
if (!existsSync(join(QWIK_DIR, "dist"))) {
  runSync("bun", ["install", "--silent"], QWIK_DIR);
  runSync("bun", ["run", "build"], QWIK_DIR);
}
if (!existsSync(join(MERN_DIR, "node_modules"))) {
  runSync("bun", ["install", "--silent"], MERN_DIR);
}

runSync("swift", ["build", "-c", "release", "--product", "App"], AMP_DIR);
const ampBin = join(execSync("swift build -c release --show-bin-path", { cwd: AMP_DIR }).toString().trim(), "App");

const ampProc = spawn(ampBin, [], { env: { ...process.env, PORT: "8900" }, stdio: "ignore" });
const nodeProc = spawn("node", [join(MERN_DIR, "server.mjs")], { env: { ...process.env, PORT: "8901" }, stdio: "ignore" });
const bunProc = spawn("bun", [join(MERN_DIR, "server.mjs")], { env: { ...process.env, PORT: "8902" }, stdio: "ignore" });
const reactSrv = Bun.serve({
  hostname: "127.0.0.1", port: 8903,
  fetch(req) {
    const p = new URL(req.url).pathname;
    if (p === "/favicon.ico") return new Response(null, { status: 204 });
    return new Response(Bun.file(join(REACT_DIR, "dist", p === "/" ? "index.html" : p.replace(/^\/+/, ""))));
  },
});

try {
  await Promise.all([
    waitForURL("http://127.0.0.1:8900/"),
    waitForURL("http://127.0.0.1:8901/"),
    waitForURL("http://127.0.0.1:8902/"),
    waitForURL("http://127.0.0.1:8903/"),
  ]);

  const aRaw = Buffer.from(await (await fetch("http://127.0.0.1:8900/assets/js/board-app.js")).arrayBuffer());
  const usesSharedKernel = aRaw.toString("utf8").includes("es-kernel.js");
  const kRaw = usesSharedKernel ? Buffer.from(await (await fetch("http://127.0.0.1:8900/assets/js/es-kernel.js")).arrayBuffer()) : Buffer.alloc(0);

  let reactRaw = 0, reactGzip = 0;
  for (const f of readdirSync(join(REACT_DIR, "dist/assets"))) {
    if (f.endsWith(".js")) {
      const b = readFileSync(join(REACT_DIR, "dist/assets", f));
      reactRaw += b.byteLength; reactGzip += gzipSize(b);
    }
  }
  let qwikRaw = 0, qwikGzip = 0, qwikLoaderGzip = 0;
  for (const f of readdirSync(join(QWIK_DIR, "dist/assets"))) {
    if (f.endsWith(".js")) {
      const b = readFileSync(join(QWIK_DIR, "dist/assets", f));
      qwikRaw += b.byteLength; qwikGzip += gzipSize(b);
      if (f.startsWith("qwikloader")) qwikLoaderGzip = gzipSize(b);
    }
  }

  const runHTTP3 = async (url) => {
    const runs = [await benchHTTP(url, 1000, 16), await benchHTTP(url, 1000, 16), await benchHTTP(url, 1000, 16)];
    return {
      rps: median(runs.map((r) => r.rps)),
      p50Ms: median(runs.map((r) => r.p50Ms)),
      p95Ms: median(runs.map((r) => r.p95Ms)),
      p99Ms: median(runs.map((r) => r.p99Ms)),
    };
  };

  const ampFast = await runHTTP3("http://127.0.0.1:8900/");
  const ampStream = await runHTTP3("http://127.0.0.1:8900/stream");
  const nodeMern = await runHTTP3("http://127.0.0.1:8901/");
  const bunMern = await runHTTP3("http://127.0.0.1:8902/");

  const rssMB = {
    ampersand: rssMBForPid(ampProc.pid),
    nodeMern: rssMBForPid(nodeProc.pid),
    bunMern: rssMBForPid(bunProc.pid),
  };

  const benchList = (url, port, isReact) => withChromePage(port, async ({ send, errors }) => {
    await send("Page.navigate", { url });
    await new Promise((r) => setTimeout(r, 700));
    const expr = isReact
      ? `(() => {
          const host = document.getElementById("task-list");
          const rows = Array.from({ length: 200 }, (_, i) => ({ id: "T-" + i, title: "Task " + i, status: i % 2 ? "DONE" : "OPEN" }));
          const rev = [...rows].reverse().map(x => ({ ...x, status: x.status === "OPEN" ? "DONE" : "OPEN" }));
          window.__benchSetTasksSync(rows); void host.offsetHeight;
          window.__benchSetTasksSync([]); void host.offsetHeight;
          const t0 = performance.now(); window.__benchSetTasksSync(rows); void host.offsetHeight; const mount200Ms = performance.now() - t0;
          const t1 = performance.now(); window.__benchSetTasksSync(rev); void host.offsetHeight; const reverse200Ms = performance.now() - t1;
          return { heapMB: Number((performance.memory.usedJSHeapSize / 1048576).toFixed(2)), mount200Ms: Number(mount200Ms.toFixed(2)), reverse200Ms: Number(reverse200Ms.toFixed(2)) };
        })()`
      : `(() => {
          const rt = window.__ampBoard; const host = document.getElementById("task-list");
          const rows = Array.from({ length: 200 }, (_, i) => ({ id: "T-" + i, title: "Task " + i, status: i % 2 ? "DONE" : "OPEN" }));
          const rev = [...rows].reverse().map(x => ({ ...x, status: x.status === "OPEN" ? "DONE" : "OPEN" }));
          rt.set("tasksList", rows); void host.offsetHeight;
          rt.set("tasksList", []); void host.offsetHeight;
          const t0 = performance.now(); rt.set("tasksList", rows); void host.offsetHeight; const mount200Ms = performance.now() - t0;
          const t1 = performance.now(); rt.set("tasksList", rev); void host.offsetHeight; const reverse200Ms = performance.now() - t1;
          return { heapMB: Number((performance.memory.usedJSHeapSize / 1048576).toFixed(2)), mount200Ms: Number(mount200Ms.toFixed(2)), reverse200Ms: Number(reverse200Ms.toFixed(2)) };
        })()`;
    const r = await send("Runtime.evaluate", { returnByValue: true, expression: expr });
    return { errors, ...r.result.value };
  });

  const chromeAmp = await benchList("http://127.0.0.1:8900/", 8911, false);
  const chromeReact = await benchList("http://127.0.0.1:8903/", 8912, true);

  console.log(JSON.stringify({
    suite: "01-task-board-ssr",
    jsPayloads: {
      ampersand: { rawB: kRaw.byteLength + aRaw.byteLength, gzipB: (usesSharedKernel ? gzipSize(kRaw) : 0) + gzipSize(aRaw), singleFile: !usesSharedKernel },
      reactVite: { rawB: reactRaw, gzipB: reactGzip },
      qwikVite: { loaderGzipB: qwikLoaderGzip, totalRawB: qwikRaw, totalGzipB: qwikGzip },
    },
    httpSSR: { ampFast, ampStream, nodeMern, bunMern },
    rssMB,
    chrome200RowsSync: { ampersand: chromeAmp, react: chromeReact },
    nodeModules: { react: dirStats(join(REACT_DIR, "node_modules")), qwik: dirStats(join(QWIK_DIR, "node_modules")), mern: dirStats(join(MERN_DIR, "node_modules")) },
  }, null, 2));
} finally {
  ampProc.kill(); nodeProc.kill(); bunProc.kill(); reactSrv.stop();
}
