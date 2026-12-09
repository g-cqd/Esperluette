import Esperluette
import EsperluetteCSS
import Foundation
import Testing

@StyleTokens("note-card", "note-title")
private struct NoteCard: StyledComponent {
    let title: String

    static var styles: EsperluetteCSS.StyleSheet {
        EsperluetteCSS.StyleSheet {
            CSSRule.styled(
                layer: .components,
                token: noteCard,
                declarations: [EsperluetteCSS.CSSDeclaration("padding", "1rem")]
            )
            CSSRule.styled(
                layer: .components,
                token: noteTitle,
                declarations: [EsperluetteCSS.CSSDeclaration("font-weight", "600")]
            )
        }
    }

    var body: some View {
        Element("article", classes: [Self.noteCard]) {
            Heading(2, title, classes: [Self.noteTitle])
        }
    }
}

@Page("/notes")
private struct NotesPage {
    var metadata: PageMetadata {
        PageMetadata(title: "Notes", description: "Macro-authored page.")
    }

    var body: some View {
        NoteCard(title: "Hello")
    }
}

@Suite("Stage 2b · Esperluette Macros & Symbol Cache")
struct MacroTests {
    @Test("@Page and @StyleTokens synthesize compile-time routePath and token names")
    func macroMetadataSynthesis() {
        #expect(NotesPage.routePath == "/notes")
        #expect(NoteCard.noteCard.name == "note-card")
        #expect(NoteCard.noteTitle.name == "note-title")
    }

    @Test("Macro-authored @StyleTokens compact deterministically in release renders")
    func macroReleaseCompaction() {
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: NotesPage.routePath)
        let rendered = PageRenderer.render(NotesPage(), scope: RenderScope(route: route, mode: .release))
        #expect(rendered.linkedCSS.classMap["note-card"] == "a")
        #expect(rendered.linkedCSS.classMap["note-title"] == "b")
        #expect(rendered.html.contains(#"<article class="a"><h2 class="b">Hello</h2></article>"#))
        #expect(rendered.linkedCSS.css.contains(".a{padding:1rem}"))
        #expect(rendered.linkedCSS.css.contains(".b{font-weight:600}"))
    }

    @Test("SymbolCache atomically persists and reloads pre-extracted SF Symbol SVGs")
    func symbolCacheRoundTrip() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-sym-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let cache = SymbolCache(directoryPath: tmp.path)
        let key = SymbolKey("arrow.up.right", weight: "medium", scale: "small")
        let svg = #"<svg class="sym" aria-hidden="true"><path d="M0 0"/></svg>"#
        try cache.save(svg, for: key)

        let registry = try cache.loadRegistry()
        #expect(registry.svg(for: key) == svg)
    }
}
