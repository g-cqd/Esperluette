import { spawn, execSync } from "node:child_process";
import { existsSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { benchHTTP, dirStats, gzipSize, rssMBForPid, waitForURL, withChromePage, runSync } from "../lib/bench-utils.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const REACT_DIR = join(HERE, "original-react");
const AMP_DIR = join(HERE, "ampersand-swift");

if (!existsSync(join(REACT_DIR, "dist"))) {
  runSync("bun", ["install", "--silent"], REACT_DIR);
  runSync("bun", ["run", "build"], REACT_DIR);
}
runSync("swift", ["build", "-c", "release", "--product", "TasksApp"], AMP_DIR);
const ampBin = join(execSync("swift build -c release --show-bin-path", { cwd: AMP_DIR }).toString().trim(), "TasksApp");

const reactSrv = Bun.serve({
  hostname: "127.0.0.1", port: 8920,
  fetch(req) {
    const p = new URL(req.url).pathname;
    if (p === "/favicon.ico") return new Response(null, { status: 204 });
    return new Response(Bun.file(join(REACT_DIR, "dist", p === "/" ? "index.html" : p.replace(/^\/+/, ""))));
  },
});
const ampProc = spawn(ampBin, [], {
  env: { ...process.env, PORT: "8921", TASKS_JSON: join(HERE, "tasks.json") },
  stdio: "ignore",
});

try {
  await Promise.all([waitForURL("http://127.0.0.1:8920/"), waitForURL("http://127.0.0.1:8921/")]);

  const rHTML = await (await fetch("http://127.0.0.1:8920/")).text();
  const rJS = Buffer.from(await (await fetch("http://127.0.0.1:8920" + /src="([^"]+\.js)"/.exec(rHTML)[1])).arrayBuffer());
  const rCSS = Buffer.from(await (await fetch("http://127.0.0.1:8920" + /href="([^"]+\.css)"/.exec(rHTML)[1])).arrayBuffer());

  const aHTML = await (await fetch("http://127.0.0.1:8921/")).text();
  const aK = Buffer.from(await (await fetch("http://127.0.0.1:8921/assets/js/es-kernel.js")).arrayBuffer());
  const aApp = Buffer.from(await (await fetch("http://127.0.0.1:8921/assets/js/tasks-app.js")).arrayBuffer());
  const aCSS = Buffer.from(await (await fetch("http://127.0.0.1:8921" + /href="([^"]+\.css)"/.exec(aHTML)[1])).arrayBuffer());

  const ampSSR = await benchHTTP("http://127.0.0.1:8921/", 500, 16);
  const ampRSS = rssMBForPid(ampProc.pid);

  const inspect = (url, port) => withChromePage(port, async ({ send, errors }) => {
    await send("Page.navigate", { url });
    await new Promise((r) => setTimeout(r, 800));
    const r = await send("Runtime.evaluate", {
      returnByValue: true,
      expression: `(() => {
        const nav = performance.getEntriesByType("navigation")[0];
        const fcp = performance.getEntriesByType("paint").find(p => p.name === "first-contentful-paint");
        const table = document.querySelector("table");
        const tbody = document.getElementById("tasks-tbody");
        const b = window.__bench;
        const styleSig = {
          tableLayout: getComputedStyle(table).tableLayout,
          thWidths: Array.from(table.querySelectorAll("thead th")).map(th => Math.round(th.getBoundingClientRect().width)),
          lastBorders: Array.from(table.querySelectorAll("tbody tr:last-child td")).map(td => getComputedStyle(td).borderBottomWidth),
        };
        const timeOp = (fn) => { const t0 = performance.now(); fn(); void tbody.offsetHeight; return performance.now() - t0; };
        b.setPageSize(50); void tbody.offsetHeight; b.reset(); void tbody.offsetHeight;
        const sMs = [], fMs = [], p50 = [], sortMs = [];
        for (let i = 0; i < 5; i++) {
          b.reset(); void tbody.offsetHeight; sMs.push(timeOp(() => b.setSearch("pixel")));
          b.reset(); void tbody.offsetHeight; fMs.push(timeOp(() => b.setStatus(["in progress", "todo"])));
          b.reset(); void tbody.offsetHeight; p50.push(timeOp(() => b.setPageSize(50)));
          sortMs.push(timeOp(() => b.sortTitle()));
        }
        b.reset();
        const med = a => Number([...a].sort((x, y) => x - y)[2].toFixed(2));
        return {
          styleSig,
          fcpMs: fcp ? Number(fcp.startTime.toFixed(1)) : 0,
          dclMs: nav ? Number((nav.domContentLoadedEventEnd - nav.startTime).toFixed(1)) : 0,
          heapMB: Number((performance.memory.usedJSHeapSize / 1048576).toFixed(2)),
          searchMs: med(sMs), filterMs: med(fMs), page50Ms: med(p50), sort50Ms: med(sortMs),
        };
      })()`,
    });
    return { errors, ...r.result.value };
  });

  const reactChrome = await inspect("http://127.0.0.1:8920/", 8925);
  const ampChrome = await inspect("http://127.0.0.1:8921/", 8926);

  console.log(JSON.stringify({
    suite: "02-shadcn-tasks",
    visualStyleExactMatch: JSON.stringify(reactChrome.styleSig) === JSON.stringify(ampChrome.styleSig),
    assets: {
      reactJS: { rawB: rJS.byteLength, gzipB: gzipSize(rJS) },
      reactCSS: { rawB: rCSS.byteLength, gzipB: gzipSize(rCSS) },
      ampersandJS: { rawB: aK.byteLength + aApp.byteLength, gzipB: gzipSize(aK) + gzipSize(aApp) },
      ampersandCSS: { rawB: aCSS.byteLength, gzipB: gzipSize(aCSS) },
    },
    ampersandSSR_100tasks: { ...ampSSR, rssMB: ampRSS },
    chrome: { react: reactChrome, ampersand: ampChrome },
    reactNodeModules: dirStats(join(REACT_DIR, "node_modules")),
  }, null, 2));
} finally {
  ampProc.kill(); reactSrv.stop();
}
