public import EsperluetteCore

/// Marker protocol for ``View`` types whose rendered root is valid WHATWG phrasing content
/// (such as typed anchor links ``SiteLink`` and ``SiteNavLink``), allowing them inside `<p>`,
/// `<span>`, and other phrasing containers while still preventing interactive nesting inside `<a>` or `<button>`.
public protocol HTMLPhrasingView: View {}
