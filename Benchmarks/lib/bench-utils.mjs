import { spawn, execSync } from "node:child_process";
import { mkdtempSync, rmSync, statSync, readdirSync, existsSync } from "node:fs";
import { gzipSync } from "node:zlib";
import { tmpdir } from "node:os";
import { join } from "node:path";

export function findChromeBinary() {
  const candidates = [
    process.env.CHROME_BIN,
    "/Applications/Google Chrome Canary.app/Contents/MacOS/Google Chrome Canary",
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
  ].filter(Boolean);
  for (const p of candidates) {
    if (existsSync(p)) return p;
  }
  throw new Error("No Chrome/Chromium binary found (set CHROME_BIN)");
}

export function median(arr) {
  const s = [...arr].sort((a, b) => a - b);
  return s[Math.floor(s.length / 2)];
}

export function dirStats(dir) {
  if (!existsSync(dir)) return { mb: 0, files: 0 };
  let bytes = 0, files = 0;
  function walk(d) {
    for (const ent of readdirSync(d, { withFileTypes: true })) {
      const p = join(d, ent.name);
      if (ent.isDirectory()) walk(p);
      else if (ent.isFile()) { bytes += statSync(p).size; files++; }
    }
  }
  walk(dir);
  return { mb: Number((bytes / 1048576).toFixed(1)), files };
}

export function gzipSize(bufOrStr) {
  const buf = typeof bufOrStr === "string" ? Buffer.from(bufOrStr, "utf8") : Buffer.from(bufOrStr);
  return gzipSync(buf).byteLength;
}

export function rssMBForPid(pid) {
  try {
    return Number((Number(execSync(`ps -o rss= -p ${pid}`).toString().trim()) / 1024).toFixed(1));
  } catch { return 0; }
}

export async function waitForURL(url, timeoutMs = 15000) {
  const start = performance.now();
  while (performance.now() - start < timeoutMs) {
    try {
      const r = await fetch(url);
      if (r.ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 60));
  }
  throw new Error(`Timed out waiting for ${url}`);
}

export async function benchHTTP(url, total = 1000, concurrency = 16) {
  for (let i = 0; i < 50; i++) await (await fetch(url)).arrayBuffer();
  const lats = [];
  let issued = 0;
  const t0 = performance.now();
  await Promise.all(Array.from({ length: concurrency }, async () => {
    while (true) {
      const idx = issued++;
      if (idx >= total) break;
      const s = performance.now();
      const res = await fetch(url);
      await res.arrayBuffer();
      lats.push(performance.now() - s);
    }
  }));
  const sec = (performance.now() - t0) / 1000;
  lats.sort((a, b) => a - b);
  return {
    rps: Math.round(total / sec),
    p50Ms: Number(lats[Math.floor(lats.length * 0.5)].toFixed(2)),
    p95Ms: Number(lats[Math.floor(lats.length * 0.95)].toFixed(2)),
    p99Ms: Number(lats[Math.floor(lats.length * 0.99)].toFixed(2)),
  };
}

export async function withChromePage(debugPort, fn) {
  const prof = mkdtempSync(join(tmpdir(), "amp-bench-ch-"));
  const ch = spawn(findChromeBinary(), [
    "--headless=new", "--disable-gpu", "--window-size=1360,920", "--no-first-run",
    `--remote-debugging-port=${debugPort}`, `--user-data-dir=${prof}`, "about:blank",
  ], { stdio: "ignore" });
  try {
    await waitForURL(`http://127.0.0.1:${debugPort}/json/list`);
    const targets = await (await fetch(`http://127.0.0.1:${debugPort}/json/list`)).json();
    const ws = new WebSocket(targets[0].webSocketDebuggerUrl);
    await new Promise((r) => ws.addEventListener("open", r, { once: true }));
    let id = 1;
    const pending = new Map();
    const errors = [];
    ws.addEventListener("message", (ev) => {
      const m = JSON.parse(String(ev.data));
      if (m.id && pending.has(m.id)) { pending.get(m.id)(m.result); pending.delete(m.id); }
      else if (m.method === "Runtime.exceptionThrown") errors.push(m.params?.exceptionDetails?.text || "exception");
      else if (m.method === "Log.entryAdded" && m.params?.entry?.level === "error") errors.push(m.params.entry.text);
    });
    const send = (method, params = {}) => new Promise((res) => {
      const i = id++; pending.set(i, res); ws.send(JSON.stringify({ id: i, method, params }));
    });
    await send("Page.enable");
    await send("Runtime.enable");
    await send("Log.enable");
    await send("Network.enable");
    try {
      return await fn({ send, errors });
    } finally {
      ws.close();
    }
  } finally {
    ch.kill();
    rmSync(prof, { recursive: true, force: true });
  }
}

export function runSync(cmd, args, cwd) {
  execSync([cmd, ...args].join(" "), { cwd, stdio: "inherit" });
}
