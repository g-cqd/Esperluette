import Esperluette
import Testing

@Suite("Stage 2 · Xcode 26 String Catalog Localization")
struct LocalizationTests {
    private static let sampleCatalogJSON = #"""
        {
          "sourceLanguage": "en",
          "version": "1.1",
          "strings": {
            "nav.archive": {
              "comment": "Navigation link to archived posts",
              "localizations": {
                "en": { "stringUnit": { "state": "translated", "value": "Archive" } },
                "fr": { "stringUnit": { "state": "translated", "value": "Archives" } }
              }
            },
            "intro.greeting": {
              "localizations": {
                "en": { "stringUnit": { "state": "translated", "value": "Hello: « %@ »!" } },
                "fr": { "stringUnit": { "state": "translated", "value": "Bonjour : « %@ » !" } }
              }
            },
            "commits.year": {
              "localizations": {
                "en": {
                  "variations": {
                    "plural": {
                      "one": { "stringUnit": { "state": "translated", "value": "%lld commit this year" } },
                      "other": { "stringUnit": { "state": "translated", "value": "%lld commits this year" } }
                    }
                  }
                },
                "fr": {
                  "variations": {
                    "plural": {
                      "one": { "stringUnit": { "state": "translated", "value": "%lld commit cette année" } },
                      "other": { "stringUnit": { "state": "translated", "value": "%lld commits cette année" } }
                    }
                  }
                }
              }
            },
            "summary.counts": {
              "localizations": {
                "en": {
                  "stringUnit": { "state": "translated", "value": "%#@files@ in %#@dirs@" },
                  "substitutions": {
                    "files": {
                      "argNum": 1,
                      "formatSpecifier": "lld",
                      "variations": {
                        "plural": {
                          "one": { "stringUnit": { "state": "translated", "value": "%arg file" } },
                          "other": { "stringUnit": { "state": "translated", "value": "%arg files" } }
                        }
                      }
                    },
                    "dirs": {
                      "argNum": 2,
                      "formatSpecifier": "lld",
                      "variations": {
                        "plural": {
                          "one": { "stringUnit": { "state": "translated", "value": "%arg folder" } },
                          "other": { "stringUnit": { "state": "translated", "value": "%arg folders" } }
                        }
                      }
                    }
                  }
                }
              }
            },
            "en.only": {
              "localizations": {
                "en": { "stringUnit": { "state": "translated", "value": "English fallback" } }
              }
            },
            "brand.fixed": {
              "shouldTranslate": false
            },
            "old.key": {
              "extractionState": "stale"
            }
          }
        }
        """#

    @Test("Decodes .xcstrings via AemiJSON and resolves EN vs FR CLDR plurals")
    func pluralsAndSubstitutions() throws {
        let catalog = try StringCatalog.decode(from: Array(Self.sampleCatalogJSON.utf8))
        var registry = StringCatalogRegistry()
        registry.register(catalog)

        let zeroEN = registry.resolve(LocalizedResource("commits.year", arguments: [.int(0)]), locale: .english)
        let zeroFR = registry.resolve(LocalizedResource("commits.year", arguments: [.int(0)]), locale: .french)
        let twoFR = registry.resolve(LocalizedResource("commits.year", arguments: [.int(2)]), locale: .french)
        #expect(zeroEN == "0 commits this year")
        #expect(zeroFR == "0 commit cette année")
        #expect(twoFR == "2 commits cette année")

        let subs = registry.resolve(
            LocalizedResource("summary.counts", arguments: [.int(1), .int(3)]),
            locale: .english
        )
        #expect(subs == "1 file in 3 folders")
    }

    @Test("Applies French U+202F narrow no-break spaces, fallback, and shouldTranslate=false")
    func frenchTypographyAndFallback() throws {
        let catalog = try StringCatalog.decode(from: Array(Self.sampleCatalogJSON.utf8))
        var registry = StringCatalogRegistry()
        registry.register(catalog)

        let fr = registry.resolve(
            LocalizedResource("intro.greeting", arguments: [.string("Swift")]),
            locale: .french
        )
        #expect(fr == "Bonjour\u{202F}: «\u{202F}Swift\u{202F}»\u{202F}!")

        let fallback = registry.resolve(LocalizedResource("en.only"), locale: .french)
        #expect(fallback == "English fallback")

        let fixed = registry.resolve(
            LocalizedResource("brand.fixed", defaultValue: "Aemi Studio"),
            locale: .french
        )
        #expect(fixed == "Aemi Studio")
    }

    @Test("Audits stale keys and missing translations, and rejects unsupported catalog versions")
    func auditAndHostileInputs() throws {
        let catalog = try StringCatalog.decode(from: Array(Self.sampleCatalogJSON.utf8))
        let diagnostics = catalog.audit(requiredLocales: [.english, .french])
        #expect(diagnostics.contains(CatalogDiagnostic(key: "old.key", kind: .staleKey)))
        #expect(diagnostics.contains(CatalogDiagnostic(key: "en.only", kind: .missingTranslation(locale: "fr"))))

        let badVersion = #"{"sourceLanguage":"en","version":"9.9","strings":{}}"#
        #expect(throws: StringCatalogError.unsupportedVersion("9.9")) {
            _ = try StringCatalog.decode(from: Array(badVersion.utf8))
        }
        #expect(throws: StringCatalogError.self) {
            _ = try StringCatalog.decode(from: Array("{malformed".utf8))
        }
    }

    @Test("StringSymbolGenerator emits Xcode-26-style properties and typed functions")
    func symbolCodegen() throws {
        let catalog = try StringCatalog.decode(from: Array(Self.sampleCatalogJSON.utf8))
        let generated = StringSymbolGenerator.generate(catalog: catalog, table: "Localizable")
        #expect(generated.contains(#"static var navArchive: LocalizedResource"#))
        #expect(generated.contains(#"static func introGreeting(_ arg0: String) -> LocalizedResource"#))
        #expect(generated.contains(#"static func commitsYear(_ arg0: Int64) -> LocalizedResource"#))
        #expect(generated.contains(#"static func summaryCounts(_ files0: Int64, _ dirs1: Int64) -> LocalizedResource"#))
        #expect(!generated.contains("oldKey"))

        let namedTable = StringSymbolGenerator.generate(catalog: catalog, table: "CV")
        #expect(namedTable.contains("enum Cv {"))
    }

    @Test("LocalizedText resolves against RenderScope locale inside HTML rendering")
    func localizedTextInRenderScope() throws {
        let catalog = try StringCatalog.decode(from: Array(Self.sampleCatalogJSON.utf8))
        var registry = StringCatalogRegistry()
        registry.register(catalog)

        var env = EnvironmentValues()
        env.stringCatalogs = registry
        let routeFR = RouteContext(
            siteHost: "example.org",
            siteBaseURL: "https://example.org",
            path: "/fr/",
            locale: .french
        )
        var session = RenderSession()
        ViewRenderer.render(
            LocalizedText(LocalizedResource("nav.archive")),
            into: &session,
            scope: RenderScope(environment: env, route: routeFR)
        )
        #expect(session.html.string == "Archives")
    }
}
