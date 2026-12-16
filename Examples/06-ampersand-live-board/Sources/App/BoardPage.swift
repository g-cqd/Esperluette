internal import Ampersand
internal import EsperluetteCore
internal import EsperluetteHTML

/// Concise, 100% type-checked Task Board page:
/// - Zero raw HTML strings
/// - Zero manual `ir.signals` / `ir.derived` lists (auto-collected from `LiveText` / `LiveToggle`)
/// - Zero duplicated `slots:` array (`LiveList` generates `<template>` + slots + click handler from one closure)
enum BoardPage {
    /// Renders only the HTML shell (pass `collectIR: false` on per-request renders; `true` once at boot).
    static func renderHTML(
        theme: AmpersandThemeBundle,
        cssPath: String,
        snapshot: BoardSnapshotResponse,
        hotReload: Bool = false,
        collectIR: Bool = true,
        showStreamPlaceholder: Bool = false
    ) throws -> AmpersandDocument.Rendered {
        var graph = NormalizedEntityGraph()
        try graph.insert(contentsOf: snapshot.tasks)
        try graph.setRoot("tasks", value: snapshot.tasks)

        let openCount = Signal("openCount", initial: snapshot.openCount)
        let doneCount = Signal("doneCount", initial: snapshot.doneCount)
        let total = Derived<Int>("total", openCount + doneCount)
        let hasOpen = Derived<Bool>("hasOpen", openCount > 0)
        let badgeText = Derived<String>("badgeText", hasOpen.when(then: "\(openCount) open", else: "All clear"))

        return AmpersandDocument.render(
            title: "Ampersand Live Board",
            theme: theme,
            cssPath: cssPath,
            modulePath: "/assets/js/board-app.js",
            entityGraph: graph,
            hotReload: hotReload,
            collectIR: collectIR
        ) {
            main(classes: [BoardTheme.boardShell]) {
                header(classes: [BoardTheme.boardHeader]) {
                    h1("Ampersand Live Board")
                    LiveToggle(
                        when: hasOpen,
                        toggle: BoardTheme.boardBadgeAlert,
                        initial: snapshot.openCount > 0,
                        id: "status-badge",
                        tag: "span",
                        classes: [BoardTheme.boardBadge]
                    ) {
                        LiveText(
                            badgeText,
                            initial: snapshot.openCount > 0 ? "\(snapshot.openCount) open" : "All clear",
                            id: "status-label"
                        )
                    }
                }

                if showStreamPlaceholder {
                    div(classes: [BoardTheme.boardStream], .data("es-placeholder", "audit-banner")) {
                        "Streaming server status..."
                    }
                }

                section(classes: [BoardTheme.boardMetrics]) {
                    div(classes: [BoardTheme.boardStat]) {
                        div { "Open" }
                        LiveText(openCount, tag: "strong")
                    }
                    div(classes: [BoardTheme.boardStat]) {
                        div { "Done" }
                        LiveText(doneCount, tag: "strong")
                    }
                    div(classes: [BoardTheme.boardStat]) {
                        div { "Total" }
                        LiveText(total, initial: "\(snapshot.tasks.count)", tag: "strong")
                    }
                }

                section(classes: [BoardTheme.boardCard]) {
                    newTaskForm()
                    taskList()
                }

                DisclosureGroup("LiveTable view (sortable, searchable, scrollable)", isExpanded: false) {
                    tasksTable()
                }
            }
        }
    }

    private static func tasksTable() -> LiveTable<TaskProjection> {
        LiveTable(
            id: "tasks-table",
            signal: "tasksList",
            key: "id",
            of: TaskProjection.self,
            searchFields: ["id", "title", "status"],
            searchPlaceholder: "Search tasks...",
            columns: [
                LiveTableColumn("id", \TaskProjection.id, header: "ID"),
                LiveTableColumn("title", \TaskProjection.title, header: "Task"),
                LiveTableColumn(
                    "status",
                    \TaskProjection.status,
                    header: "Status",
                    badgeStyles: [
                        "DONE": BoardTheme.boardPillDone,
                        "OPEN": BoardTheme.boardPillOpen
                    ]
                )
            ],
            selectable: false,
            overflow: .switchable(id: "live-board", defaultMode: .scroll),
            density: .compact,
            striped: true
        )
    }

    private static func newTaskForm() -> HTMLFlow {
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
    }

    private static func taskList() -> LiveList<TaskProjection> {
        LiveList("tasksList", hostID: "task-list", key: "id", of: TaskProjection.self) { row in
            div(classes: [BoardTheme.boardRow]) {
                row.text("id", \.id)
                row.text("title", \.title)
                row.pill(
                    "status",
                    \.status,
                    classes: [BoardTheme.boardPill],
                    when: ["DONE": BoardTheme.boardPillDone, "OPEN": BoardTheme.boardPillOpen]
                )
                row.actionButton(
                    "Toggle",
                    action: "toggleTask",
                    id: "id",
                    \.id,
                    classes: [BoardTheme.boardBtn]
                )
            }
        }
    }

    /// Compiles ONE tree-shaken, self-contained client ES module ONCE at server startup
    /// (zero extra `/assets/js/es-kernel.js` waterfall round-trip; omits unused Table/VirtualList/Worker/Dialog code).
    static func compileAppJS(theme: AmpersandThemeBundle, ir: LiveIR) -> String {
        let compiled = AmpersandCompiler.compile(
            ir,
            classMap: theme.classMap,
            bundleKernel: true,
            extraFeatures: [.streaming, .table]
        )
        return """
            \(compiled.javascript)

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
            window.__ampBoard = rt;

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
}
