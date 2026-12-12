internal import Ampersand
internal import EsperluetteCore
internal import EsperluetteHTML

/// Renders the Task Board using 100% typed `EsperluetteHTML` + `AmpersandDocument` + `ReactiveForEach`
/// (zero raw HTML strings) and compiles its reactive client ES module with SRI/CSP hashes.
enum BoardPage {
    struct Built: Sendable {
        let shellBeforeBodyClose: String
        let appJS: String
        let cspHeader: String
        let ir: ReactiveIRModule
    }

    static func build(theme: AmpersandThemeBundle, snapshot: BoardSnapshotResponse) throws -> Built {
        var graph = NormalizedEntityGraph()
        try graph.insert(contentsOf: snapshot.tasks)
        try graph.setRoot("tasks", value: snapshot.tasks)

        // 1. Declare phantom-typed Signals and Derived values with Swift operators.
        let openCount = Signal<Int>("openCount", initial: snapshot.openCount)
        let doneCount = Signal<Int>("doneCount", initial: snapshot.doneCount)
        let totalCount = Derived<Int>("totalCount", openCount + doneCount)
        let hasOpenWork = Derived<Bool>("hasOpenWork", openCount.expr > .int(0))
        let statusLabel = Derived<String>(
            "statusLabel",
            hasOpenWork.expr.when(
                then: .concat([openCount.expr, .string(" open")]),
                else: .string("All clear")
            )
        )

        // 2. Render typed HTML5 + reactive bindings via AmpersandDocument.
        let rendered = AmpersandDocument.render(
            title: "Ampersand Reactive Board",
            theme: theme,
            cssPath: "/assets/css/board.\(theme.sha256HexPrefix).css",
            modulePath: "/assets/js/board-app.js",
            entityGraph: graph
        ) {
            main(classes: [BoardTheme.boardShell]) {
                header(classes: [BoardTheme.boardHeader]) {
                    h1("Ampersand Reactive Board")
                    ReactiveClassToggle(
                        id: "status-badge",
                        tag: "span",
                        baseClasses: [BoardTheme.boardBadge],
                        toggle: BoardTheme.boardBadgeAlert,
                        initialActive: snapshot.openCount > 0,
                        when: hasOpenWork.expr
                    ) {
                        ReactiveText(
                            id: "status-label",
                            initial: snapshot.openCount > 0 ? "\(snapshot.openCount) open" : "All clear",
                            expr: statusLabel.expr
                        )
                    }
                }

                // Async streaming SSR slot placeholder replaced out-of-order via adoptNode.
                div(classes: [BoardTheme.boardStream], .data("es-placeholder", "audit-banner")) {
                    "Streaming server health check..."
                }

                section(classes: [BoardTheme.boardMetrics]) {
                    metricCard("Open", id: "metric-open", initial: "\(snapshot.openCount)", expr: openCount.expr)
                    metricCard("Done", id: "metric-done", initial: "\(snapshot.doneCount)", expr: doneCount.expr)
                    metricCard(
                        "Total (Derived)",
                        id: "metric-total",
                        initial: "\(snapshot.tasks.count)",
                        expr: totalCount.expr
                    )
                }

                section(classes: [BoardTheme.boardCard]) {
                    form(id: "new-task-form", classes: [BoardTheme.boardForm]) {
                        fieldLabel(classes: [BoardTheme.boardField]) {
                            span("New task")
                            input(
                                type: "text",
                                id: "new-task-title",
                                classes: [BoardTheme.boardInput],
                                .placeholder("Add a task..."),
                                .autocomplete("off")
                            )
                        }
                        button(classes: [BoardTheme.boardBtn], .type("submit")) { "Add Task" }
                    }
                    taskListView(theme: theme)
                }
            }
        }

        // 3. Attach signal/derived declarations and compile into a deterministic ES module.
        var ir = rendered.ir
        ir.signals = [openCount.decl, doneCount.decl]
        ir.derived = [totalCount.decl, hasOpenWork.decl, statusLabel.decl]
        let compiled = ReactiveJSCompiler.compile(ir, classMap: theme.classMap)
        let appJS = makeAppJS(compiledCore: compiled.javascript)
        let csp = ReactiveStreamingSSR.strictCSP(scriptHashes: [ReactiveStreamingSSR.slotSwapCSPHash])
        return Built(shellBeforeBodyClose: rendered.shellBeforeBodyClose, appJS: appJS, cspHeader: csp, ir: ir)
    }

    private static func taskListView(theme: AmpersandThemeBundle) -> ReactiveForEach {
        // Declarative Keyed-LIS list: zero innerHTML, automatic CSS class rescue!
        ReactiveForEach(
            hostID: "task-list",
            templateID: "tpl-task-row",
            signalID: "tasksList",
            keyField: "id",
            slots: [
                .init(selector: "[data-f='id']", field: "id"),
                .init(selector: "[data-f='title']", field: "title"),
                .init(
                    selector: "[data-f='status']",
                    field: "status",
                    classWhenEq: ("DONE", BoardTheme.boardPillDone)
                ),
                .init(
                    selector: "[data-f='status']",
                    field: "status",
                    classWhenEq: ("OPEN", BoardTheme.boardPillOpen)
                ),
                .init(selector: "[data-toggle-id]", field: "id", datasetAttr: "toggleId")
            ]
        ) {
            div(classes: [BoardTheme.boardRow]) {
                span(.data("f", "id")) { "" }
                span(.data("f", "title")) { "" }
                span(classes: [BoardTheme.boardPill], .data("f", "status")) { "" }
                ReactiveActionTrigger(
                    tag: "button",
                    handler: ReactiveDelegatedHandler(
                        handlerID: "toggle-task",
                        event: "click",
                        body: .dispatchMutation(
                            kind: "toggleTask",
                            payload: ["id": .eventDataset("toggleId")]
                        )
                    ),
                    attributes: [
                        ("type", "button"),
                        ("class", theme.className(BoardTheme.boardBtn)),
                        ("data-toggle-id", "")
                    ]
                ) {
                    Text("Toggle")
                }
            }
        }
    }

    private static func makeAppJS(compiledCore: String) -> String {
        """
        \(compiledCore)
        import { readInitialState, swapStreamingSlots } from "/assets/js/es-kernel.js";

        swapStreamingSlots();
        const initial = readInitialState();
        const rt = boot({
          dispatchMutation: async (kind, payload) => {
            if (kind !== "toggleTask" || !payload?.id) return;
            const res = await fetch("/api/tasks/toggle", {
              method: "POST",
              headers: { "Content-Type": "application/json", "X-Role": "editor" },
              body: JSON.stringify({ id: payload.id }),
            });
            if (res.ok) applySnapshot(await res.json());
          },
        });

        function applySnapshot(snap) {
          rt.batch(() => {
            rt.set("openCount", snap.openCount);
            rt.set("doneCount", snap.doneCount);
            rt.set("tasksList", snap.tasks);
          });
        }

        rt.set("tasksList", initial.roots?.tasks || []);

        const form = document.getElementById("new-task-form");
        const input = document.getElementById("new-task-title");
        form?.addEventListener("submit", async (e) => {
          e.preventDefault();
          const title = (input?.value || "").trim();
          if (!title) return;
          const res = await fetch("/api/tasks", {
            method: "POST",
            headers: { "Content-Type": "application/json", "X-Role": "editor" },
            body: JSON.stringify({ title }),
          });
          if (res.ok) {
            input.value = "";
            applySnapshot(await res.json());
          }
        });
        """
    }

    private static func metricCard(_ label: String, id: String, initial: String, expr: ReactiveExpr) -> HTMLFlow {
        div(classes: [BoardTheme.boardStat]) {
            div { label }
            ReactiveText(id: id, initial: initial, expr: expr, tag: "strong")
        }
    }
}
