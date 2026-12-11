public import EsperluetteCore
internal import EsperluetteHTML
internal import Foundation

/// Playful, Swiss-editorial interactive `/404` easter egg (minimal terminal, ASCII art gallery,
/// Konami code detector, and monochrome Unicode Snake mini-game).
///
/// Pair with ``NotFoundPlayground/script(host:routes:)`` in `PageMetadata.scripts` so only `/404.html`
/// loads the SRI-fingerprinted script while every other route stays strictly `script-src 'none'`.
public struct NotFoundPlayground: View {
    public let host: String
    public let routes: [NotFoundRouteItem]

    public init(host: String, routes: [NotFoundRouteItem]) {
        self.host = host
        self.routes = routes
    }

    /// Emits the route-scoped external ``SiteScript`` powering the terminal, ASCII art cycler,
    /// Konami code (`↑↑↓↓←→←→BA`), and monochrome Snake game.
    public static func script(host: String, routes: [NotFoundRouteItem]) -> SiteScript {
        struct Payload: Encodable {
            struct Entry: Encodable {
                let n: String
                let p: String
            }
            let host: String
            let routes: [Entry]
        }
        let payload = Payload(
            host: host,
            routes: routes.map { Payload.Entry(n: $0.name, p: $0.path) }
        )
        let rawJSON =
            (try? JSONEncoder().encode(payload)).flatMap { String(data: $0, encoding: .utf8) }
            ?? "{\"host\":\"\",\"routes\":[]}"
        let safeJSON =
            rawJSON
            .replacingOccurrences(of: "<", with: "\\u003C")
            .replacingOccurrences(of: ">", with: "\\u003E")
        let source = loadTemplate().replacingOccurrences(of: "__CONFIG__", with: safeJSON)
        return .external(path: "not-found.js", content: source)
    }

    public var body: some View {
        div(classes: .class(NotFoundPlaygroundClasses.esNf)) {
            div(classes: .class(NotFoundPlaygroundClasses.esNfHead)) {
                span("\(host) · 404")
                span("help · ls · ascii · snake · ↑↑↓↓←→←→ba").class(NotFoundPlaygroundClasses.esNfHint)
            }
            pre(classes: .class(NotFoundPlaygroundClasses.esNfStage)) {
                Self.defaultASCIIArt
            }
            .data("nf-stage", "")
            .ariaHidden(true)
            pre(
                classes: .class(NotFoundPlaygroundClasses.esNfLog),
                .aria(.live, "polite"),
                .hidden()
            ) {
                ""
            }
            .data("nf-log", "")
            form(classes: .class(NotFoundPlaygroundClasses.esNfForm)) {
                label(for: "es-nf-cmd", classes: .class(NotFoundPlaygroundClasses.esNfSr)) {
                    "Terminal command"
                }
                span("$", classes: .class(NotFoundPlaygroundClasses.esNfPrompt)).ariaHidden(true)
                input(
                    type: "text",
                    id: "es-nf-cmd",
                    classes: .class(NotFoundPlaygroundClasses.esNfInput),
                    .custom("autocomplete", "off"),
                    .custom("autocapitalize", "off"),
                    .custom("spellcheck", "false"),
                    .placeholder("type help, ls, ascii, or snake")
                )
            }
            .data("nf-form", "")
            div(classes: .class(NotFoundPlaygroundClasses.esNfActions)) {
                commandButton("help")
                commandButton("ls")
                commandButton("ascii")
                commandButton("snake")
                div(classes: .class(NotFoundPlaygroundClasses.esNfPad), .hidden()) {
                    directionButton(glyph: "←", label: "Left", code: "L")
                    directionButton(glyph: "↑", label: "Up", code: "U")
                    directionButton(glyph: "↓", label: "Down", code: "D")
                    directionButton(glyph: "→", label: "Right", code: "R")
                }
                .data("nf-pad", "")
            }
        }
        .data("nf-root", "")
    }

    private func commandButton(_ cmd: String) -> HTMLPhrasing {
        button(classes: .class(NotFoundPlaygroundClasses.esNfBtn), .type("button")) {
            cmd
        }
        .data("nf-cmd", cmd)
    }

    private func directionButton(glyph: String, label: String, code: String) -> HTMLPhrasing {
        button(classes: .class(NotFoundPlaygroundClasses.esNfBtn), .type("button")) {
            span(glyph).ariaHidden(true)
        }
        .ariaLabel(label)
        .data("nf-dir", code)
    }

    private static let defaultASCIIArt = """
           _  _    ___  _  _
          | || |  / _ \\| || |
          | || |_| | | | || |_
          |__   _| | | |__   _|
             | | | |_| |  | |
             |_|  \\___/   |_|
        """

    private static func loadTemplate() -> String {
        guard
            let url = Bundle.module.url(
                forResource: "not-found-playground",
                withExtension: "js",
                subdirectory: "Resources"
            ),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            return ""
        }
        return text
    }
}
