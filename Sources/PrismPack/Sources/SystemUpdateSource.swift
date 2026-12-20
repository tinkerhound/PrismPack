import Foundation

struct SystemUpdateSource: UpdateSource {
    let id = "macos"
    let displayName = "macOS"

    func detect() async throws -> [UpdateItem] {
        // softwareupdate has no JSON output; parse the classic text format:
        //   * Label: macOS Tahoe 27.1-26B123
        //       Title: macOS Tahoe 27.1, Version: 27.1, Size: ..., Recommended: YES, Action: restart,
        let result = try await Shell.run("/usr/sbin/softwareupdate", ["-l", "--no-scan"])
        // A full scan is slow; try the cached list first, fall back to a scan if empty.
        var text = result.combined
        if !text.contains("* Label:") && !text.contains("No new software available") {
            let scanned = try await Shell.run("/usr/sbin/softwareupdate", ["-l"])
            text = scanned.combined
        }
        if text.contains("No new software available") { return [] }

        var items: [UpdateItem] = []
        var currentLabel: String? = nil
        for rawLine in text.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("* Label:") {
                currentLabel = line.replacingOccurrences(of: "* Label:", with: "").trimmingCharacters(in: .whitespaces)
            } else if let label = currentLabel, line.hasPrefix("Title:") {
                let fields = Self.fields(of: line)
                let title = fields["Title"].flatMap { $0.isEmpty ? nil : $0 } ?? label
                let version = fields["Version"] ?? ""
                let restart = fields["Action"]?.lowercased().contains("restart") ?? false
                let latest = version.isEmpty ? label : version
                var installed = Self.currentOSVersion
                var shown = latest
                var appPath: String?
                if Self.isMacOS(title: title, label: label) {
                    (installed, shown) = Self.withBuilds(installed: installed, installedBuild: Self.currentOSBuild,
                                                         latest: latest, label: label)
                } else if let app = AppLocator.find(named: title), let own = GreedyCasks.versions(of: app).short {
                    // An app Apple ships here (SF Symbols): its own version,
                    // and its path, so its cask's row (if any) is the one kept.
                    guard isNewerVersion(latest, than: own) else { currentLabel = nil; continue }
                    installed = own
                    appPath = app
                }
                // macOS installs are handed to System Settings rather than run
                // with `softwareupdate -i`: Settings handles the download,
                // restart scheduling and progress, and is the supported path.
                items.append(UpdateItem(sourceID: id, name: title,
                                        installedVersion: installed,
                                        latestVersion: shown,
                                        url: Self.settingsURL,
                                        caveat: restart
                                            ? "Requires a restart. Opens Software Update in System Settings to install."
                                            : "Opens Software Update in System Settings to install.",
                                        installToken: label,
                                        scriptedInstall: false,
                                        appPath: appPath))
                currentLabel = nil
            }
        }
        return items
    }

    /// Splits a `Title: …, Version: …, Size: …` line. Fields are cut only at
    /// a comma followed by a known key, so a title that itself contains a
    /// comma ("Safari 18.1, for macOS") stays whole.
    static func fields(of line: String) -> [String: String] {
        let keys = ["Title", "Version", "Size", "Recommended", "Action"]
        let pattern = "(?:^|,)\\s*(" + keys.joined(separator: "|") + "):"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [:] }
        let ns = line as NSString
        let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
        var result: [String: String] = [:]
        for (i, match) in matches.enumerated() {
            let key = ns.substring(with: match.range(at: 1))
            let start = match.range.location + match.range.length
            let end = i + 1 < matches.count ? matches[i + 1].range.location : ns.length
            var value = ns.substring(with: NSRange(location: start, length: end - start))
                .trimmingCharacters(in: .whitespaces)
            if value.hasSuffix(",") { value = String(value.dropLast()).trimmingCharacters(in: .whitespaces) }
            result[key] = value
        }
        return result
    }

    static func isMacOS(title: String, label: String) -> Bool {
        title.hasPrefix("macOS") || label.hasPrefix("macOS")
    }

    /// When the installed and offered versions read the same (one 27.4
    /// beta to the next), both get their build: "27.4 (26D5030a)". The
    /// offered build ends the label ("macOS 27.4 Beta-26D5036g").
    static func withBuilds(installed: String, installedBuild: String?, latest: String,
                           label: String) -> (installed: String, latest: String) {
        guard installed == latest, let installedBuild,
              let build = label.split(separator: "-").last.map(String.init),
              build.range(of: #"^\d+[A-Z]\d+[a-z]?$"#, options: .regularExpression) != nil,
              build != installedBuild
        else { return (installed, latest) }
        return ("\(installed) (\(installedBuild))", "\(latest) (\(build))")
    }

    /// The running build, e.g. "26D5030a", from "Version 27.4 (Build 26D5030a)".
    private static var currentOSBuild: String? {
        let text = ProcessInfo.processInfo.operatingSystemVersionString
        guard let range = text.range(of: #"Build ([0-9A-Za-z]+)"#, options: .regularExpression) else { return nil }
        return String(text[range].dropFirst("Build ".count))
    }

    /// System Settings → General → Software Update.
    static let settingsURL = "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"

    /// The running macOS version, so rows read "27.1 → 27.2" rather than a
    /// placeholder.
    private static var currentOSVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.patchVersion > 0
            ? "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
            : "\(v.majorVersion).\(v.minorVersion)"
    }

    /// Never reached: macOS rows aren't scripted (they open System Settings,
    /// which handles the download, restart and progress).
    func install(_ item: UpdateItem, progress: @escaping @Sendable (String) -> Void) async throws {
        throw PrismPackError.commandFailed(
            "softwareupdate", output: "macOS updates install from Software Update in System Settings.")
    }
}
