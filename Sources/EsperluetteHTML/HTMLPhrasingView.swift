public import EsperluetteCore

/// Marker protocol for ``View`` types whose rendered root is valid WHATWG phrasing content
/// (such as typed anchor links ``SiteLink`` and ``SiteNavLink``), allowing them inside `<p>`,
/// `<span>`, and other phrasing containers while still preventing interactive nesting inside `<a>` or `<button>`.
public protocol HTMLPhrasingView: View {}

/// Marker protocol for non-interactive phrasing ``View`` types (such as ``LiveText`` and
/// ``ShellHole``) that are safe even inside interactive elements like `<a>` and `<button>`.
public protocol HTMLInteractiveSafeView: HTMLPhrasingView {}
