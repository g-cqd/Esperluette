import { Hono } from "hono";
import { stream } from "hono/streaming";

const app = new Hono();
const tasks = [
  { id: "T-101", title: "Verify CSP and Trusted Types headers", status: "DONE" },
  { id: "T-102", title: "Stream async status summary without blocking TTFB", status: "OPEN" },
  { id: "T-103", title: "Update task rows with keyed LiveList instead of innerHTML", status: "OPEN" },
];
const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

app.get("/health", (c) => c.text("ok"));
app.get("/", (c) => {
  const open = tasks.filter((t) => t.status === "OPEN").length;
  const rows = tasks.map((t) => `<div class="row"><span>${esc(t.id)}</span><span>${esc(t.title)}</span><span>${esc(t.status)}</span></div>`).join("");
  return c.html(`<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Hono Bun</title></head><body><main><h1>Task Board</h1><div>${open} open / ${tasks.length - open} done</div><section>${rows}</section></main><script id="__state" type="application/json">${JSON.stringify(tasks)}</script></body></html>`);
});

const delay = (ms, label) => new Promise((r) => setTimeout(() => r(`<template data-slot="${label}"><p>Resolved ${label} in ${ms}ms</p></template>`), ms));
app.get("/stream", (c) => {
  c.header("Content-Type", "text/html; charset=utf-8");
  return stream(c, async (s) => {
    await s.write("<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>Hono Stream</title></head><body><h1>Pulse</h1>");
    const slots = [delay(25, "kpi"), delay(90, "latency"), delay(180, "incidents"), delay(320, "audit"), delay(480, "forecast")];
    await Promise.all(slots.map(async (p) => { await s.write(await p); }));
    await s.write("</body></html>");
  });
});

const port = Number(process.env.PORT || 8961);
Bun.serve({ hostname: "127.0.0.1", port, fetch: app.fetch });
console.log(`HONO_BUN_READY http://127.0.0.1:${port}/`);
