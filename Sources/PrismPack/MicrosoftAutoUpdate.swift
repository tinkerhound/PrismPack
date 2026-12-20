import Foundation

/// Microsoft AutoUpdate (MAU) also installs updates for Microsoft apps, so it
/// can fight with Homebrew updates. Settings shows how it is set and offers a
/// button to set it to Manual. Nothing here runs unless the user clicks.
/// Values from learn.microsoft.com/en-us/microsoft-365-apps/mac/mau-preferences.
enum MicrosoftAutoUpdate {
    static let appPath = "/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app"
    static let domain = "com.microsoft.autoupdate2" as CFString
    static let key = "HowToCheck" as CFString

    enum Mode: String, CaseIterable {
        case automaticDownload = "AutomaticDownload"
        case automaticCheck = "AutomaticCheck"
        case manual = "Manual"

        /// A missing or unknown value means Microsoft's default.
        init(value: Any?) {
            self = (value as? String).flatMap(Mode.init(rawValue:)) ?? .automaticDownload
        }

        var title: String {
            switch self {
            case .automaticDownload: return "Installs updates on its own"
            case .automaticCheck: return "Checks for updates, you start them"
            case .manual: return "Manual"
            }
        }
    }

    struct State: Equatable {
        var mode: Mode
        /// A value is stored, so "Put Back to Default" has something to remove.
        var hasValue: Bool
        /// Set by a management profile: user values are ignored.
        var forced: Bool

        init(value: Any?, forced: Bool) {
            mode = Mode(value: value)
            hasValue = value != nil
            self.forced = forced
        }

        var canSetManual: Bool { !forced && mode != .manual }
        var canReset: Bool { !forced && hasValue }
    }

    static var isInstalled: Bool { FileManager.default.fileExists(atPath: appPath) }

    static func read() -> State {
        CFPreferencesAppSynchronize(domain)
        return State(value: CFPreferencesCopyAppValue(key, domain),
                     forced: CFPreferencesAppValueIsForced(key, domain))
    }

    /// Whether the value read back after a write is the one asked for
    /// (nil = back to default, so nothing stored).
    static func took(wanted: Mode?, readBack: State) -> Bool {
        guard let wanted else { return !readBack.hasValue }
        return readBack.hasValue && readBack.mode == wanted
    }

    /// Writes the user value (nil removes it), then reads it back. Returns
    /// whether it took. Only called from the Settings buttons.
    @discardableResult
    static func set(_ mode: Mode?) -> Bool {
        CFPreferencesSetAppValue(key, mode?.rawValue as CFString?, domain)
        CFPreferencesAppSynchronize(domain)
        return took(wanted: mode, readBack: read())
    }
}
