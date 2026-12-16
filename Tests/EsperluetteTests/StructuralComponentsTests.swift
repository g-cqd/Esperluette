internal import Esperluette
internal import Foundation
internal import Testing

@Suite("Structural HTML5 Components, Table Overflow & Zero-JS Switcher")
struct StructuralComponentsTests {
    private func renderHTML(_ view: some View) -> String {
        let context = RouteContext(
            siteHost: "example.com",
            siteBaseURL: "https://example.com",
            path: "/test"
        )
        let scope = RenderScope(route: context, mode: .debug)
        var session = RenderSession()
        ViewRenderer.render(view, into: &session, scope: scope)
        return session.html.string
    }

    @Test("Table emits caption, colgroup, thead, tbody, tfoot, spans, alignment, and accessible scroll wrapper")
    func structuredTableRendersValidHTML() {
        let html = renderHTML(
            Table(
                caption: .verbatim("Benchmark results"),
                overflow: .scroll,
                density: .compact,
                striped: true,
                stickyHeader: true,
                columns: [
                    TableColumnSpec(classes: "col-bench"),
                    TableColumnSpec(span: 2)
                ]
            ) {
                TableRow {
                    TableHeaderCell("Benchmark")
                    TableHeaderCell("Metrics", scope: .colgroup, colSpan: 2, alignment: .center)
                }
            } body: {
                TableRow {
                    TableCell("4x4 WD+LC", rowSpan: 2)
                    TableCell("819.9 ms", alignment: .trailing, wrapping: .nowrap)
                    TableCell(wrapping: .anywhere) { code("taquin_board.al") }
                }
            } footer: {
                TableRow {
                    TableHeaderCell("Total", scope: .row, colSpan: 2)
                    TableCell("1 suite", alignment: .trailing)
                }
            }
        )

        #expect(
            html.contains(
                "<div tabindex=\"0\" role=\"region\" aria-label=\"Benchmark results\" class=\"es-table-scroll\">"
            )
        )
        #expect(html.contains("class=\"es-table es-table-compact es-table-striped es-table-sticky-head\""))
        #expect(html.contains("<caption>Benchmark results</caption>"))
        #expect(html.contains("<colgroup><col class=\"col-bench\"><col span=\"2\"></colgroup>"))
        #expect(html.contains("<th scope=\"colgroup\" colspan=\"2\" class=\"align-center\">Metrics</th>"))
        #expect(html.contains("<td rowspan=\"2\">4x4 WD+LC</td>"))
        #expect(html.contains("<td class=\"align-right es-nowrap\">819.9 ms</td>"))
        #expect(html.contains("<td class=\"es-wrap-anywhere\"><code>taquin_board.al</code></td>"))
        #expect(html.contains("<tfoot><tr><th scope=\"row\" colspan=\"2\">Total</th>"))
    }

    @Test("Table switchable mode emits zero-JS Scroll/Wide/Fit radios and labels without script")
    func switchableTableZeroJS() {
        let html = renderHTML(
            Table(headers: ["Col A", "Col B"], overflow: .switchable(id: "perf", defaultMode: .wide)) {
                TableRow {
                    TableCell("Row 1")
                    TableCell("Value 1")
                }
            }
        )

        #expect(html.contains("class=\"es-table-shell\""))
        #expect(html.contains("id=\"es-tbl-perf-scroll\""))
        #expect(html.contains("id=\"es-tbl-perf-wide\""))
        #expect(html.contains("id=\"es-tbl-perf-fit\""))
        #expect(html.contains("data-es-table-mode=\"wide\" checked"))
        #expect(html.contains("<label for=\"es-tbl-perf-scroll\" data-es-table-opt=\"scroll\">Scroll</label>"))
        #expect(html.contains("<label for=\"es-tbl-perf-wide\" data-es-table-opt=\"wide\">Wide</label>"))
        #expect(html.contains("<label for=\"es-tbl-perf-fit\" data-es-table-opt=\"compact\">Fit</label>"))
        #expect(!html.contains("<script"))

        // Empty headers shorthand omits <thead> (kills litmus swap-ternary mutant on headers.isEmpty).
        let noHead = renderHTML(
            Table(headers: [], overflow: .none) {
                TableRow { TableCell("Only body") }
            }
        )
        #expect(!noHead.contains("<thead>"))
        #expect(noHead.contains("<tbody><tr><td>Only body</td></tr></tbody>"))
    }

    @Test("Manual raw table tags with typed colgroup/col/th/td spans continue to work")
    func manualTableTagsWork() {
        let html = renderHTML(
            table {
                colgroup {
                    col(span: 1)
                    col(span: 2)
                }
                thead {
                    tr {
                        th(scope: .col) { "Name" }
                        th(scope: .colgroup, colSpan: 2, alignment: .center) { "Range" }
                    }
                }
                tbody {
                    tr {
                        td(rowSpan: 2) { "u8" }
                        td(alignment: .trailing) { "0" }
                        td(alignment: .trailing) { "255" }
                    }
                }
            }
        )
        #expect(html.contains("<colgroup><col span=\"1\"><col span=\"2\"></colgroup>"))
        #expect(html.contains("<th scope=\"colgroup\" colspan=\"2\" class=\"align-center\">Range</th>"))
        #expect(html.contains("<td rowspan=\"2\">u8</td>"))
    }

    @Test(
        "DisclosureGroup, ScrollView, GroupBox, Figure, LabeledList, Picker, ProgressView, Gauge, HeadingGroup, RubyAnnotation"
    )
    func swiftUIAlignedStructuralComponentsRenderValidHTML() {
        let html = renderHTML(
            div {
                DisclosureGroup("Details", isExpanded: true, group: "faq") {
                    p("Answer body")
                }
                ScrollView(.horizontal, label: "Wide diagram") {
                    pre { code("long_line_here") }
                }
                GroupBox("Compiler flags") {
                    Picker("Target", id: "target-sel", name: "target", selection: "arm64", required: true) {
                        PickerItem.section(
                            label: "Apple Silicon",
                            options: [
                                PickerOption("macOS ARM64", value: "arm64"),
                                PickerOption("iOS ARM64", value: "ios-arm64")
                            ]
                        )
                        PickerOption("Linux x86_64", value: "x86_64")
                    }
                }
                Figure(caption: "Pipeline diagram", placement: .bottom) {
                    p("Diagram box")
                }
                LabeledList(style: .horizontal) {
                    LabeledContent("Policy", value: "proven")
                    LabeledContent("Binary") { code("30 KB") }
                }
                ProgressView("Indexing", value: 0.75, total: 1.0, id: "idx-prog")
                Gauge("Coverage", value: 0.92, in: 0 ... 1, low: 0.5, high: 0.85, optimum: 1.0, id: "cov-gauge")
                HeadingGroup("Esperluette", level: 2, eyebrow: "Overview", subtitle: "Static + Live")
                p { RubyAnnotation("漢字", annotation: "かんじ") }
            }
        )

        #expect(html.contains("<details open name=\"faq\" class=\"es-disclosure\"><summary>Details</summary>"))
        #expect(html.contains("<div tabindex=\"0\" role=\"region\" aria-label=\"Wide diagram\" class=\"es-scroll-x\">"))
        #expect(html.contains("<fieldset class=\"es-group-box\"><legend>Compiler flags</legend>"))
        #expect(
            html.contains("<label for=\"target-sel\">Target</label><select id=\"target-sel\" name=\"target\" required>")
        )
        #expect(html.contains("<optgroup label=\"Apple Silicon\">"))
        #expect(html.contains("<option value=\"arm64\" selected>macOS ARM64</option>"))
        #expect(
            html.contains(
                "<figure class=\"es-figure\"><p>Diagram box</p><figcaption>Pipeline diagram</figcaption></figure>"
            )
        )
        #expect(
            html.contains(
                "<dl class=\"es-dl es-dl-horizontal\"><div class=\"es-dl-entry\"><dt>Policy</dt><dd>proven</dd></div>"
            )
        )
        #expect(
            html.contains(
                "<label for=\"idx-prog\">Indexing</label><progress id=\"idx-prog\" max=\"1.0\" value=\"0.75\">75%</progress>"
            )
        )
        #expect(
            html.contains(
                "<label for=\"cov-gauge\">Coverage</label><meter id=\"cov-gauge\" value=\"0.92\" min=\"0.0\" max=\"1.0\" low=\"0.5\" high=\"0.85\" optimum=\"1.0\">0.92</meter>"
            )
        )
        #expect(
            html.contains(
                "<hgroup class=\"es-hgroup\"><p>Overview</p><h2>Esperluette</h2><p>Static + Live</p></hgroup>"
            )
        )
        #expect(html.contains("<ruby>漢字<rp>(</rp><rt>かんじ</rt><rp>)</rp></ruby>"))
    }

    @Test("ThemeStyleSheet includes table cell margin reset, overflow controls, and zero-JS switcher CSS")
    func themeStyleSheetIncludesTableAndOverflowRules() {
        let css = CSSSerializer.serialize(ThemeStyleSheet.base.flattened())
        #expect(css.contains(".es-table-scroll"))
        #expect(css.contains(".es-table-shell"))
        #expect(css.contains("data-es-table-mode=wide") || css.contains("data-es-table-mode=\"wide\""))
        #expect(css.contains("data-es-table-mode=compact") || css.contains("data-es-table-mode=\"compact\""))
        #expect(css.contains("margin-block-end:0"))
        #expect(css.contains("overflow-wrap:anywhere"))
        #expect(css.contains(".es-scroll-x"))
        #expect(css.contains(".es-disclosure"))
        #expect(css.contains(".es-dl-horizontal"))
        // Regression guard: never let a selector list leak un-distributed `.md-table table` onto cell/caption/code rules!
        #expect(!css.contains(".md-table table,.es-table-scroll table,.es-table th"))
        #expect(!css.contains(".md-table table,.es-table-scroll table,.es-table caption"))
        #expect(css.contains(".md-table th,.es-table-scroll th,.es-table th"))
    }
}
