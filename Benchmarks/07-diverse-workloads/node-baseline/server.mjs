import http from "node:http";
import crypto from "node:crypto";
import { DatabaseSync } from "node:sqlite";

const dbPath = process.env.SQLITE_PATH || "/tmp/node-diverse-bench.sqlite";
const db = new DatabaseSync(dbPath);
db.exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA temp_store=MEMORY;");
db.exec(`
  CREATE TABLE IF NOT EXISTS items (id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, title TEXT NOT NULL, category TEXT NOT NULL, score INTEGER NOT NULL);
  CREATE INDEX IF NOT EXISTS idx_items_cat_score ON items(category, score DESC);
`);
if (db.prepare("SELECT COUNT(*) as c FROM items").get().c === 0) {
  const cats = ["compute", "storage", "network", "security", "observability"];
  const ins = db.prepare("INSERT INTO items(code, title, category, score) VALUES(?, ?, ?, ?)");
  db.exec("BEGIN TRANSACTION");
  for (let i = 1; i <= 10000; i++) {
    ins.run(`ITM-${i}`, `Cluster workload record #${i}`, cats[i % cats.length], (i * 7919) % 10000);
  }
  db.exec("COMMIT");
}
const selectStmt = db.prepare("SELECT id, code, title, category, score FROM items WHERE category = ? ORDER BY score DESC LIMIT 20");
const insertStmt = db.prepare("INSERT INTO items(code, title, category, score) VALUES(?, ?, ?, ?)");
const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

const port = Number(process.env.PORT || 8982);
const server = http.createServer(async (req, res) => {
  const u = new URL(req.url, `http://127.0.0.1:${port}`);
  if (u.pathname === "/health") { res.end("ok"); return; }
  if (u.pathname === "/user") {
    const uid = u.searchParams.get("id") || "u-0";
    const plan = u.searchParams.get("plan") || "pro";
    let hash = 0;
    for (let i = 0; i < uid.length; i++) hash = ((hash * 31) + uid.charCodeAt(i)) | 0;
    const balance = `${Math.abs(hash % 9000) + 100}.${String(Math.abs(hash % 100)).padStart(2, "0")}`;
    const unread = String(Math.abs(hash % 17));
    res.setHeader("Content-Type", "text/html; charset=utf-8");
    res.end(`<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Personalized · Node</title></head><body><main><div><h1>Welcome back, ${esc(uid)}</h1><p>Plan: <span>${esc(plan)}</span> · Balance: $<strong>${balance}</strong> · Unread: ${unread}</p></div></main><script type="application/json" id="__es_state">${JSON.stringify({ entities: {}, roots: { uid, plan, balance } })}</script></body></html>`);
    return;
  }
  if (u.pathname === "/db/items" && req.method === "GET") {
    const cat = u.searchParams.get("cat") || "compute";
    res.setHeader("Content-Type", "application/json");
    res.end(JSON.stringify(selectStmt.all(cat)));
    return;
  }
  if (u.pathname === "/db/items" && req.method === "POST") {
    const chunks = [];
    for await (const c of req) chunks.push(c);
    const p = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    const info = insertStmt.run(p.code, p.title, p.category, p.score);
    res.setHeader("Content-Type", "application/json");
    res.end(JSON.stringify({ id: Number(info.lastInsertRowid) }));
    return;
  }
  if (u.pathname === "/api/upload" && req.method === "POST") {
    const hasher = crypto.createHash("sha256");
    let bytes = 0;
    for await (const chunk of req) {
      bytes += chunk.byteLength;
      hasher.update(chunk);
    }
    res.setHeader("Content-Type", "application/json");
    res.end(JSON.stringify({ bytes, sha256: hasher.digest("hex") }));
    return;
  }
  res.statusCode = 404; res.end("Not Found");
});
server.listen(port, "127.0.0.1", () => console.log(`DIVERSE_NODE_READY http://127.0.0.1:${port}/`));
