import Foundation

/// Looks being tried out in the betas (Settings › Beta options). A release
/// shows no such section and always uses the defaults, whatever was chosen
/// in a beta before it.
enum BetaOptions {
    static let isAvailable = isAvailable(
        version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")

    static func isAvailable(version: String) -> Bool { version == "dev" || VersionParts(version).track > 0 }

    static let cardStyleKey = "betaCardStyle"
    static let letterIconKey = "betaLetterIcon"

    /// What to draw for a stored choice.
    static func resolve<Option: BetaOption>(_ stored: Option, available: Bool = isAvailable) -> Option {
        available ? stored : .standard
    }
}

protocol BetaOption { static var standard: Self { get } }

/// How Updates' cards look.
enum CardStyle: String, CaseIterable, BetaOption {
    case compact, square, picture
    static let standard = CardStyle.compact

    var label: String {
        switch self {
        case .compact: "Compact"
        case .square: "Square"
        case .picture: "Picture"
        }
    }

    /// The narrowest a card gets before the grid drops a column.
    var minimumWidth: CGFloat { self == .compact ? 205 : 150 }
}

/// The icon for an item that has none of its own.
enum LetterIcon: String, CaseIterable, BetaOption {
    /// Glass on Picture cards, where the card brings the colour; else colour.
    case automatic, colour, glass
    static let standard = LetterIcon.automatic

    var label: String {
        switch self {
        case .automatic: "Automatic"
        case .colour: "Colour"
        case .glass: "Glass"
        }
    }

    func isGlass(onPicture: Bool) -> Bool { self == .glass || (self == .automatic && onPicture) }

    /// The first letter or digit: "A" for "@angular/cli".
    static func letter(of name: String) -> String {
        name.first { $0.isLetter || $0.isNumber }.map { String($0).uppercased() } ?? "?"
    }
}
