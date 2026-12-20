internal import EsperluetteCore

extension SiteBuilder {
    static func resolveRedirects(
        pages: [SitePageEntry],
        config: SiteBuildConfig,
        findings: inout [AuditFinding]
    ) -> [RedirectRule] {
        var canonicalPaths: Set<String> = []
        for entry in pages {
            let norm = RoutePath.normalize(entry.route.path)
            if !canonicalPaths.insert(norm).inserted {
                findings.append(
                    AuditFinding(
                        severity: .error,
                        path: entry.route.path,
                        rule: "route.duplicate",
                        message: "Duplicate canonical route emitted for '\(entry.route.path)'"
                    )
                )
            }
        }

        var merged: [RedirectRule] =
            config.urlStyle == .trailingSlash
            ? config.redirects.map { rule in
                guard !rule.to.hasPrefix("http://") && !rule.to.hasPrefix("https://") else { return rule }
                return RedirectRule(
                    from: rule.from,
                    to: RoutePath.format(rule.to, style: .trailingSlash),
                    status: rule.status
                )
            }
            : config.redirects
        var targetBySource: [String: String] = [:]
        for rule in config.redirects {
            targetBySource[RoutePath.normalize(rule.from)] = rule.to
        }

        for entry in pages where !entry.pageKind.isError {
            let aliasCtx = RouteAliasContext(
                basePath: entry.route.basePath,
                path: entry.route.path,
                locale: entry.route.locale,
                defaultLocale: entry.route.defaultLocale,
                supportedLocales: config.supportedLocales,
                localePrefixStrategy: config.localePrefixStrategy,
                isLocalized: entry.isLocalized,
                declaredAliases: entry.aliases,
                ancestors: entry.route.ancestors,
                relativeSegment: entry.relativeSegment
            )
            var rawAliases = entry.aliases
            for generator in config.aliasGenerators {
                rawAliases.append(contentsOf: generator.generate(aliasCtx))
            }

            let expanded = expandAliases(
                rawAliases,
                for: entry,
                supportedLocales: config.supportedLocales,
                strategy: config.localePrefixStrategy
            )
            for candidate in expanded {
                let normFrom = RoutePath.normalize(candidate.from)
                let normTo = RoutePath.normalize(candidate.to)
                guard normFrom != normTo, !canonicalPaths.contains(normFrom) else { continue }
                if let existing = targetBySource[normFrom] {
                    if RoutePath.normalize(existing) != normTo {
                        findings.append(
                            AuditFinding(
                                severity: .error,
                                path: candidate.from,
                                rule: "route.aliasConflict",
                                message:
                                    "Alias '\(candidate.from)' maps to both '\(existing)' and '\(candidate.to)'"
                            )
                        )
                    }
                    continue
                }
                targetBySource[normFrom] = candidate.to
                merged.append(candidate)
            }
        }
        return merged
    }

    private static func expandAliases(
        _ aliases: [RouteAlias],
        for entry: SitePageEntry,
        supportedLocales: [LocaleIdentifier],
        strategy: LocalePrefixStrategy
    ) -> [RedirectRule] {
        var rules: [RedirectRule] = []
        let target = entry.route.path
        let isDefault = entry.route.locale == entry.route.defaultLocale
        let isMultilingual = supportedLocales.count > 1

        for alias in aliases {
            if entry.isLocalized && alias.localized {
                let localizedSource = RouteContext.localizedPath(
                    alias.path,
                    locale: entry.route.locale,
                    defaultLocale: entry.route.defaultLocale,
                    strategy: strategy
                )
                rules.append(RedirectRule(from: localizedSource, to: target, status: alias.status))
                if strategy == .omitDefault && isMultilingual && isDefault {
                    let prefixed = RoutePath.prefixed(alias.path, locale: entry.route.defaultLocale)
                    rules.append(RedirectRule(from: prefixed, to: target, status: alias.status))
                }
            } else if !entry.isLocalized || isDefault {
                rules.append(RedirectRule(from: alias.path, to: target, status: alias.status))
                if !entry.isLocalized && alias.localized && isMultilingual {
                    for prefixedAlias in RoutePath.localePrefixAliases(
                        for: alias.path,
                        locales: supportedLocales,
                        status: alias.status
                    ) {
                        rules.append(RedirectRule(from: prefixedAlias.path, to: target, status: prefixedAlias.status))
                    }
                }
            }
        }
        return rules
    }
}
