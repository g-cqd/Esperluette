import { spawn, execSync } from "node:child_process";
import { rmSync } from "node:fs";
import { createHash } from "node:crypto";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { rssMBForPid, waitForURL, withChromePage, runSync } from "../lib/bench-utils.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const AMP_DIR = join(HERE, "ampersand-swift");
const BUN_DIR = join(HERE, "bun-baseline");
const NODE_DIR = join(HERE, "node-baseline");
const GO_DIR = join(HERE, "go-baseline");

const dbAmp = "/tmp/bench07-amp.sqlite";
const dbBun = "/tmp/bench07-bun.sqlite";
const dbNode = "/tmp/bench07-node.sqlite";
for (const p of [dbAmp, dbBun, dbNode]) {
  for (const s of ["", "-wal", "-shm"]) rmSync(p + s, { force: true });
}

runSync("go", ["build", "-o", "go-server", "main.go"], GO_DIR);
runSync("swift", ["build", "-c", "release", "--product", "DiverseApp"], AMP_DIR);
const ampBin = join(execSync("swift build -c release --show-bin-path", { cwd: AMP_DIR }).toString().trim(), "DiverseApp");

const ampProc = spawn(ampBin, [], { env: { ...process.env, PORT: "8980", SQLITE_PATH: dbAmp }, stdio: "ignore" });
const bunProc = spawn("bun", [join(BUN_DIR, "server.mjs")], { env: { ...process.env, PORT: "8981", SQLITE_PATH: dbBun }, stdio: "ignore" });
const nodeProc = spawn("node", [join(NODE_DIR, "server.mjs")], { env: { ...process.env, PORT: "8982", SQLITE_PATH: dbNode }, stdio: "ignore" });
const goProc = spawn(join(GO_DIR, "go-server"), [], { env: { ...process.env, PORT: "8983" }, stdio: "ignore" });

async function benchPersonalized(baseURL, total = 2000, concurrency = 16) {
  for (let i = 0; i < 60; i++) await (await fetch(`${baseURL}/user?id=warm-${i}&plan=pro`)).arrayBuffer();
  const lats = []; let issued = 0;
  const t0 = performance.now();
  await Promise.all(Array.from({ length: concurrency }, async () => {
    while (true) {
      const idx = issued++; if (idx >= total) break;
      const s = performance.now();
      const res = await fetch(`${baseURL}/user?id=user-${idx}&plan=${idx % 2 ? "enterprise" : "pro"}`);
      await res.arrayBuffer();
      lats.push(performance.now() - s);
    }
  }));
  const sec = (performance.now() - t0) / 1000;
  lats.sort((a, b) => a - b);
  return {
    rps: Math.round(total / sec),
    p50Ms: Number(lats[Math.floor(lats.length * 0.5)].toFixed(2)),
    p99Ms: Number(lats[Math.floor(lats.length * 0.99)].toFixed(2)),
  };
}

async function benchSQLiteMixed(baseURL, total = 1000, concurrency = 16) {
  const cats = ["compute", "storage", "network", "security", "observability"];
  for (let i = 0; i < 30; i++) await (await fetch(`${baseURL}/db/items?cat=compute`)).arrayBuffer();
  const lats = []; let issued = 0, reads = 0, writes = 0;
  const t0 = performance.now();
  await Promise.all(Array.from({ length: concurrency }, async () => {
    while (true) {
      const idx = issued++; if (idx >= total) break;
      const s = performance.now();
      if (idx % 5 === 0) {
        writes++;
        await (await fetch(`${baseURL}/db/items`, {
          method: "POST", headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ code: `W-${idx}`, title: `Live write #${idx}`, category: cats[idx % 5], score: 9500 + (idx % 500) }),
        })).arrayBuffer();
      } else {
        reads++;
        await (await fetch(`${baseURL}/db/items?cat=${cats[idx % 5]}`)).arrayBuffer();
      }
      lats.push(performance.now() - s);
    }
  }));
  const sec = (performance.now() - t0) / 1000;
  lats.sort((a, b) => a - b);
  return {
    rps: Math.round(total / sec),
    reads, writes,
    p50Ms: Number(lats[Math.floor(lats.length * 0.5)].toFixed(2)),
    p99Ms: Number(lats[Math.floor(lats.length * 0.99)].toFixed(2)),
  };
}

async function benchWSFanOut(wsURL, broadcastURL, clientsCount = 100, messages = 100) {
  const expected = clientsCount * messages;
  const sockets = [];
  let received = 0;
  let resolveDone;
  const donePromise = new Promise((r) => { resolveDone = r; });
  const deliveryLats = [];

  await Promise.all(Array.from({ length: clientsCount }, () => new Promise((res, rej) => {
    const ws = new WebSocket(wsURL);
    ws.addEventListener("open", () => { sockets.push(ws); res(); }, { once: true });
    ws.addEventListener("error", rej, { once: true });
    ws.addEventListener("message", (ev) => {
      const ts = Number(String(ev.data).split(":")[0]);
      if (ts > 0) deliveryLats.push(Date.now() - ts);
      received++;
      if (received >= expected) resolveDone();
    });
  })));

  const t0 = performance.now();
  for (let i = 0; i < messages; i++) {
    await fetch(broadcastURL, { method: "POST", body: `${Date.now()}:card-move-${i}` });
  }
  await Promise.race([donePromise, new Promise((r) => setTimeout(r, 5000))]);
  const wallMs = Number((performance.now() - t0).toFixed(1));
  for (const ws of sockets) ws.close();
  deliveryLats.sort((a, b) => a - b);
  const p99 = deliveryLats.length ? deliveryLats[Math.floor(deliveryLats.length * 0.99)] : -1;
  return { clientsCount, messages, delivered: received, expected, wallMs, deliveryP99Ms: p99 };
}

async function benchStreamingUpload(url, payload, expectedHash, pid) {
  const rssBefore = rssMBForPid(pid);
  const t0 = performance.now();
  const res = await fetch(url, { method: "POST", body: payload });
  const json = await res.json();
  const ms = Number((performance.now() - t0).toFixed(1));
  const rssAfter = rssMBForPid(pid);
  const mbPerSec = Number(((payload.byteLength / 1048576) / (ms / 1000)).toFixed(1));
  return { bytes: json.bytes, sha256Match: json.sha256 === expectedHash, ms, mbPerSec, rssBeforeMB: rssBefore, rssAfterMB: rssAfter };
}

try {
  await Promise.all([
    waitForURL("http://127.0.0.1:8980/health"),
    waitForURL("http://127.0.0.1:8981/health"),
    waitForURL("http://127.0.0.1:8982/health"),
    waitForURL("http://127.0.0.1:8983/health"),
  ]);

  // Scenario A: Un-cached Personalized Per-User SSR (2,000 unique users!)
  const scenarioA_personalizedSSR = {
    ampersandShell: { ...(await benchPersonalized("http://127.0.0.1:8980")), rssMB: rssMBForPid(ampProc.pid) },
    goHTMLTemplate: { ...(await benchPersonalized("http://127.0.0.1:8983")), rssMB: rssMBForPid(goProc.pid) },
    bunNative: { ...(await benchPersonalized("http://127.0.0.1:8981")), rssMB: rssMBForPid(bunProc.pid) },
    nodeHTTP: { ...(await benchPersonalized("http://127.0.0.1:8982")), rssMB: rssMBForPid(nodeProc.pid) },
  };

  // Scenario B: Real Disk-Backed SQLite WAL Mixed 80% Read / 20% Write (10,000 rows)
  const scenarioB_sqliteWAL = {
    ampersandSQLite: { ...(await benchSQLiteMixed("http://127.0.0.1:8980")), rssMB: rssMBForPid(ampProc.pid) },
    bunSQLite: { ...(await benchSQLiteMixed("http://127.0.0.1:8981")), rssMB: rssMBForPid(bunProc.pid) },
    nodeSQLite: { ...(await benchSQLiteMixed("http://127.0.0.1:8982")), rssMB: rssMBForPid(nodeProc.pid) },
  };

  // Scenario C: 100-Client WebSocket Fan-Out (100 broadcasts -> 10,000 delivered frames!)
  const scenarioC_wsFanOut = {
    ampersandWSHub: { ...(await benchWSFanOut("ws://127.0.0.1:8980/ws/collab", "http://127.0.0.1:8980/api/collab/broadcast")), rssMB: rssMBForPid(ampProc.pid) },
    bunPubSub: { ...(await benchWSFanOut("ws://127.0.0.1:8981/ws/collab", "http://127.0.0.1:8981/api/collab/broadcast")), rssMB: rssMBForPid(bunProc.pid) },
  };

  // Scenario D: 20 MB Streaming Upload + Incremental SHA-256 Digest
  const payload20MB = Buffer.alloc(20 * 1024 * 1024);
  for (let i = 0; i < payload20MB.length; i += 4096) payload20MB[i] = (i >> 12) & 0xff;
  const expectedSHA = createHash("sha256").update(payload20MB).digest("hex");
  const scenarioD_upload20MB = {
    ampersandStream: await benchStreamingUpload("http://127.0.0.1:8980/api/upload", payload20MB, expectedSHA, ampProc.pid),
    goStream: await benchStreamingUpload("http://127.0.0.1:8983/api/upload", payload20MB, expectedSHA, goProc.pid),
    bunStream: await benchStreamingUpload("http://127.0.0.1:8981/api/upload", payload20MB, expectedSHA, bunProc.pid),
    nodeStream: await benchStreamingUpload("http://127.0.0.1:8982/api/upload", payload20MB, expectedSHA, nodeProc.pid),
  };

  // Scenario E: Zero-Custom-JS Declarative LiveTable E2E in Headless Chrome
  const scenarioE_liveTable = await withChromePage(8985, async ({ send, errors }) => {
    await send("Page.navigate", { url: "http://127.0.0.1:8980/table" });
    await new Promise((r) => setTimeout(r, 700));
    const r = await send("Runtime.evaluate", {
      returnByValue: true,
      expression: `(() => {
        const tbody = document.getElementById("tasks-tbl-tbody");
        const initRows = tbody.children.length;
        const initSummary = document.getElementById("tasks-tbl-summary").textContent;
        const initPage = document.getElementById("tasks-tbl-page").textContent;
        const search = document.getElementById("tasks-tbl-search");
        search.value = "pixel"; search.dispatchEvent(new Event("input"));
        const pixelSummary = document.getElementById("tasks-tbl-summary").textContent;
        document.getElementById("tasks-tbl-reset").click();
        document.querySelector('[data-es-tfacet="tasks-tbl:status:done"]').click();
        const doneSummary = document.getElementById("tasks-tbl-summary").textContent;
        document.getElementById("tasks-tbl-chk-all").click();
        const selectedSummary = document.getElementById("tasks-tbl-summary").textContent;
        document.getElementById("tasks-tbl-pg-next").click();
        const page2Text = document.getElementById("tasks-tbl-page").textContent;
        return { initRows, initSummary, initPage, pixelSummary, doneSummary, selectedSummary, page2Text };
      })()`,
    });
    return { errors, ...r.result.value };
  });

  console.log(JSON.stringify({
    suite: "07-diverse-workloads",
    scenarioA_personalizedSSR,
    scenarioB_sqliteWAL,
    scenarioC_wsFanOut,
    scenarioD_upload20MB,
    scenarioE_liveTable,
  }, null, 2));
} finally {
  ampProc.kill(); bunProc.kill(); nodeProc.kill(); goProc.kill();
  for (const p of [dbAmp, dbBun, dbNode]) {
    for (const s of ["", "-wal", "-shm"]) rmSync(p + s, { force: true });
  }
}
