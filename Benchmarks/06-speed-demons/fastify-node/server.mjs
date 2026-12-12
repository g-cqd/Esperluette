import Fastify from "fastify";

const app = Fastify({ logger: false });
const tasks = [
  { id: "T-101", title: "Verify CSP and Trusted Types headers", status: "DONE" },
  { id: "T-102", title: "Stream async status summary without blocking TTFB", status: "OPEN" },
  { id: "T-103", title: "Update task rows with keyed LiveList instead of innerHTML", status: "OPEN" },
];
const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

app.get("/health", async () => "ok");
app.get("/", async (_req, reply) => {
  const open = tasks.filter((t) => t.status === "OPEN").length;
  const rows = tasks.map((t) => `<div class="row"><span>${esc(t.id)}</span><span>${esc(t.title)}</span><span>${esc(t.status)}</span></div>`).join("");
  reply.type("text/html; charset=utf-8");
  return `<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Fastify Node</title></head><body><main><h1>Task Board</h1><div>${open} open / ${tasks.length - open} done</div><section>${rows}</section></main><script id="__state" type="application/json">${JSON.stringify(tasks)}</script></body></html>`;
});

const delay = (ms, label) => new Promise((r) => setTimeout(() => r(`<template data-slot="${label}"><p>Resolved ${label} in ${ms}ms</p></template>`), ms));
app.get("/stream", async (_req, reply) => {
  reply.raw.writeHead(200, { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-cache" });
  reply.raw.write("<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>Fastify Stream</title></head><body><h1>Pulse</h1>");
  const slots = [delay(25, "kpi"), delay(90, "latency"), delay(180, "incidents"), delay(320, "audit"), delay(480, "forecast")];
  await Promise.all(slots.map(async (p) => { reply.raw.write(await p); }));
  reply.raw.end("</body></html>");
  return reply;
});

const port = Number(process.env.PORT || 8962);
await app.listen({ host: "127.0.0.1", port });
console.log(`FASTIFY_NODE_READY http://127.0.0.1:${port}/`);
