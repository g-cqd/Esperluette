import express from "express";
import React, { Suspense, use } from "react";
import { renderToPipeableStream, renderToString } from "react-dom/server";

const app = express();
app.use(express.json());

const delay = (ms, value) => new Promise((r) => setTimeout(() => r(value), ms));

function fetchKPIs() {
  return delay(25, { reqPerSec: "48,920", errorRate: "0.018%", p99Ms: "14.2 ms", activeNodes: "64 / 64", ms: 25 });
}
function fetchLatencyHistogram() {
  return delay(90, {
    ms: 90,
    buckets: [
      { label: "p50", value: "3.1 ms", pct: 22 },
      { label: "p75", value: "6.4 ms", pct: 41 },
      { label: "p90", value: "10.8 ms", pct: 68 },
      { label: "p95", value: "12.9 ms", pct: 81 },
      { label: "p99", value: "14.2 ms", pct: 94 },
    ],
  });
}
function fetchRecentIncidents() {
  return delay(180, {
    ms: 180,
    items: [
      { id: "INC-401", service: "edge-eu-west", severity: "HIGH", status: "INVESTIGATING", note: "TLS handshake spike on POP-3" },
      { id: "INC-402", service: "billing-worker", severity: "MEDIUM", status: "MITIGATED", note: "Queue consumer lag recovered" },
      { id: "INC-403", service: "search-index", severity: "LOW", status: "RESOLVED", note: "Shard rebalance completed" },
    ],
  });
}
function fetchComplianceAudit() {
  return delay(320, {
    ms: 320,
    checks: [
      { name: "Double-Entry Ledger Conservation", result: "PASS", detail: "0 drift across 1.4M entries" },
      { name: "RBAC Capability Boundaries", result: "PASS", detail: "100% routes verified" },
      { name: "Strict CSP + Trusted Types", result: "PASS", detail: "0 unsafe-inline sinks" },
    ],
  });
}
function fetchAnomalyForecast() {
  return delay(480, {
    ms: 480,
    score: "0.042 (Nominal)",
    prediction: "Peak load expected at 18:00 UTC (+18%). Auto-scale headroom: 3.4x.",
    regions: [
      { region: "eu-west-1", load: "34%", status: "HEALTHY" },
      { region: "us-east-1", load: "41%", status: "HEALTHY" },
      { region: "ap-northeast-1", load: "27%", status: "HEALTHY" },
    ],
  });
}

const STYLES = `
:root{--bg:#0b0f14;--surface:#121821;--border:#232e3d;--fg:#edf2f7;--muted:#8a9bb0;--ok:#2ec27e;--warn:#f5a524;--danger:#ef4444;--accent:#4da3ff}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font-family:-apple-system,BlinkMacSystemFont,"Inter",system-ui,sans-serif;font-size:14px;line-height:1.45}
.shell{max-width:1200px;margin:0 auto;padding:24px;display:grid;gap:16px}
.top{display:flex;align-items:center;justify-content:space-between;gap:12px;border-bottom:1px solid var(--border);padding-bottom:14px}
.top h1{margin:0;font-size:20px;font-weight:600;letter-spacing:-0.02em}
.sub{color:var(--muted);font-size:13px;margin-top:2px}
.badge{padding:4px 10px;border-radius:999px;font-size:12px;font-weight:600;background:#1a2636;color:var(--accent);border:1px solid var(--border)}
.grid-kpi{display:grid;grid-template-columns:repeat(4,1fr);gap:12px}
.grid-2{display:grid;grid-template-columns:1fr 1fr;gap:16px}
.card{background:var(--surface);border:1px solid var(--border);border-radius:10px;padding:16px;display:grid;gap:10px}
.card-head{display:flex;align-items:center;justify-content:space-between;font-size:13px;font-weight:600;color:var(--muted);text-transform:uppercase;letter-spacing:.04em}
.lat-pill{font-family:ui-monospace,monospace;font-size:11px;padding:2px 7px;border-radius:999px;background:#182433;color:var(--ok);border:1px solid var(--border)}
.kpi-val{font-size:24px;font-weight:700;font-variant-numeric:tabular-nums}
.kpi-lbl{font-size:12px;color:var(--muted)}
.bar-row{display:grid;grid-template-columns:42px 1fr 68px;align-items:center;gap:10px;font-size:13px}
.bar-track{height:8px;border-radius:999px;background:#1b2431;overflow:hidden}
.bar-fill{height:100%;background:var(--accent);border-radius:999px}
.row{display:flex;align-items:center;justify-content:space-between;gap:10px;padding:8px 0;border-bottom:1px solid var(--border);font-size:13px}
.row:last-child{border-bottom:0}
.pill{padding:2px 8px;border-radius:999px;font-size:11px;font-weight:600;font-family:ui-monospace,monospace}
.pill-ok{background:#0f2e22;color:var(--ok)}
.pill-warn{background:#33250c;color:var(--warn)}
.pill-high{background:#381418;color:var(--danger)}
.skel{color:var(--muted);font-size:13px;padding:14px 0;font-style:italic}
.timeline{display:flex;gap:10px;flex-wrap:wrap;font-family:ui-monospace,monospace;font-size:12px;color:var(--muted)}
.t-chip{padding:4px 8px;border-radius:6px;background:var(--surface);border:1px solid var(--border)}
`;

const e = React.createElement;

function KPICards({ data }) {
  return e("div", { className: "grid-kpi", "data-slot-ready": "kpi" },
    e("div", { className: "card" }, e("div", { className: "kpi-lbl" }, "Throughput"), e("div", { className: "kpi-val" }, data.reqPerSec), e("span", { className: "lat-pill" }, `${data.ms}ms async`)),
    e("div", { className: "card" }, e("div", { className: "kpi-lbl" }, "Error Rate"), e("div", { className: "kpi-val" }, data.errorRate), e("span", { className: "lat-pill" }, "SLA OK")),
    e("div", { className: "card" }, e("div", { className: "kpi-lbl" }, "Global p99"), e("div", { className: "kpi-val" }, data.p99Ms), e("span", { className: "lat-pill" }, "Streaming")),
    e("div", { className: "card" }, e("div", { className: "kpi-lbl" }, "Active Nodes"), e("div", { className: "kpi-val" }, data.activeNodes), e("span", { className: "lat-pill" }, "Healthy"))
  );
}
function AsyncKPIs({ promise }) { return e(KPICards, { data: use(promise) }); }

function LatencyCard({ data }) {
  return e("section", { className: "card", "data-slot-ready": "latency" },
    e("div", { className: "card-head" }, e("span", null, "Latency Percentiles"), e("span", { className: "lat-pill" }, `resolved ${data.ms}ms`)),
    data.buckets.map((b) => e("div", { key: b.label, className: "bar-row" },
      e("span", null, b.label),
      e("div", { className: "bar-track" }, e("div", { className: "bar-fill", style: { width: `${b.pct}%` } })),
      e("span", { style: { textAlign: "right", fontVariantNumeric: "tabular-nums" } }, b.value)
    ))
  );
}
function AsyncLatency({ promise }) { return e(LatencyCard, { data: use(promise) }); }

function IncidentsCard({ data }) {
  return e("section", { className: "card", "data-slot-ready": "incidents" },
    e("div", { className: "card-head" }, e("span", null, "Active Incidents"), e("span", { className: "lat-pill" }, `resolved ${data.ms}ms`)),
    data.items.map((it) => e("div", { key: it.id, className: "row" },
      e("div", null, e("strong", null, `${it.id} · ${it.service}`), e("div", { className: "sub" }, it.note)),
      e("span", { className: `pill ${it.severity === "HIGH" ? "pill-high" : it.severity === "MEDIUM" ? "pill-warn" : "pill-ok"}` }, it.status)
    ))
  );
}
function AsyncIncidents({ promise }) { return e(IncidentsCard, { data: use(promise) }); }

function AuditCard({ data }) {
  return e("section", { className: "card", "data-slot-ready": "audit" },
    e("div", { className: "card-head" }, e("span", null, "Compliance & Clearing Audit"), e("span", { className: "lat-pill" }, `resolved ${data.ms}ms`)),
    data.checks.map((c) => e("div", { key: c.name, className: "row" },
      e("div", null, e("strong", null, c.name), e("div", { className: "sub" }, c.detail)),
      e("span", { className: "pill pill-ok" }, c.result)
    ))
  );
}
function AsyncAudit({ promise }) { return e(AuditCard, { data: use(promise) }); }

function ForecastCard({ data }) {
  return e("section", { className: "card", "data-slot-ready": "forecast" },
    e("div", { className: "card-head" }, e("span", null, "ML Anomaly Forecast (Slowest Query)"), e("span", { className: "lat-pill" }, `resolved ${data.ms}ms`)),
    e("div", null, e("strong", null, `Anomaly Score: ${data.score}`), e("div", { className: "sub" }, data.prediction)),
    data.regions.map((r) => e("div", { key: r.region, className: "row" },
      e("span", null, r.region),
      e("span", null, `Load ${r.load}`),
      e("span", { className: "pill pill-ok" }, r.status)
    ))
  );
}
function AsyncForecast({ promise }) { return e(ForecastCard, { data: use(promise) }); }

function Skeleton({ label }) {
  return e("div", { className: "card" }, e("div", { className: "skel" }, `Streaming ${label}...`));
}

function StreamingPage() {
  const pKPI = fetchKPIs();
  const pLat = fetchLatencyHistogram();
  const pInc = fetchRecentIncidents();
  const pAud = fetchComplianceAudit();
  const pFor = fetchAnomalyForecast();

  return e("html", { lang: "en" },
    e("head", null,
      e("meta", { charSet: "utf-8" }),
      e("meta", { name: "viewport", content: "width=device-width,initial-scale=1" }),
      e("title", null, "Ops Pulse · React 19 Streaming SSR"),
      e("style", { dangerouslySetInnerHTML: { __html: STYLES } })
    ),
    e("body", null,
      e("main", { className: "shell" },
        e("header", { className: "top" },
          e("div", null,
            e("h1", null, "Operations Pulse · Async Streaming Benchmark"),
            e("div", { className: "sub" }, "5 staggered async backend queries (25ms, 90ms, 180ms, 320ms, 480ms)")
          ),
          e("span", { className: "badge" }, "Node 26 + Express 5 + React 19 Stream")
        ),
        e(Suspense, { fallback: e(Skeleton, { label: "KPI metrics (25ms)" }) }, e(AsyncKPIs, { promise: pKPI })),
        e("div", { className: "grid-2" },
          e(Suspense, { fallback: e(Skeleton, { label: "latency histogram (90ms)" }) }, e(AsyncLatency, { promise: pLat })),
          e(Suspense, { fallback: e(Skeleton, { label: "active incidents (180ms)" }) }, e(AsyncIncidents, { promise: pInc })),
          e(Suspense, { fallback: e(Skeleton, { label: "compliance audit (320ms)" }) }, e(AsyncAudit, { promise: pAud })),
          e(Suspense, { fallback: e(Skeleton, { label: "ML anomaly forecast (480ms)" }) }, e(AsyncForecast, { promise: pFor }))
        )
      )
    )
  );
}

// Route 1: True React 19 Streaming SSR (renderToPipeableStream + Suspense)
app.get("/", (_req, res) => {
  res.setHeader("Content-Type", "text/html; charset=utf-8");
  res.setHeader("Cache-Control", "no-cache");
  const { pipe } = renderToPipeableStream(e(StreamingPage), {
    onShellReady() { pipe(res); },
    onError(err) { console.error(err); },
  });
});

// Route 2: Classic Blocking MERN SSR (Promise.all + renderToString)
app.get("/blocking", async (_req, res) => {
  const [kpi, lat, inc, aud, fore] = await Promise.all([
    fetchKPIs(), fetchLatencyHistogram(), fetchRecentIncidents(), fetchComplianceAudit(), fetchAnomalyForecast(),
  ]);
  const html = renderToString(
    e("main", { className: "shell" },
      e("header", { className: "top" },
        e("div", null,
          e("h1", null, "Operations Pulse · Blocking MERN SSR"),
          e("div", { className: "sub" }, "Waits for all 5 async queries (480ms) before sending byte 1")
        ),
        e("span", { className: "badge" }, "Node 26 + Express 5 + Blocking renderToString")
      ),
      e(KPICards, { data: kpi }),
      e("div", { className: "grid-2" },
        e(LatencyCard, { data: lat }),
        e(IncidentsCard, { data: inc }),
        e(AuditCard, { data: aud }),
        e(ForecastCard, { data: fore })
      )
    )
  );
  res.setHeader("Content-Type", "text/html; charset=utf-8");
  res.send(`<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Ops Pulse · Blocking MERN</title><style>${STYLES}</style></head><body>${html}</body></html>`);
});

app.get("/health", (_req, res) => res.send("ok"));

const port = Number(process.env.PORT || 8870);
app.listen(port, "127.0.0.1", () => {
  console.log(`REACT_STREAM_READY http://127.0.0.1:${port}/`);
});
