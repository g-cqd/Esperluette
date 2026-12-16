internal import Esperluette

extension MarkupShowcasePage {
    var labeledListSection: HTMLFlow {
        HTMLFlow {
            section(id: "labeled-list", classes: .class(DocsTheme.docsSection)) {
                h2("LabeledList & LabeledContent")
                specimen(
                    title: "Horizontal Key/Value Metadata List",
                    code: """
                        LabeledList(style: .horizontal) {
                            LabeledContent("Toolchain", value: "Swift 6.4 strict concurrency")
                            LabeledContent("CSS Engine") { code("AemiCSS + AemiCSSOptimizer") }
                            LabeledContent("JS Footprint", value: "0 B static · 4.0 KB Ampersand opt-in")
                        }
                        """
                ) {
                    LabeledList(style: .horizontal) {
                        LabeledContent("Toolchain", value: "Swift 6.4 strict concurrency")
                        LabeledContent("CSS Engine") { code("AemiCSS + AemiCSSOptimizer") }
                        LabeledContent("JS Footprint", value: "0 B static · 4.0 KB Ampersand opt-in")
                    }
                }
            }
        }
    }

    var controlsSection: HTMLFlow {
        HTMLFlow {
            section(id: "controls", classes: .class(DocsTheme.docsSection)) {
                h2("GroupBox, Picker, ProgressView & Gauge")
                specimen(
                    title: "Grouped Form Controls & Indicators",
                    code: """
                        GroupBox("Build Target Configuration") {
                            Picker("Target triple", id: "demo-target", name: "target", selection: "arm64") {
                                PickerItem.section(label: "Apple Silicon", options: [
                                    PickerOption("macOS arm64", value: "arm64"),
                                    PickerOption("iOS arm64", value: "ios-arm64")
                                ])
                                PickerOption("Linux x86_64", value: "x86_64")
                            }
                            ProgressView("Verification progress", value: 0.85, total: 1.0, id: "demo-prog")
                            Gauge("Documentation coverage", value: 1.0, in: 0...1, low: 0.6, high: 0.9, optimum: 1.0, id: "demo-gauge")
                        }
                        """
                ) {
                    GroupBox("Build Target Configuration") {
                        p {
                            Picker("Target triple", id: "demo-target", name: "target", selection: "arm64") {
                                PickerItem.section(
                                    label: "Apple Silicon",
                                    options: [
                                        PickerOption("macOS arm64", value: "arm64"),
                                        PickerOption("iOS arm64", value: "ios-arm64")
                                    ]
                                )
                                PickerOption("Linux x86_64", value: "x86_64")
                            }
                        }
                        p { ProgressView("Verification progress", value: 0.85, total: 1.0, id: "demo-prog") }
                        p {
                            Gauge(
                                "Documentation coverage",
                                value: 1.0,
                                in: 0 ... 1,
                                low: 0.6,
                                high: 0.9,
                                optimum: 1.0,
                                id: "demo-gauge"
                            )
                        }
                    }
                }
            }
        }
    }

    var editorialSection: HTMLFlow {
        HTMLFlow {
            section(id: "editorial", classes: .class(DocsTheme.docsSection)) {
                h2("Figure, HeadingGroup & RubyAnnotation")
                specimen(
                    title: "Editorial Multi-Tag Components",
                    code: """
                        HeadingGroup("Esperluette", level: 3, eyebrow: "Typography", subtitle: "Typed HTML5 + AemiCSS")
                        Figure(caption: "Native <figure> + <figcaption> container") {
                            p { "Inline ruby annotation: "; RubyAnnotation("漢字", annotation: "かんじ") }
                        }
                        """
                ) {
                    HeadingGroup("Esperluette", level: 3, eyebrow: "Typography", subtitle: "Typed HTML5 + AemiCSS")
                    Figure(caption: "Native <figure> + <figcaption> container") {
                        p {
                            "Inline ruby annotation: "
                            RubyAnnotation("漢字", annotation: "かんじ")
                        }
                    }
                }
            }
        }
    }

    var codeSection: HTMLFlow {
        HTMLFlow {
            section(id: "code", classes: .class(DocsTheme.docsSection)) {
                h2("Inline & Fenced Code Blocks")
                let md = """
                    Inline code like `Table(overflow: .switchable(id: "perf"))` wraps cleanly inside prose and table cells, while fenced blocks scroll horizontally with syntax highlighting (including `al` via `AemiLexers`!):

                    ```al
                    pub fun slot(_ index: usize, capacity: usize) -> usize
                    spec { requires capacity > 0; ensures result < capacity } {
                        index & (capacity -% 1)
                    }
                    ```

                    ```swift
                    let table = Table(headers: ["Symbol", "Proof"], overflow: .scroll, density: .compact) {
                        TableRow {
                            TableCell { code("RingMath.slot(_:capacity:)") }
                            TableCell("FormalSAT PROVEN", alignment: .trailing)
                        }
                    }
                    ```
                    """
                let rendered = MarkdownHTMLRenderer.render(md, siteHost: route.siteHost, assetsRoot: assetsRoot)
                div(classes: .class(DocsTheme.docsProse)) {
                    rawHTML(rendered.html, markdownFallback: md)
                }
            }
        }
    }
}
