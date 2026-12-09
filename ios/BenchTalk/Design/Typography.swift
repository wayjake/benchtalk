import SwiftUI

// Type, from the native UI drafts' build notes. Barlow Semi Condensed Bold for
// display, Geist for everything else, both bundled (OFL, licences beside them
// in Resources/Fonts). Every size scales with the reader's Text Size through
// `relativeTo`. Sizes are the web's at an iPhone's default (17pt body), which
// is what families already see in the installed web app.

enum FontName {
    static let display = "BarlowSemiCondensed-Bold"
    static let regular = "Geist-Regular"
    static let semibold = "Geist-SemiBold"
    static let all = [display, regular, semibold]
}

extension Font {
    /// Screen titles: "Sign in", "Hi, Sam".
    static let btDisplay = Font.custom(FontName.display, size: 38, relativeTo: .largeTitle)
    /// Running text.
    static let btBody = Font.custom(FontName.regular, size: 17, relativeTo: .body)
    /// A card's title: "vs Valley United", "Thursday, December 10".
    static let btTitle = Font.custom(FontName.semibold, size: 19, relativeTo: .title3)
    /// The date in a date tile.
    static let btTileDay = Font.custom(FontName.semibold, size: 22, relativeTo: .title2)
    /// Row titles, button labels.
    static let btBodyStrong = Font.custom(FontName.semibold, size: 17, relativeTo: .headline)
    /// Field labels, section headings.
    static let btLabel = Font.custom(FontName.semibold, size: 15, relativeTo: .subheadline)
    /// Secondary lines.
    static let btSmall = Font.custom(FontName.regular, size: 15, relativeTo: .subheadline)
    /// Chips and footnotes. Never smaller.
    static let btCaption = Font.custom(FontName.semibold, size: 13, relativeTo: .caption)

    static func btWordmark(_ size: CGFloat) -> Font {
        .custom(FontName.display, size: size, relativeTo: .title2)
    }
}
