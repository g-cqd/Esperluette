internal import EsperluetteCore
internal import Foundation

/// Single entry emitted in an RSS 2.0 or Atom 1.0 syndication feed.
public struct FeedItem: Sendable, Hashable {
    public var title: String
    public var url: String
    public var summary: String
    public var publishedDate: String?
    public var author: String?
    public var tags: [String]

    public init(
        title: String,
        url: String,
        summary: String = "",
        publishedDate: String? = nil,
        author: String? = nil,
        tags: [String] = []
    ) {
        (self.title, self.url, self.summary) = (title, url, summary)
        (self.publishedDate, self.author, self.tags) = (publishedDate, author, tags)
    }
}

/// Channel-level feed metadata shared by RSS 2.0 and Atom 1.0 rendering.
public struct FeedChannel: Sendable, Hashable {
    public let identity: SiteIdentity
    public let feedPath: String
    public let language: String

    public init(identity: SiteIdentity, feedPath: String, language: String = "en") {
        self.identity = identity
        self.feedPath = feedPath.hasPrefix("/") ? feedPath : "/\(feedPath)"
        self.language = language
    }

    public init(configuration: SiteConfiguration, feedPath: String) {
        self.init(identity: configuration.identity, feedPath: feedPath, language: configuration.defaultLocale.code)
    }

    var title: String { identity.title }
    var summary: String { identity.summary }
    var normalizedBase: String {
        identity.baseURL.hasSuffix("/") ? String(identity.baseURL.dropLast()) : identity.baseURL
    }
    var selfURL: String { "\(normalizedBase)\(feedPath)" }
}

/// Standards-compliant RSS 2.0 and Atom 1.0 XML feed generator.
public enum FeedGenerator {
    /// Emits an RSS 2.0 document with `atom:link rel="self"` for clean feed reader discovery.
    public static func renderRSS(channel: FeedChannel, items: [FeedItem]) -> String {
        var lines = [
            #"<?xml version="1.0" encoding="utf-8"?>"#,
            #"<rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom">"#,
            "  <channel>",
            "    <title>\(escapeXML(channel.title))</title>",
            "    <link>\(escapeXML(channel.normalizedBase))/</link>",
            "    <description>\(escapeXML(channel.summary))</description>",
            "    <language>\(escapeXML(channel.language))</language>",
            #"    <atom:link href="\#(escapeXML(channel.selfURL))" rel="self" type="application/rss+xml"/>"#
        ]
        for item in items {
            lines.append("    <item>")
            lines.append("      <title>\(escapeXML(item.title))</title>")
            lines.append("      <link>\(escapeXML(item.url))</link>")
            lines.append(#"      <guid isPermaLink="true">\#(escapeXML(item.url))</guid>"#)
            if !item.summary.isEmpty {
                lines.append("      <description>\(escapeXML(item.summary))</description>")
            }
            if let pub = item.publishedDate.flatMap(rfc822Date) {
                lines.append("      <pubDate>\(pub)</pubDate>")
            }
            for tag in item.tags {
                lines.append("      <category>\(escapeXML(tag))</category>")
            }
            lines.append("    </item>")
        }
        lines.append("  </channel>")
        lines.append("</rss>")
        return lines.joined(separator: "\n") + "\n"
    }

    /// Emits an RFC 4287 Atom 1.0 feed document.
    public static func renderAtom(channel: FeedChannel, items: [FeedItem]) -> String {
        let updated = items.compactMap(\.publishedDate).max().map(rfc3339Date) ?? "1970-01-01T00:00:00Z"
        var lines = [
            #"<?xml version="1.0" encoding="utf-8"?>"#,
            #"<feed xmlns="http://www.w3.org/2005/Atom">"#,
            "  <title>\(escapeXML(channel.title))</title>",
            "  <subtitle>\(escapeXML(channel.summary))</subtitle>",
            #"  <link href="\#(escapeXML(channel.normalizedBase))/"/>"#,
            #"  <link href="\#(escapeXML(channel.selfURL))" rel="self" type="application/atom+xml"/>"#,
            "  <id>\(escapeXML(channel.normalizedBase))/</id>",
            "  <updated>\(updated)</updated>"
        ]
        for item in items {
            let itemUpdated = item.publishedDate.map(rfc3339Date) ?? updated
            lines.append("  <entry>")
            lines.append("    <title>\(escapeXML(item.title))</title>")
            lines.append(#"    <link href="\#(escapeXML(item.url))"/>"#)
            lines.append("    <id>\(escapeXML(item.url))</id>")
            lines.append("    <updated>\(itemUpdated)</updated>")
            if !item.summary.isEmpty {
                lines.append("    <summary>\(escapeXML(item.summary))</summary>")
            }
            if let author = item.author, !author.isEmpty {
                lines.append("    <author><name>\(escapeXML(author))</name></author>")
            }
            for tag in item.tags {
                lines.append(#"    <category term="\#(escapeXML(tag))"/>"#)
            }
            lines.append("  </entry>")
        }
        lines.append("</feed>")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func rfc3339Date(_ isoDate: String) -> String {
        isoDate.contains("T") ? isoDate : "\(isoDate)T00:00:00Z"
    }

    private static func rfc822Date(_ isoDate: String) -> String? {
        let parts = isoDate.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        guard let date = comps.date else { return nil }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.string(from: date)
    }
}
