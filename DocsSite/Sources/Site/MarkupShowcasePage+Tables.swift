internal import Esperluette

extension MarkupShowcasePage {
    var tablesSection: HTMLFlow {
        HTMLFlow {
            section(id: "tables", classes: .class(DocsTheme.docsSection)) {
                h2("Tables & Zero-JS Layout Switcher")
                p(
                    "Tables default to accessible horizontal scroll (`.scroll`) with zero phantom cell padding, safe inline `<code>` wrapping, and an optional zero-JS Scroll / Wide / Fit toolbar switch (`.switchable(id:)`)."
                )
                specimen(
                    title: "Switchable Table (Zero-JS Scroll / Wide / Fit)",
                    code: """
                        Table(
                            caption: "Standard Library Performance Matrix",
                            headers: ["Module", "Signature", "Throughput", "Policy", "Notes"],
                            overflow: .switchable(id: "showcase-perf", defaultMode: .scroll),
                            striped: true
                        ) {
                            TableRow {
                                TableCell("std.text.scan")
                                TableCell { code("ByteScan.findControlOrNonASCII(_:from:to:)") }
                                TableCell("13.2 GB/s", alignment: .trailing, wrapping: .nowrap)
                                TableCell("unsafe", wrapping: .nowrap)
                                TableCell("Single NEON unsigned range test (1.77x faster)")
                            }
                        }
                        """
                ) {
                    Table(
                        caption: "Standard Library Performance Matrix",
                        headers: ["Module", "Signature", "Throughput", "Policy", "Notes"],
                        overflow: .switchable(id: "showcase-perf", defaultMode: .scroll),
                        striped: true
                    ) {
                        TableRow {
                            TableCell("std.text.scan")
                            TableCell { code("ByteScan.findControlOrNonASCII(_:from:to:)") }
                            TableCell("13.2 GB/s", alignment: .trailing, wrapping: .nowrap)
                            TableCell("unsafe", wrapping: .nowrap)
                            TableCell("Single NEON unsigned range test (1.77x faster)")
                        }
                        TableRow {
                            TableCell("std.collections.ring")
                            TableCell { code("ByteRing.push(mut:_:length:)") }
                            TableCell("4.8 GB/s", alignment: .trailing, wrapping: .nowrap)
                            TableCell("proven", wrapping: .nowrap)
                            TableCell("Zero-heap power-of-two ring with FormalSAT proofs")
                        }
                        TableRow {
                            TableCell("std.graphics.font")
                            TableCell {
                                code(
                                    "TrueTypeRasterizer.rasterizeR8(_:edgeCount:atlasPtr:atlasWidth:dstX:dstY:width:height:)"
                                )
                            }
                            TableCell("0 traps", alignment: .trailing, wrapping: .nowrap)
                            TableCell("unsafe", wrapping: .nowrap)
                            TableCell("All 37 checked overflow traps eliminated from inner loops")
                        }
                    }
                }
            }
        }
    }

    var spansSection: HTMLFlow {
        HTMLFlow {
            section(id: "table-spans", classes: .class(DocsTheme.docsSection)) {
                h2("Table Spans, Footer & Manual Tags")
                specimen(
                    title: "Structured Table with colSpan, rowSpan, colgroup & tfoot",
                    code: """
                        Table(
                            caption: .verbatim("Target Backend Matrix"),
                            overflow: .scroll,
                            density: .compact,
                            columns: [TableColumnSpec(), TableColumnSpec(span: 2)]
                        ) {
                            TableRow {
                                TableHeaderCell("Backend", rowSpan: 2)
                                TableHeaderCell("Capabilities", scope: .colgroup, colSpan: 2, alignment: .center)
                            }
                            TableRow {
                                TableHeaderCell("SIMD / GPU")
                                TableHeaderCell("Sanitizer")
                            }
                        } body: {
                            TableRow {
                                TableHeaderCell("LLVM ARM64", scope: .row)
                                TableCell("NEON 128-bit + XAR/EOR3")
                                TableCell("TSan (--sanitize=thread)")
                            }
                        } footer: {
                            TableRow {
                                TableHeaderCell("Summary", scope: .row, colSpan: 2)
                                TableCell("2 native codegen backends", alignment: .trailing)
                            }
                        }
                        """
                ) {
                    Table(
                        caption: .verbatim("Target Backend Matrix"),
                        overflow: .scroll,
                        density: .compact,
                        columns: [TableColumnSpec(), TableColumnSpec(span: 2)]
                    ) {
                        TableRow {
                            TableHeaderCell("Backend", rowSpan: 2)
                            TableHeaderCell("Capabilities", scope: .colgroup, colSpan: 2, alignment: .center)
                        }
                        TableRow {
                            TableHeaderCell("SIMD / GPU")
                            TableHeaderCell("Sanitizer")
                        }
                    } body: {
                        TableRow {
                            TableHeaderCell("LLVM ARM64", scope: .row)
                            TableCell("NEON 128-bit + XAR/EOR3")
                            TableCell("TSan (--sanitize=thread)")
                        }
                        TableRow {
                            TableHeaderCell("Metal AIR", scope: .row)
                            TableCell("AGX2 / AGX3 compute kernels")
                            TableCell("Formal bounds proofs")
                        }
                    } footer: {
                        TableRow {
                            TableHeaderCell("Summary", scope: .row, colSpan: 2)
                            TableCell("2 native codegen backends", alignment: .trailing)
                        }
                    }
                }
                specimen(
                    title: "Manual Raw HTML5 Table Tags (Still Fully Supported)",
                    code: """
                        ScrollView(.horizontal, label: "Raw HTML5 table") {
                            table(classes: [StructuralClasses.table, StructuralClasses.tableCompact]) {
                                thead {
                                    tr {
                                        th(scope: .col) { "Type" }
                                        th(scope: .col, alignment: .trailing) { "Bits" }
                                    }
                                }
                                tbody {
                                    tr {
                                        td { code("u64") }
                                        td(alignment: .trailing) { "64" }
                                    }
                                }
                            }
                        }
                        """
                ) {
                    ScrollView(.horizontal, label: "Raw HTML5 table") {
                        table(classes: [StructuralClasses.table, StructuralClasses.tableCompact]) {
                            thead {
                                tr {
                                    th(scope: .col) { "Type" }
                                    th(scope: .col, alignment: .trailing) { "Bits" }
                                }
                            }
                            tbody {
                                tr {
                                    td { code("u64") }
                                    td(alignment: .trailing) { "64" }
                                }
                                tr {
                                    td { code("Simd16<u8>") }
                                    td(alignment: .trailing) { "128" }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    var disclosureSection: HTMLFlow {
        HTMLFlow {
            section(id: "disclosure", classes: .class(DocsTheme.docsSection)) {
                h2("DisclosureGroup (Accordion & Rich Label)")
                specimen(
                    title: "Exclusive Native HTML5 Accordion via group:",
                    code: """
                        DisclosureGroup("What makes Esperluette zero-JS by default?", isExpanded: true, group: "faq") {
                            p("Static pages emit Content-Security-Policy: script-src 'none' and rely on native HTML5 + CSS.")
                        }
                        DisclosureGroup("How do tables stay readable on mobile?", group: "faq") {
                            p("Table wraps in .es-table-scroll with keyboard tabindex=0 and optional Scroll / Wide / Fit switching.")
                        }
                        """
                ) {
                    DisclosureGroup("What makes Esperluette zero-JS by default?", isExpanded: true, group: "faq") {
                        p(
                            "Static pages emit Content-Security-Policy: script-src 'none' and rely on native HTML5 + CSS."
                        )
                    }
                    DisclosureGroup("How do tables stay readable on mobile?", group: "faq") {
                        p(
                            "Table wraps in .es-table-scroll with keyboard tabindex=0 and optional Scroll / Wide / Fit switching."
                        )
                    }
                }
            }
        }
    }

    var overflowSection: HTMLFlow {
        HTMLFlow {
            section(id: "overflow", classes: .class(DocsTheme.docsSection)) {
                h2("ScrollView & Overflow Controls")
                specimen(
                    title: "ScrollView(.horizontal) Protecting Wide Content",
                    code: """
                        ScrollView(.horizontal, label: "Wide ASCII pipeline") {
                            pre {
                                code("Source (.al) ──▶ Parser ──▶ Checker ──▶ FormalSAT/IC3 ──▶ LLVMEmitter ──▶ ARM64 / Metal / WASM32")
                            }
                        }
                        """
                ) {
                    ScrollView(.horizontal, label: "Wide ASCII pipeline") {
                        pre {
                            code(
                                "Source (.al) ──▶ Parser ──▶ Checker (TargetFacts + C1) ──▶ FormalSAT/IC3 ──▶ LLVMEmitter (--sanitize=thread) ──▶ ARM64 / Metal / WASM32"
                            )
                        }
                    }
                }
            }
        }
    }
}
