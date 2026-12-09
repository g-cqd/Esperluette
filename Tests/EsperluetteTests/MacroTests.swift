import Esperluette
import Testing

@StyleTokens("note-card", "note-title")
private struct NoteCard: StyledComponent {
    let title: String

    static var styles: StyleSheet {
        StyleSheet {
            CSSRule.styled(layer: .components, token: noteCard, declarations: [CSSDeclaration("padding", "1rem")])
            CSSRule.styled(layer: .components, token: noteTitle, declarations: [CSSDeclaration("font-weight", "600")])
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

@Suite("Stage 2b · Esperluette Macros")
struct MacroTests {
    @Test("@Page and @StyleTokens synthesize compile-time routePath and compacted StyleTokens")
    func pageAndStyleTokensMacros() {
        #expect(NotesPage.routePath == "/notes")
        #expect(NoteCard.noteCard.name == "note-card")
        #expect(NoteCard.noteTitle.name == "note-title")

        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: NotesPage.routePath)
        let rendered = PageRenderer.render(NotesPage(), scope: RenderScope(route: route, mode: .release))
        #expect(rendered.linkedCSS.classMap["note-card"] == "a")
        #expect(rendered.linkedCSS.classMap["note-title"] == "b")
        #expect(rendered.html.contains(#"<article class="a"><h2 class="b">Hello</h2></article>"#))
        #expect(rendered.linkedCSS.css.contains(".a{padding:1rem}"))
        #expect(rendered.linkedCSS.css.contains(".b{font-weight:600}"))
    }
}
