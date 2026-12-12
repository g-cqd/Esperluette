internal import AemiCSS
internal import Ampersand
internal import EsperluetteCore
internal import EsperluetteHTML

/// Typed `EsperluetteHTML` + `AmpersandStream` rendering for the 5-slot async-heavy Ops Pulse dashboard.
enum PulsePage {
    /// Renders the immediate HTML shell (`< 1 ms`) with CSP-hashed inline critical CSS (zero extra round-trip!).
    static func renderShell(theme: AmpersandThemeBundle, cssPath: String) -> [UInt8] {
        let rendered = AmpersandDocument.render(
            title: "Ops Pulse · Ampersand Streaming SSR",
            theme: theme,
            cssPath: cssPath,
            inlineCSS: true,
            modulePath: "/assets/js/pulse-app.js",
            frozenGraph: .empty,
            collectIR: false
        ) {
            main(classes: [PulseTheme.pShell]) {
                header(classes: [PulseTheme.pTop]) {
                    div {
                        h1("Operations Pulse · Async Streaming Benchmark")
                        div(classes: [PulseTheme.pSub]) {
                            "5 staggered async backend queries (25ms, 90ms, 180ms, 320ms, 480ms)"
                        }
                    }
                    span(classes: [PulseTheme.pBadge]) { "Pure Swift + AmpersandStream (TaskGroup)" }
                }
                div(classes: [PulseTheme.pCard], .data("es-placeholder", "kpi")) {
                    div(classes: [PulseTheme.pSkel]) { "Streaming KPI metrics (25ms)..." }
                }
                div(classes: [PulseTheme.pGrid2]) {
                    div(classes: [PulseTheme.pCard], .data("es-placeholder", "latency")) {
                        div(classes: [PulseTheme.pSkel]) { "Streaming latency histogram (90ms)..." }
                    }
                    div(classes: [PulseTheme.pCard], .data("es-placeholder", "incidents")) {
                        div(classes: [PulseTheme.pSkel]) { "Streaming active incidents (180ms)..." }
                    }
                    div(classes: [PulseTheme.pCard], .data("es-placeholder", "audit")) {
                        div(classes: [PulseTheme.pSkel]) { "Streaming compliance audit (320ms)..." }
                    }
                    div(classes: [PulseTheme.pCard], .data("es-placeholder", "forecast")) {
                        div(classes: [PulseTheme.pSkel]) { "Streaming ML anomaly forecast (480ms)..." }
                    }
                }
            }
        }
        return rendered.shellBytes
    }

    private static func renderFragment(
        theme: AmpersandThemeBundle,
        @HTMLFlowBuilder body: () -> [HTMLTreeEntry]
    ) -> String {
        let scope = RenderScope(route: AmpersandDocument.defaultRoute, mode: .release)
        var session = RenderSession(cssClassMap: theme.classMap)
        for entry in body() { entry.render(into: &session, scope: scope) }
        return session.html.string
    }

    /// 5 staggered concurrent `AsyncSlot`s mirroring the exact same 25/90/180/320/480 ms queries as Node/React.
    static func asyncSlots(theme: AmpersandThemeBundle) -> [AmpersandStream.AsyncSlot] {
        [
            AmpersandStream.AsyncSlot(id: "kpi") {
                try? await Task.sleep(for: .milliseconds(25))
                return renderFragment(theme: theme) {
                    div(classes: [PulseTheme.pGridKpi], .data("slot-ready", "kpi")) {
                        kpiCard("Throughput", "48,920", "25ms async")
                        kpiCard("Error Rate", "0.018%", "SLA OK")
                        kpiCard("Global p99", "14.2 ms", "Streaming")
                        kpiCard("Active Nodes", "64 / 64", "Healthy")
                    }
                }
            },
            AmpersandStream.AsyncSlot(id: "latency") {
                try? await Task.sleep(for: .milliseconds(90))
                let buckets: [(String, String, CSSClass)] = [
                    ("p50", "3.1 ms", PulseTheme.pW22),
                    ("p75", "6.4 ms", PulseTheme.pW41),
                    ("p90", "10.8 ms", PulseTheme.pW68),
                    ("p95", "12.9 ms", PulseTheme.pW81),
                    ("p99", "14.2 ms", PulseTheme.pW94)
                ]
                return renderFragment(theme: theme) {
                    section(classes: [PulseTheme.pCard], .data("slot-ready", "latency")) {
                        div(classes: [PulseTheme.pCardHead]) {
                            span("Latency Percentiles")
                            span(classes: [PulseTheme.pLatPill]) { "resolved 90ms" }
                        }
                        for (lbl, val, widthCls) in buckets {
                            div(classes: [PulseTheme.pBarRow]) {
                                span(lbl)
                                div(classes: [PulseTheme.pBarTrack]) {
                                    div(classes: [PulseTheme.pBarFill, widthCls]) {}
                                }
                                span(classes: [PulseTheme.pBarVal]) { "\(val)" }
                            }
                        }
                    }
                }
            },
            AmpersandStream.AsyncSlot(id: "incidents") {
                try? await Task.sleep(for: .milliseconds(180))
                let items: [(String, String, String, CSSClass)] = [
                    ("INC-401 · edge-eu-west", "TLS handshake spike on POP-3", "INVESTIGATING", PulseTheme.pPillHigh),
                    ("INC-402 · billing-worker", "Queue consumer lag recovered", "MITIGATED", PulseTheme.pPillWarn),
                    ("INC-403 · search-index", "Shard rebalance completed", "RESOLVED", PulseTheme.pPillOk)
                ]
                return renderFragment(theme: theme) {
                    section(classes: [PulseTheme.pCard], .data("slot-ready", "incidents")) {
                        div(classes: [PulseTheme.pCardHead]) {
                            span("Active Incidents")
                            span(classes: [PulseTheme.pLatPill]) { "resolved 180ms" }
                        }
                        for (title, note, status, pillCls) in items {
                            div(classes: [PulseTheme.pRow]) {
                                div {
                                    strong(title)
                                    div(classes: [PulseTheme.pSub]) { "\(note)" }
                                }
                                span(classes: [PulseTheme.pPill, pillCls]) { "\(status)" }
                            }
                        }
                    }
                }
            },
            AmpersandStream.AsyncSlot(id: "audit") {
                try? await Task.sleep(for: .milliseconds(320))
                let checks: [(String, String)] = [
                    ("Double-Entry Ledger Conservation", "0 drift across 1.4M entries"),
                    ("RBAC Capability Boundaries", "100% routes verified"),
                    ("Strict CSP + Trusted Types", "0 unsafe-inline sinks")
                ]
                return renderFragment(theme: theme) {
                    section(classes: [PulseTheme.pCard], .data("slot-ready", "audit")) {
                        div(classes: [PulseTheme.pCardHead]) {
                            span("Compliance & Clearing Audit")
                            span(classes: [PulseTheme.pLatPill]) { "resolved 320ms" }
                        }
                        for (name, detail) in checks {
                            div(classes: [PulseTheme.pRow]) {
                                div {
                                    strong(name)
                                    div(classes: [PulseTheme.pSub]) { "\(detail)" }
                                }
                                span(classes: [PulseTheme.pPill, PulseTheme.pPillOk]) { "PASS" }
                            }
                        }
                    }
                }
            },
            AmpersandStream.AsyncSlot(id: "forecast") {
                try? await Task.sleep(for: .milliseconds(480))
                let regions: [(String, String)] = [
                    ("eu-west-1", "Load 34%"),
                    ("us-east-1", "Load 41%"),
                    ("ap-northeast-1", "Load 27%")
                ]
                return renderFragment(theme: theme) {
                    section(classes: [PulseTheme.pCard], .data("slot-ready", "forecast")) {
                        div(classes: [PulseTheme.pCardHead]) {
                            span("ML Anomaly Forecast (Slowest Query)")
                            span(classes: [PulseTheme.pLatPill]) { "resolved 480ms" }
                        }
                        div {
                            strong("Anomaly Score: 0.042 (Nominal)")
                            div(classes: [PulseTheme.pSub]) {
                                "Peak load expected at 18:00 UTC (+18%). Auto-scale headroom: 3.4x."
                            }
                        }
                        for (region, load) in regions {
                            div(classes: [PulseTheme.pRow]) {
                                span(region)
                                span(load)
                                span(classes: [PulseTheme.pPill, PulseTheme.pPillOk]) { "HEALTHY" }
                            }
                        }
                    }
                }
            }
        ]
    }

    private static func kpiCard(_ label: String, _ value: String, _ pill: String) -> HTMLFlow {
        div(classes: [PulseTheme.pCard]) {
            div(classes: [PulseTheme.pKpiLbl]) { "\(label)" }
            div(classes: [PulseTheme.pKpiVal]) { "\(value)" }
            span(classes: [PulseTheme.pLatPill]) { "\(pill)" }
        }
    }
}
