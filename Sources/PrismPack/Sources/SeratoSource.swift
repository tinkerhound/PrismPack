import Foundation

/// Serato DJ Lite and DJ Pro (beta 5, #14 and #15). Both share one bundle ID
/// (com.serato.seratodj), so each edition is found by its app's name and
/// path, never by bundle ID. Serato publishes updates only on its website:
/// the row opens the download page and never installs anything.
struct SeratoSource: UpdateSource {
    let id = "serato"
    let displayName = "Serato"

    struct Edition: Sendable, Equatable {
        /// The app's name, as its file and Info.plist call it.
        let name: String
        /// Install token, one per edition.
        let token: String
        let page: String
    }

    static let editions: [Edition] = [
        Edition(name: "Serato DJ Lite", token: "serato:lite", page: "https://serato.com/dj/lite/downloads"),
        Edition(name: "Serato DJ Pro", token: "serato:pro", page: "https://serato.com/dj/pro/downloads"),
    ]

    /// An edition's installed copy: its path and version.
    struct Copy: Equatable {
        let path: String
        let version: String
    }

    /// The installed copy of an edition, matched by its app's file name.
    /// With two copies, the newer one counts.
    static func copy(of edition: Edition, in apps: [AppFacts]) -> Copy? {
        let wanted = edition.name.lowercased()
        return apps.filter { $0.name.lowercased() == wanted }
        .max { compareVersions($0.version, $1.version) == .orderedAscending }
        .map { Copy(path: $0.path, version: $0.version) }
    }

    /// The latest version on an edition's download page, or nil when the
    /// page no longer says it the way it did (December 2026): "Serato DJ
    /// Pro 5.2.0 should be downloading automatically." and the Mac
    /// installer's file name "Serato DJ Pro 5.2.0.pkg". The newest one wins;
    /// older ones are the archive.
    static func latestVersion(in html: String, edition: Edition) -> String? {
        let name = NSRegularExpression.escapedPattern(for: edition.name)
        let patterns = [
            "\(name) ([0-9]+(?:\\.[0-9]+){1,3}) should be downloading",
            "\(name) ([0-9]+(?:\\.[0-9]+){1,3})\\.(?:pkg|dmg)\\b",
        ]
        let range = NSRange(html.startIndex..., in: html)
        var found: [String] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: html, range: range) {
                if let r = Range(match.range(at: 1), in: html) { found.append(String(html[r])) }
            }
        }
        return found.max { compareVersions($0, $1) == .orderedAscending }
    }

    /// The row for one edition, or nil when the copy is up to date.
    static func item(for edition: Edition, copy: Copy, latest: String) -> UpdateItem? {
        guard isNewerVersion(latest, than: copy.version) else { return nil }
        return UpdateItem(sourceID: "serato", name: edition.name,
                          installedVersion: copy.version, latestVersion: latest,
                          url: edition.page, caveat: "Opens Serato's download page.",
                          installToken: edition.token, scriptedInstall: false,
                          appPath: copy.path)
    }

    func detect() async throws -> [UpdateItem] {
        let apps = Adoption.installedApps()
        var items: [UpdateItem] = []
        var unreadable: [String] = []
        for edition in Self.editions {
            guard let copy = Self.copy(of: edition, in: apps),
                  let url = URL(string: edition.page) else { continue }
            let html: String?
            if let (data, response) = try? await Net.fetch(url),
               (response as? HTTPURLResponse)?.statusCode == 200 {
                html = String(data: data, encoding: .utf8)
            } else {
                html = nil
            }
            guard let html, let latest = Self.latestVersion(in: html, edition: edition) else {
                unreadable.append(edition.name)
                continue
            }
            if let item = Self.item(for: edition, copy: copy, latest: latest) { items.append(item) }
        }
        // A page that changed shows no row and an error, rather than a guess;
        // the other edition's row stays.
        if !unreadable.isEmpty {
            throw PartialDetection(items: items, message:
                "Couldn't read the latest version from Serato's download page for \(unreadable.joined(separator: " and ")).")
        }
        return items
    }

    func install(_ item: UpdateItem, progress: @escaping @Sendable (String) -> Void) async throws {
        throw PrismPackError.unsupported("\(item.name) updates from Serato's download page.")
    }
}
