import { Database } from "bun:sqlite";

const dbPath = process.env.SQLITE_PATH || "/tmp/bun-diverse-bench.sqlite";
const db = new Database(dbPath);
db.exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA temp_store=MEMORY;");
db.exec(`
  CREATE TABLE IF NOT EXISTS items (id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, title TEXT NOT NULL, category TEXT NOT NULL, score INTEGER NOT NULL);
  CREATE INDEX IF NOT EXISTS idx_items_cat_score ON items(category, score DESC);
`);
const count = db.query("SELECT COUNT(*) as c FROM items").get().c;
if (count === 0) {
  const cats = ["compute", "storage", "network", "security", "observability"];
  const ins = db.prepare("INSERT INTO items(code, title, category, score) VALUES(?, ?, ?, ?)");
  const tx = db.transaction(() => {
    for (let i = 1; i <= 10000; i++) {
      ins.run(`ITM-${i}`, `Cluster workload record #${i}`, cats[i % cats.length], (i * 7919) % 10000);
    }
  });
  tx();
}
const selectStmt = db.prepare("SELECT id, code, title, category, score FROM items WHERE category = ? ORDER BY score DESC LIMIT 20");
const insertStmt = db.prepare("INSERT INTO items(code, title, category, score) VALUES(?, ?, ?, ?)");
const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

const port = Number(process.env.PORT || 8981);
const server = Bun.serve({
  hostname: "127.0.0.1",
  port,
  async fetch(req, srv) {
    const u = new URL(req.url);
    if (u.pathname === "/health") return new Response("ok");
    if (u.pathname === "/ws/collab") {
      if (srv.upgrade(req)) return undefined;
      return new Response("Upgrade failed", { status: 400 });
    }
    if (u.pathname === "/user") {
      const uid = u.searchParams.get("id") || "u-0";
      const plan = u.searchParams.get("plan") || "pro";
      let hash = 0;
      for (let i = 0; i < uid.length; i++) hash = ((hash * 31) + uid.charCodeAt(i)) | 0;
      const balance = `${Math.abs(hash % 9000) + 100}.${String(Math.abs(hash % 100)).padStart(2, "0")}`;
      const unread = String(Math.abs(hash % 17));
      return new Response(
        `<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Personalized · Bun</title></head><body><main><div><h1>Welcome back, ${esc(uid)}</h1><p>Plan: <span>${esc(plan)}</span> · Balance: $<strong>${balance}</strong> · Unread: ${unread}</p></div></main><script type="application/json" id="__es_state">${JSON.stringify({ entities: {}, roots: { uid, plan, balance } })}</script></body></html>`,
        { headers: { "Content-Type": "text/html; charset=utf-8" } }
      );
    }
    if (u.pathname === "/db/items" && req.method === "GET") {
      const cat = u.searchParams.get("cat") || "compute";
      return Response.json(selectStmt.all(cat));
    }
    if (u.pathname === "/db/items" && req.method === "POST") {
      const p = await req.json();
      const info = insertStmt.run(p.code, p.title, p.category, p.score);
      return Response.json({ id: Number(info.lastInsertRowid) });
    }
    if (u.pathname === "/api/collab/broadcast" && req.method === "POST") {
      const msg = await req.text();
      srv.publish("board", msg);
      return new Response("ok");
    }
    if (u.pathname === "/api/upload" && req.method === "POST") {
      const hasher = new Bun.CryptoHasher("sha256");
      let bytes = 0;
      for await (const chunk of req.body) {
        bytes += chunk.byteLength;
        hasher.update(chunk);
      }
      return Response.json({ bytes, sha256: hasher.digest("hex") });
    }
    return new Response("Not Found", { status: 404 });
  },
  websocket: {
    open(ws) { ws.subscribe("board"); },
    message() {},
  },
});
console.log(`DIVERSE_BUN_READY http://127.0.0.1:${server.port}/`);
