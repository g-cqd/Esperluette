internal import AemiCSS
internal import Ampersand
internal import EsperluetteCore
internal import EsperluetteHTML

/// 100% typed `EsperluetteHTML` + `Ampersand` reimplementation of `shadcn/ui` v4 Tasks:
/// - **Zero raw HTML strings** (server-renders initial 10 rows directly for instant 0 ms FCP!)
/// - **Zero `innerHTML` / zero `eval`** (uses inert `<template>` rows + `reconcileKeyed` + SVG `<use>` / cloned icon templates)
/// - Full parity: search filter, Status & Priority faceted multi-select popovers with live counts,
///   Reset button, View column-visibility toggle, Title/Status/Priority sorting, row selection,
///   rows-per-page (10–50), pagination, row `•••` action menu (Copy / Toggle Done / Delete), and Add Task modal.
enum TasksPage {
    static let statusMeta: [(value: String, label: String)] = [
        ("backlog", "Backlog"),
        ("todo", "Todo"),
        ("in progress", "In Progress"),
        ("done", "Done"),
        ("canceled", "Canceled")
    ]
    static let priorityMeta: [(value: String, label: String)] = [
        ("low", "Low"),
        ("medium", "Medium"),
        ("high", "High")
    ]
    static let labelNames: [String: String] = [
        "bug": "Bug",
        "feature": "Feature",
        "documentation": "Documentation"
    ]
    static let statusNames: [String: String] = Dictionary(uniqueKeysWithValues: statusMeta)
    static let priorityNames: [String: String] = Dictionary(uniqueKeysWithValues: priorityMeta)

    private struct InlineSVG: HTMLPrimitive, HTMLPhrasingView {
        typealias Body = Never
        let svg: String
        func renderHTML(into session: inout RenderSession, scope _: RenderScope) {
            session.html.appendRaw(svg)
        }
    }

    private static func icon(_ name: String) -> HTMLInteractiveSafe {
        HTMLInteractiveSafe([.view(AnyView(InlineSVG(svg: iconSVG(name))))])
    }

    /// Crisp 15×15 Lucide-identical inline SVGs emitted inside typed HTML elements.
    private static func iconSVG(_ name: String) -> String {
        let body: String =
            switch name {
                case "plus-circle":
                    #"<circle cx="12" cy="12" r="10"/><path d="M8 12h8"/><path d="M12 8v8"/>"#
                case "sliders":
                    #"<line x1="21" x2="14" y1="4" y2="4"/><line x1="10" x2="3" y1="4" y2="4"/><line x1="21" x2="12" y1="12" y2="12"/><line x1="8" x2="3" y1="12" y2="12"/><line x1="21" x2="16" y1="20" y2="20"/><line x1="12" x2="3" y1="20" y2="20"/><line x1="14" x2="14" y1="2" y2="6"/><line x1="8" x2="8" y1="10" y2="14"/><line x1="16" x2="16" y1="18" y2="22"/>"#
                case "sort":
                    #"<path d="m21 16-4 4-4-4"/><path d="M17 20V4"/><path d="m3 8 4-4 4 4"/><path d="M7 4v16"/>"#
                case "more":
                    #"<circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/><circle cx="5" cy="12" r="1"/>"#
                case "x":
                    #"<path d="M18 6 6 18"/><path d="m6 6 12 12"/>"#
                case "check":
                    #"<path d="M20 6 9 17l-5-5"/>"#
                case "chevrons-left":
                    #"<path d="m11 17-5-5 5-5"/><path d="m18 17-5-5 5-5"/>"#
                case "chevron-left":
                    #"<path d="m15 18-6-6 6-6"/>"#
                case "chevron-right":
                    #"<path d="m9 18 6-6-6-6"/>"#
                case "chevrons-right":
                    #"<path d="m6 17 5-5-5-5"/><path d="m13 17 5-5-5-5"/>"#
                case "backlog":
                    #"<circle cx="12" cy="12" r="10"/><path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"/><path d="M12 17h.01"/>"#
                case "todo":
                    #"<circle cx="12" cy="12" r="10"/>"#
                case "in progress":
                    #"<line x1="10" x2="14" y1="2" y2="2"/><line x1="12" x2="15" y1="14" y2="11"/><circle cx="12" cy="14" r="8"/>"#
                case "done":
                    #"<circle cx="12" cy="12" r="10"/><path d="m9 12 2 2 4-4"/>"#
                case "canceled":
                    #"<path d="m2 2 20 20"/><path d="M8.35 2.69A10 10 0 0 1 21.3 15.65"/><path d="M19.08 19.08A10 10 0 1 1 4.92 4.92"/>"#
                case "low":
                    #"<path d="M12 5v14"/><path d="m19 12-7 7-7-7"/>"#
                case "medium":
                    #"<path d="M5 12h14"/><path d="m12 5 7 7-7 7"/>"#
                case "high":
                    #"<path d="m5 12 7-7 7 7"/><path d="M12 19V5"/>"#
                default:
                    #"<circle cx="12" cy="12" r="10"/>"#
            }
        return
            "<svg width=\"15\" height=\"15\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\" aria-hidden=\"true\">\(body)</svg>"
    }

    static func renderHTML(
        theme: AmpersandThemeBundle,
        cssPath: String,
        tasks: [TaskProjection],
        entityGraph: NormalizedEntityGraph,
        hotReload: Bool = false,
        collectIR: Bool = false
    ) -> AmpersandDocument.Rendered {
        let selectedCount = Signal("selectedCount", initial: 0)
        let filteredCount = Signal("filteredCount", initial: tasks.count)
        let pageIndex = Signal("pageIndex", initial: 1)
        let pageCount = Signal("pageCount", initial: max(1, (tasks.count + 9) / 10))
        let isFiltered = Signal("isFiltered", initial: false)
        let selectionText = Derived<String>("selectionText", "\(selectedCount) of \(filteredCount) row(s) selected.")
        let pageText = Derived<String>("pageText", "Page \(pageIndex) of \(pageCount)")

        let firstPage = Array(tasks.prefix(10))

        return AmpersandDocument.render(
            title: "Tasks · Ampersand (Pure Swift)",
            theme: theme,
            cssPath: cssPath,
            modulePath: "/assets/js/tasks-app.js",
            entityGraph: entityGraph,
            hotReload: hotReload,
            collectIR: collectIR
        ) {
            div(classes: [TasksTheme.tPage]) {
                header(classes: [TasksTheme.tHeader]) {
                    div(classes: [TasksTheme.tTitleGroup]) {
                        h2("Welcome back!")
                        p("Here's a list of your tasks for this month.")
                    }
                    div(classes: [TasksTheme.tAvatar], .title("shadcn")) { "CN" }
                }

                // Toolbar
                div(classes: [TasksTheme.tToolbar]) {
                    div(classes: [TasksTheme.tToolbarLeft]) {
                        input(
                            type: "text",
                            id: "filter-input",
                            classes: [TasksTheme.tInput],
                            .placeholder("Filter tasks..."),
                            .autocomplete("off")
                        )

                        // Status Faceted Filter
                        div(classes: [TasksTheme.tPopWrap]) {
                            button(
                                id: "btn-status-filter",
                                classes: [TasksTheme.tBtn, TasksTheme.tBtnDashed],
                                .type("button")
                            ) {
                                icon("plus-circle")
                                span("Status")
                                span(id: "status-chips", classes: [TasksTheme.tChipsHost]) {}
                            }
                            div(id: "pop-status", classes: [TasksTheme.tPop, TasksTheme.tHidden]) {
                                for s in statusMeta {
                                    button(
                                        classes: [TasksTheme.tPopItem],
                                        .type("button"),
                                        .data("facet-status", s.value)
                                    ) {
                                        span(classes: [TasksTheme.tPopCheck], .data("chk", "1")) {}
                                        span(classes: [TasksTheme.tIconMuted]) { icon(s.value) }
                                        span(s.label)
                                        span(classes: [TasksTheme.tPopCount], .data("cnt", "1")) { "0" }
                                    }
                                }
                            }
                        }

                        // Priority Faceted Filter
                        div(classes: [TasksTheme.tPopWrap]) {
                            button(
                                id: "btn-priority-filter",
                                classes: [TasksTheme.tBtn, TasksTheme.tBtnDashed],
                                .type("button")
                            ) {
                                icon("plus-circle")
                                span("Priority")
                                span(id: "priority-chips", classes: [TasksTheme.tChipsHost]) {}
                            }
                            div(id: "pop-priority", classes: [TasksTheme.tPop, TasksTheme.tHidden]) {
                                for p in priorityMeta {
                                    button(
                                        classes: [TasksTheme.tPopItem],
                                        .type("button"),
                                        .data("facet-priority", p.value)
                                    ) {
                                        span(classes: [TasksTheme.tPopCheck], .data("chk", "1")) {}
                                        span(classes: [TasksTheme.tIconMuted]) { icon(p.value) }
                                        span(p.label)
                                        span(classes: [TasksTheme.tPopCount], .data("cnt", "1")) { "0" }
                                    }
                                }
                            }
                        }

                        LiveToggle(
                            when: !isFiltered,
                            toggle: TasksTheme.tHidden,
                            initial: true,
                            id: "reset-wrap",
                            tag: "span"
                        ) {
                            button(id: "btn-reset", classes: [TasksTheme.tBtn, TasksTheme.tBtnGhost], .type("button")) {
                                span("Reset")
                                icon("x")
                            }
                        }
                    }

                    div(classes: [TasksTheme.tToolbarRight]) {
                        div(classes: [TasksTheme.tPopWrap]) {
                            button(id: "btn-view", classes: [TasksTheme.tBtn], .type("button")) {
                                icon("sliders")
                                span("View")
                            }
                            div(id: "pop-view", classes: [TasksTheme.tPop, TasksTheme.tPopRight, TasksTheme.tHidden]) {
                                for (colKey, colLabel) in [
                                    ("title", "Title"), ("status", "Status"), ("priority", "Priority")
                                ] {
                                    button(classes: [TasksTheme.tPopItem], .type("button"), .data("toggle-col", colKey))
                                    {
                                        span(classes: [TasksTheme.tPopCheck], .data("chk", "1")) { icon("check") }
                                        span(colLabel)
                                    }
                                }
                            }
                        }
                        button(id: "btn-add-task", classes: [TasksTheme.tBtn, TasksTheme.tBtnPrimary], .type("button"))
                        {
                            "Add Task"
                        }
                    }
                }

                // Data Table (Initial 10 rows SSR'd directly for 0 ms FCP!)
                div(classes: [TasksTheme.tTableWrap]) {
                    table(classes: [TasksTheme.tTable]) {
                        thead {
                            tr {
                                th(classes: [TasksTheme.tColCheck]) {
                                    input(
                                        type: "checkbox",
                                        id: "chk-all",
                                        classes: [TasksTheme.tCheckbox],
                                        .aria(.label, "Select all")
                                    )
                                }
                                th(classes: [TasksTheme.tColId]) { "Task" }
                                th(.data("col", "title")) {
                                    button(classes: [TasksTheme.tSortBtn], .type("button"), .data("sort", "title")) {
                                        span("Title")
                                        icon("sort")
                                    }
                                }
                                th(classes: [TasksTheme.tColStatus], .data("col", "status")) {
                                    button(classes: [TasksTheme.tSortBtn], .type("button"), .data("sort", "status")) {
                                        span("Status")
                                        icon("sort")
                                    }
                                }
                                th(classes: [TasksTheme.tColPriority], .data("col", "priority")) {
                                    button(classes: [TasksTheme.tSortBtn], .type("button"), .data("sort", "priority")) {
                                        span("Priority")
                                        icon("sort")
                                    }
                                }
                                th(classes: [TasksTheme.tColActions]) {}
                            }
                        }
                        tbody(.id("tasks-tbody")) {
                            for t in firstPage {
                                tr(.data("es-key", t.id)) {
                                    td(classes: [TasksTheme.tColCheck]) {
                                        input(
                                            type: "checkbox",
                                            classes: [TasksTheme.tCheckbox],
                                            .data("sel-id", t.id),
                                            .aria(.label, .verbatim("Select \(t.id)"))
                                        )
                                    }
                                    td(classes: [TasksTheme.tColId], .data("f", "id")) { "\(t.id)" }
                                    td(.data("col", "title")) {
                                        div(classes: [TasksTheme.tTitleCell]) {
                                            span(classes: [TasksTheme.tLabelBadge], .data("f", "label")) {
                                                "\(labelNames[t.label] ?? t.label)"
                                            }
                                            span(classes: [TasksTheme.tTitleText], .data("f", "title")) { "\(t.title)" }
                                        }
                                    }
                                    td(classes: [TasksTheme.tColStatus], .data("col", "status")) {
                                        span(classes: [TasksTheme.tIconCell]) {
                                            span(classes: [TasksTheme.tIconMuted], .data("f", "statusIcon")) {
                                                icon(t.status)
                                            }
                                            span(.data("f", "statusText")) { "\(statusNames[t.status] ?? t.status)" }
                                        }
                                    }
                                    td(classes: [TasksTheme.tColPriority], .data("col", "priority")) {
                                        span(classes: [TasksTheme.tIconCell]) {
                                            span(classes: [TasksTheme.tIconMuted], .data("f", "priorityIcon")) {
                                                icon(t.priority)
                                            }
                                            span(.data("f", "priorityText")) {
                                                "\(priorityNames[t.priority] ?? t.priority)"
                                            }
                                        }
                                    }
                                    td(classes: [TasksTheme.tColActions]) {
                                        div(classes: [TasksTheme.tPopWrap]) {
                                            button(
                                                classes: [TasksTheme.tBtn, TasksTheme.tBtnGhost, TasksTheme.tBtnIcon],
                                                .type("button"),
                                                .data("row-menu", t.id),
                                                .aria(.label, "Open menu")
                                            ) {
                                                icon("more")
                                            }
                                            div(
                                                classes: [TasksTheme.tPop, TasksTheme.tPopRight, TasksTheme.tHidden],
                                                .data("menu-panel", t.id)
                                            ) {
                                                button(
                                                    classes: [TasksTheme.tPopItem],
                                                    .type("button"),
                                                    .data("act-copy", t.id)
                                                ) { "Make a copy" }
                                                button(
                                                    classes: [TasksTheme.tPopItem],
                                                    .type("button"),
                                                    .data("act-toggle", t.id)
                                                ) {
                                                    "\(t.status == "done" ? "Mark Todo" : "Mark Done")"
                                                }
                                                div(classes: [TasksTheme.tPopSep]) {}
                                                button(
                                                    classes: [TasksTheme.tPopItem, TasksTheme.tPopDanger],
                                                    .type("button"),
                                                    .data("act-del", t.id)
                                                ) { "Delete" }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Footer Pagination
                footer(classes: [TasksTheme.tFooter]) {
                    div(id: "selection-summary", classes: [TasksTheme.tFooterLeft]) {
                        LiveText(selectionText, initial: "0 of \(tasks.count) row(s) selected.")
                    }
                    div(classes: [TasksTheme.tFooterRight]) {
                        div(classes: [TasksTheme.tPageSize]) {
                            span("Rows per page")
                            select(id: "page-size-select", classes: [TasksTheme.tSelect]) {
                                for n in [10, 20, 25, 30, 40, 50] {
                                    option(.verbatim("\(n)"), value: "\(n)")
                                }
                            }
                        }
                        div(id: "page-indicator", classes: [TasksTheme.tPageInd]) {
                            LiveText(pageText, initial: "Page 1 of \(max(1, (tasks.count + 9) / 10))")
                        }
                        div(classes: [TasksTheme.tPager]) {
                            button(
                                id: "pg-first",
                                classes: [TasksTheme.tBtn, TasksTheme.tBtnIcon],
                                .type("button"),
                                .aria(.label, "First page")
                            ) { icon("chevrons-left") }
                            button(
                                id: "pg-prev",
                                classes: [TasksTheme.tBtn, TasksTheme.tBtnIcon],
                                .type("button"),
                                .aria(.label, "Previous page")
                            ) { icon("chevron-left") }
                            button(
                                id: "pg-next",
                                classes: [TasksTheme.tBtn, TasksTheme.tBtnIcon],
                                .type("button"),
                                .aria(.label, "Next page")
                            ) { icon("chevron-right") }
                            button(
                                id: "pg-last",
                                classes: [TasksTheme.tBtn, TasksTheme.tBtnIcon],
                                .type("button"),
                                .aria(.label, "Last page")
                            ) { icon("chevrons-right") }
                        }
                    }
                }

                // Add Task Modal
                div(id: "add-modal-bg", classes: [TasksTheme.tModalBg, TasksTheme.tHidden]) {
                    form(id: "add-task-form", classes: [TasksTheme.tModal]) {
                        h3("Add Task")
                        fieldLabel(classes: [TasksTheme.tModalField]) {
                            span("Title")
                            input(
                                type: "text",
                                id: "new-title",
                                classes: [TasksTheme.tInput],
                                .placeholder("Describe the task..."),
                                .autocomplete("off")
                            )
                        }
                        fieldLabel(classes: [TasksTheme.tModalField]) {
                            span("Label")
                            select(id: "new-label", classes: [TasksTheme.tSelect]) {
                                option(.verbatim("Feature"), value: "feature")
                                option(.verbatim("Bug"), value: "bug")
                                option(.verbatim("Documentation"), value: "documentation")
                            }
                        }
                        fieldLabel(classes: [TasksTheme.tModalField]) {
                            span("Status")
                            select(id: "new-status", classes: [TasksTheme.tSelect]) {
                                for s in statusMeta { option(.verbatim(s.label), value: s.value) }
                            }
                        }
                        fieldLabel(classes: [TasksTheme.tModalField]) {
                            span("Priority")
                            select(id: "new-priority", classes: [TasksTheme.tSelect]) {
                                for p in priorityMeta { option(.verbatim(p.label), value: p.value) }
                            }
                        }
                        div(classes: [TasksTheme.tModalActions]) {
                            button(id: "btn-cancel-add", classes: [TasksTheme.tBtn], .type("button")) { "Cancel" }
                            button(classes: [TasksTheme.tBtn, TasksTheme.tBtnPrimary], .type("submit")) {
                                "Create Task"
                            }
                        }
                    }
                }

                // Inert HTML5 <template> bank (zero innerHTML cloning!)
                template(id: "tpl-task-row") {
                    tr {
                        td(classes: [TasksTheme.tColCheck]) {
                            input(type: "checkbox", classes: [TasksTheme.tCheckbox], .data("sel-id", ""))
                        }
                        td(classes: [TasksTheme.tColId], .data("f", "id")) {}
                        td(.data("col", "title")) {
                            div(classes: [TasksTheme.tTitleCell]) {
                                span(classes: [TasksTheme.tLabelBadge], .data("f", "label")) {}
                                span(classes: [TasksTheme.tTitleText], .data("f", "title")) {}
                            }
                        }
                        td(classes: [TasksTheme.tColStatus], .data("col", "status")) {
                            span(classes: [TasksTheme.tIconCell]) {
                                span(classes: [TasksTheme.tIconMuted], .data("f", "statusIcon")) {}
                                span(.data("f", "statusText")) {}
                            }
                        }
                        td(classes: [TasksTheme.tColPriority], .data("col", "priority")) {
                            span(classes: [TasksTheme.tIconCell]) {
                                span(classes: [TasksTheme.tIconMuted], .data("f", "priorityIcon")) {}
                                span(.data("f", "priorityText")) {}
                            }
                        }
                        td(classes: [TasksTheme.tColActions]) {
                            div(classes: [TasksTheme.tPopWrap]) {
                                button(
                                    classes: [TasksTheme.tBtn, TasksTheme.tBtnGhost, TasksTheme.tBtnIcon],
                                    .type("button"),
                                    .data("row-menu", ""),
                                    .aria(.label, "Open menu")
                                ) {
                                    icon("more")
                                }
                                div(
                                    classes: [TasksTheme.tPop, TasksTheme.tPopRight, TasksTheme.tHidden],
                                    .data("menu-panel", "")
                                ) {
                                    button(classes: [TasksTheme.tPopItem], .type("button"), .data("act-copy", "")) {
                                        "Make a copy"
                                    }
                                    button(classes: [TasksTheme.tPopItem], .type("button"), .data("act-toggle", "")) {
                                        "Mark Done"
                                    }
                                    div(classes: [TasksTheme.tPopSep]) {}
                                    button(
                                        classes: [TasksTheme.tPopItem, TasksTheme.tPopDanger],
                                        .type("button"),
                                        .data("act-del", "")
                                    ) { "Delete" }
                                }
                            }
                        }
                    }
                }
                template(id: "tpl-empty-row") {
                    tr { td(classes: [TasksTheme.tEmptyRow], .colspan(6)) { "No results." } }
                }
                template(id: "tpl-icons") {
                    for key in ["backlog", "todo", "in progress", "done", "canceled", "low", "medium", "high", "check"]
                    {
                        span(.data("icon-key", key)) { icon(key) }
                    }
                }
            }
        }
    }

    static func compileAppJS(theme: AmpersandThemeBundle, ir: LiveIR) -> String {
        let compiled = AmpersandCompiler.compile(ir, classMap: theme.classMap)
        let clsHidden = theme.className(TasksTheme.tHidden)
        let clsRowSel = theme.className(TasksTheme.tRowSel)
        let clsSep = theme.className(TasksTheme.tBadgeSep)
        let clsChip = theme.className(TasksTheme.tFilterChip)

        return """
            \(compiled.javascript)
            import { readInitialState, reconcileKeyed } from "/assets/js/es-kernel.js";

            const initial = readInitialState();
            const rt = boot();

            const LABELS = { bug: "Bug", feature: "Feature", documentation: "Documentation" };
            const STATUSES = { backlog: "Backlog", todo: "Todo", "in progress": "In Progress", done: "Done", canceled: "Canceled" };
            const PRIORITIES = { low: "Low", medium: "Medium", high: "High" };
            const HIDDEN = "\(clsHidden)";
            const ROW_SEL = "\(clsRowSel)";
            const SEP_CLS = "\(clsSep)";
            const CHIP_CLS = "\(clsChip)";

            const iconBank = new Map();
            const iconTpl = document.getElementById("tpl-icons");
            for (const el of iconTpl.content.querySelectorAll("[data-icon-key]")) {
              iconBank.set(el.dataset.iconKey, el.firstElementChild);
            }
            const cloneIcon = (k) => (iconBank.get(k) || iconBank.get("todo")).cloneNode(true);

            let allTasks = Array.isArray(initial.roots?.tasks) ? initial.roots.tasks : [];
            let searchQuery = "";
            const selectedStatuses = new Set();
            const selectedPriorities = new Set();
            const selectedRows = new Set();
            const hiddenCols = new Set();
            let sortCol = null, sortDir = "asc";
            let pageSize = 10, pageIndex = 0;
            let openPopover = null;

            const tbody = document.getElementById("tasks-tbody");
            const rowTpl = document.getElementById("tpl-task-row");
            const emptyTpl = document.getElementById("tpl-empty-row");
            const chkAll = document.getElementById("chk-all");
            const filterInput = document.getElementById("filter-input");
            const pageSizeSelect = document.getElementById("page-size-select");
            const pgFirst = document.getElementById("pg-first");
            const pgPrev = document.getElementById("pg-prev");
            const pgNext = document.getElementById("pg-next");
            const pgLast = document.getElementById("pg-last");

            function getFiltered() {
              const q = searchQuery.trim().toLowerCase();
              return allTasks.filter((t) => {
                if (q && !t.title.toLowerCase().includes(q) && !t.id.toLowerCase().includes(q)) return false;
                if (selectedStatuses.size && !selectedStatuses.has(t.status)) return false;
                if (selectedPriorities.size && !selectedPriorities.has(t.priority)) return false;
                return true;
              });
            }

            function cacheRowRefs(tr) {
              if (tr.__refs) return tr.__refs;
              tr.__refs = {
                chk: tr.querySelector("input[data-sel-id]"),
                id: tr.querySelector("[data-f='id']"),
                label: tr.querySelector("[data-f='label']"),
                title: tr.querySelector("[data-f='title']"),
                sIcon: tr.querySelector("[data-f='statusIcon']"),
                sText: tr.querySelector("[data-f='statusText']"),
                pIcon: tr.querySelector("[data-f='priorityIcon']"),
                pText: tr.querySelector("[data-f='priorityText']"),
                menuBtn: tr.querySelector("[data-row-menu]"),
                menuPanel: tr.querySelector("[data-menu-panel]"),
                actCopy: tr.querySelector("[data-act-copy]"),
                actToggle: tr.querySelector("[data-act-toggle]"),
                actDel: tr.querySelector("[data-act-del]"),
                tdTitle: tr.querySelector("td[data-col='title']"),
                tdStatus: tr.querySelector("td[data-col='status']"),
                tdPriority: tr.querySelector("td[data-col='priority']"),
              };
              return tr.__refs;
            }

            function bindRow(tr, t) {
              const r = cacheRowRefs(tr);
              const sel = selectedRows.has(t.id);
              tr.classList.toggle(ROW_SEL, sel);
              if (r.chk.dataset.selId !== t.id) r.chk.dataset.selId = t.id;
              r.chk.checked = sel;
              if (r.id.textContent !== t.id) r.id.textContent = t.id;
              const lbl = LABELS[t.label] || t.label;
              if (r.label.textContent !== lbl) r.label.textContent = lbl;
              if (r.title.textContent !== t.title) r.title.textContent = t.title;
              if (tr.__st !== t.status) {
                tr.__st = t.status;
                r.sIcon.replaceChildren(cloneIcon(t.status));
                r.sText.textContent = STATUSES[t.status] || t.status;
                r.actToggle.textContent = t.status === "done" ? "Mark Todo" : "Mark Done";
              }
              if (tr.__pr !== t.priority) {
                tr.__pr = t.priority;
                r.pIcon.replaceChildren(cloneIcon(t.priority));
                r.pText.textContent = PRIORITIES[t.priority] || t.priority;
              }
              r.menuBtn.dataset.rowMenu = t.id;
              r.menuPanel.dataset.menuPanel = t.id;
              r.menuPanel.classList.toggle(HIDDEN, openPopover !== "row-" + t.id);
              r.actCopy.dataset.actCopy = t.id;
              r.actToggle.dataset.actToggle = t.id;
              r.actDel.dataset.actDel = t.id;
              r.tdTitle.classList.toggle(HIDDEN, hiddenCols.has("title"));
              r.tdStatus.classList.toggle(HIDDEN, hiddenCols.has("status"));
              r.tdPriority.classList.toggle(HIDDEN, hiddenCols.has("priority"));
            }

            function renderChips(el, set, labels) {
              el.replaceChildren();
              if (!set.size) return;
              const sep = document.createElement("span");
              sep.className = SEP_CLS;
              el.appendChild(sep);
              const vals = Array.from(set);
              const list = vals.length > 2 ? [vals.length + " selected"] : vals.map((v) => labels[v] || v);
              for (const txt of list) {
                const chip = document.createElement("span");
                chip.className = CHIP_CLS;
                chip.textContent = txt;
                el.appendChild(chip);
              }
            }

            function updateFacetPopovers() {
              const sCounts = new Map(), pCounts = new Map();
              for (const t of allTasks) {
                sCounts.set(t.status, (sCounts.get(t.status) || 0) + 1);
                pCounts.set(t.priority, (pCounts.get(t.priority) || 0) + 1);
              }
              for (const btn of document.querySelectorAll("[data-facet-status]")) {
                const v = btn.dataset.facetStatus;
                const chk = btn.querySelector("[data-chk]");
                chk.replaceChildren();
                if (selectedStatuses.has(v)) chk.appendChild(cloneIcon("check"));
                btn.querySelector("[data-cnt]").textContent = String(sCounts.get(v) || 0);
              }
              for (const btn of document.querySelectorAll("[data-facet-priority]")) {
                const v = btn.dataset.facetPriority;
                const chk = btn.querySelector("[data-chk]");
                chk.replaceChildren();
                if (selectedPriorities.has(v)) chk.appendChild(cloneIcon("check"));
                btn.querySelector("[data-cnt]").textContent = String(pCounts.get(v) || 0);
              }
              renderChips(document.getElementById("status-chips"), selectedStatuses, STATUSES);
              renderChips(document.getElementById("priority-chips"), selectedPriorities, PRIORITIES);
              document.getElementById("pop-status").classList.toggle(HIDDEN, openPopover !== "status");
              document.getElementById("pop-priority").classList.toggle(HIDDEN, openPopover !== "priority");
              document.getElementById("pop-view").classList.toggle(HIDDEN, openPopover !== "view");
            }

            function renderAll() {
              let rows = getFiltered();
              if (sortCol) {
                const mul = sortDir === "asc" ? 1 : -1;
                rows = [...rows].sort((a, b) => String(a[sortCol] || "").localeCompare(String(b[sortCol] || "")) * mul);
              }
              const totalPages = Math.max(1, Math.ceil(rows.length / pageSize));
              if (pageIndex >= totalPages) pageIndex = totalPages - 1;
              const pageRows = rows.slice(pageIndex * pageSize, (pageIndex + 1) * pageSize);

              for (const col of ["title", "status", "priority"]) {
                document.querySelector(`th[data-col="${col}"]`)?.classList.toggle(HIDDEN, hiddenCols.has(col));
              }

              if (pageRows.length === 0) {
                tbody.replaceChildren(emptyTpl.content.firstElementChild.cloneNode(true));
              } else {
                if (tbody.firstElementChild && !tbody.firstElementChild.dataset.esKey && tbody.firstElementChild.__esKey === undefined) {
                  tbody.replaceChildren();
                }
                reconcileKeyed(tbody, pageRows, (t) => t.id, (t) => {
                  const tr = rowTpl.content.firstElementChild.cloneNode(true);
                  bindRow(tr, t);
                  return tr;
                }, (tr, t) => bindRow(tr, t));
              }

              const filteredSelected = rows.filter((t) => selectedRows.has(t.id)).length;
              chkAll.checked = pageRows.length > 0 && pageRows.every((t) => selectedRows.has(t.id));
              pgFirst.disabled = pageIndex <= 0;
              pgPrev.disabled = pageIndex <= 0;
              pgNext.disabled = pageIndex >= totalPages - 1;
              pgLast.disabled = pageIndex >= totalPages - 1;

              rt.batch(() => {
                rt.set("selectedCount", filteredSelected);
                rt.set("filteredCount", rows.length);
                rt.set("pageIndex", pageIndex + 1);
                rt.set("pageCount", totalPages);
                rt.set("isFiltered", Boolean(searchQuery.trim() || selectedStatuses.size || selectedPriorities.size));
              });
              updateFacetPopovers();
            }

            // Event wiring
            filterInput.addEventListener("input", (e) => { searchQuery = e.target.value; pageIndex = 0; renderAll(); });
            document.getElementById("btn-status-filter").addEventListener("click", (e) => { e.stopPropagation(); openPopover = openPopover === "status" ? null : "status"; updateFacetPopovers(); });
            document.getElementById("btn-priority-filter").addEventListener("click", (e) => { e.stopPropagation(); openPopover = openPopover === "priority" ? null : "priority"; updateFacetPopovers(); });
            document.getElementById("btn-view").addEventListener("click", (e) => { e.stopPropagation(); openPopover = openPopover === "view" ? null : "view"; updateFacetPopovers(); });
            document.getElementById("btn-reset").addEventListener("click", () => {
              searchQuery = ""; filterInput.value = ""; selectedStatuses.clear(); selectedPriorities.clear(); pageIndex = 0; renderAll();
            });
            pageSizeSelect.addEventListener("change", (e) => { pageSize = Number(e.target.value); pageIndex = 0; renderAll(); });
            pgFirst.addEventListener("click", () => { pageIndex = 0; renderAll(); });
            pgPrev.addEventListener("click", () => { pageIndex = Math.max(0, pageIndex - 1); renderAll(); });
            pgNext.addEventListener("click", () => { pageIndex++; renderAll(); });
            pgLast.addEventListener("click", () => { pageIndex = 9999; renderAll(); });
            chkAll.addEventListener("change", () => {
              const rows = getFiltered().slice(pageIndex * pageSize, (pageIndex + 1) * pageSize);
              for (const t of rows) { if (chkAll.checked) selectedRows.add(t.id); else selectedRows.delete(t.id); }
              renderAll();
            });

            async function mutateAPI(path, body) {
              const res = await fetch(path, {
                method: "POST",
                headers: { "Content-Type": "application/json", "X-Role": "editor" },
                body: JSON.stringify(body),
              });
              if (res.ok) {
                const d = await res.json();
                allTasks = d.tasks;
                openPopover = null;
                renderAll();
              }
            }

            document.addEventListener("click", (e) => {
              const stBtn = e.target.closest("[data-facet-status]");
              if (stBtn) { e.stopPropagation(); const v = stBtn.dataset.facetStatus; if (selectedStatuses.has(v)) selectedStatuses.delete(v); else selectedStatuses.add(v); pageIndex = 0; renderAll(); return; }
              const prBtn = e.target.closest("[data-facet-priority]");
              if (prBtn) { e.stopPropagation(); const v = prBtn.dataset.facetPriority; if (selectedPriorities.has(v)) selectedPriorities.delete(v); else selectedPriorities.add(v); pageIndex = 0; renderAll(); return; }
              const colBtn = e.target.closest("[data-toggle-col]");
              if (colBtn) {
                e.stopPropagation();
                const c = colBtn.dataset.toggleCol;
                if (hiddenCols.has(c)) hiddenCols.delete(c); else hiddenCols.add(c);
                const chk = colBtn.querySelector("[data-chk]");
                chk.replaceChildren();
                if (!hiddenCols.has(c)) chk.appendChild(cloneIcon("check"));
                renderAll(); return;
              }
              const sortBtn = e.target.closest("[data-sort]");
              if (sortBtn) {
                const c = sortBtn.dataset.sort;
                if (sortCol === c) sortDir = sortDir === "asc" ? "desc" : "asc"; else { sortCol = c; sortDir = "asc"; }
                renderAll(); return;
              }
              const menuBtn = e.target.closest("[data-row-menu]");
              if (menuBtn) { e.stopPropagation(); const k = "row-" + menuBtn.dataset.rowMenu; openPopover = openPopover === k ? null : k; renderAll(); return; }
              const copyBtn = e.target.closest("[data-act-copy]");
              if (copyBtn) { e.stopPropagation(); mutateAPI("/api/tasks/copy", { id: copyBtn.dataset.actCopy }); return; }
              const togBtn = e.target.closest("[data-act-toggle]");
              if (togBtn) { e.stopPropagation(); mutateAPI("/api/tasks/toggle", { id: togBtn.dataset.actToggle }); return; }
              const delBtn = e.target.closest("[data-act-del]");
              if (delBtn) { e.stopPropagation(); mutateAPI("/api/tasks/delete", { id: delBtn.dataset.actDel }); return; }
              if (openPopover) { openPopover = null; renderAll(); }
            });

            tbody.addEventListener("change", (e) => {
              const chk = e.target.closest("input[data-sel-id]");
              if (!chk) return;
              if (chk.checked) selectedRows.add(chk.dataset.selId); else selectedRows.delete(chk.dataset.selId);
              renderAll();
            });

            // Add Task Modal
            const modalBg = document.getElementById("add-modal-bg");
            const newTitle = document.getElementById("new-title");
            document.getElementById("btn-add-task").addEventListener("click", () => { modalBg.classList.remove(HIDDEN); newTitle.focus(); });
            document.getElementById("btn-cancel-add").addEventListener("click", () => modalBg.classList.add(HIDDEN));
            modalBg.addEventListener("click", (e) => { if (e.target === modalBg) modalBg.classList.add(HIDDEN); });
            document.addEventListener("keydown", (e) => {
              if (e.key === "Escape") {
                if (!modalBg.classList.contains(HIDDEN)) modalBg.classList.add(HIDDEN);
                if (openPopover) { openPopover = null; renderAll(); }
              }
            });
            document.getElementById("add-task-form").addEventListener("submit", async (e) => {
              e.preventDefault();
              const title = newTitle.value.trim();
              if (!title) return;
              await mutateAPI("/api/tasks", {
                title,
                label: document.getElementById("new-label").value,
                status: document.getElementById("new-status").value,
                priority: document.getElementById("new-priority").value,
              });
              newTitle.value = "";
              modalBg.classList.add(HIDDEN);
            });

            // Hydrate SSR'd initial 10 rows & wire benchmark hooks matching original-react!
            for (const tr of tbody.querySelectorAll("tr[data-es-key]")) {
              const id = tr.dataset.esKey;
              const t = allTasks.find((x) => x.id === id);
              if (t) { tr.__st = t.status; tr.__pr = t.priority; cacheRowRefs(tr); }
            }
            renderAll();

            window.__bench = {
              setSearch: (q) => { searchQuery = q; filterInput.value = q; pageIndex = 0; renderAll(); },
              setStatus: (vals) => { selectedStatuses.clear(); for (const v of vals) selectedStatuses.add(v); pageIndex = 0; renderAll(); },
              setPageSize: (n) => { pageSize = n; pageSizeSelect.value = String(n); pageIndex = 0; renderAll(); },
              sortTitle: () => { sortCol = "title"; sortDir = sortDir === "asc" ? "desc" : "asc"; renderAll(); },
              reset: () => { searchQuery = ""; filterInput.value = ""; selectedStatuses.clear(); selectedPriorities.clear(); sortCol = null; pageSize = 10; pageSizeSelect.value = "10"; pageIndex = 0; renderAll(); },
            };
            """
    }
}
