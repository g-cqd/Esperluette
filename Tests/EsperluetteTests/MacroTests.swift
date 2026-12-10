import Esperluette
import Foundation
import Testing

@StyleTokens("note-card", "note-title")
private enum NoteClasses {}

@Component
private struct NoteCard: View {
    let title: String

    @Style
    static var style: StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(NoteClasses.noteCard) { padding(1.rem) }
                Rule(parts.heading) { fontWeight(.semibold) }
            }
        }
    }

    var body: some View {
        article {
            h2(title).class(parts.heading)
        }
        .class(NoteClasses.noteCard)
    }
}

@Page("/notes", localized: false, section: "journal")
private struct NotesPage {
    var metadata: PageMetadata {
        PageMetadata(title: "Notes", description: "Macro-authored page.")
    }

    var body: some View {
        main {
            h1("Notes")
            NoteCard(title: "Hello")
        }
    }
}

@Suite("Stage 2b · Esperluette Macros & Symbol Cache")
struct MacroTests {
    @Test("@Page, @StyleTokens, and @Component synthesize compile-time routes, CSSClass tokens, and dynamic parts")
    func macroMetadataSynthesis() {
        #expect(NotesPage.routePath == "/notes")
        #expect(!NotesPage.isLocalized)
        #expect(NotesPage.routeSection == "journal")
        #expect(NoteClasses.noteCard.name == "note-card")
        #expect(NoteClasses.noteTitle.name == "note-title")
        #expect(NoteCard.parts.heading.name == "es-cmp-note-card-heading")
    }

    @Test("Macro-authored @StyleTokens and @Component parts compact deterministically in release SiteBuilder builds")
    func macroReleaseCompaction() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("esperluette-macro-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: NotesPage.routePath)
        let config = SiteBuildConfig(
            title: "Notes",
            summary: "Macro test",
            siteHost: "example.org",
            siteBaseURL: "https://example.org",
            mode: .release,
            agentDiscovery: AgentDiscoveryConfig { $0.enabled = false }
        )
        let report = try SiteBuilder.build(
            pages: [SitePageEntry(NotesPage(), route: route)],
            config: config,
            outputDirectory: tmp.path
        )
        #expect(!report.hasErrors)
        let html = try String(contentsOf: tmp.appendingPathComponent("notes/index.html"), encoding: .utf8)
        #expect(!html.contains("note-card"))
        #expect(!html.contains("es-cmp-note-card-heading"))
        #expect(html.contains("padding:1rem"))
        #expect(html.contains("font-weight:600"))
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
