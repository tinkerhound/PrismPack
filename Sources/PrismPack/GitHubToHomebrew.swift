import Foundation

/// GitHub releases to Homebrew (#19). For an app linked to its GitHub
/// releases, looks for a cask in Homebrew's main list, then in the same
/// owner's `homebrew-tap` repository. A tap's cask is accepted only when
/// every download it names comes from the linked repository. The switch
/// itself is an Adopter job (`github:<cask>|<app path>`), only ever from a
/// click, and replaces the app like "Move to Homebrew…" does.
enum GitHubToHomebrew {
    /// What Homebrew can offer instead of the GitHub link.
    struct Offer: Hashable {
        /// `token` for the main list, `owner/tap/token` for a tap.
        let cask: String
        /// `owner/tap` when the cask comes from the maker's own tap.
        var tap: String? { GitHubToHomebrew.split(cask)?.tap }
        /// Homebrew already installed it from that tap (the user did, say):
        /// only the GitHub link is left to remove.
        var managed = false
    }

    /// The tap Homebrew's install receipt names (`source.tap`), if any.
    static func receiptTap(_ json: Data) -> String? {
        ((try? JSONSerialization.jsonObject(with: json) as? [String: Any])?["source"] as? [String: Any])?["tap"] as? String
    }

    /// The tap an installed cask came from, from its Caskroom receipt.
    static func installedTap(_ token: String) -> String? {
        guard Adopter.validToken(token) else { return nil }
        for root in ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"] {
            if let data = FileManager.default.contents(atPath: "\(root)/\(token)/.metadata/INSTALL_RECEIPT.json") {
                return receiptTap(data)
            }
        }
        return nil
    }

    // MARK: Names (pure)

    /// A fully qualified tap cask, `owner/tap/token`. Passed to brew as one
    /// argument (never through a shell), and strict anyway: lowercase
    /// letters, digits and a few marks; every part starts with a letter or
    /// digit, so nothing can read as a flag or a `..` path.
    static func validTapCask(_ full: String) -> Bool {
        full.wholeMatch(of: #/[a-z0-9][a-z0-9-]{0,38}\/[a-z0-9][a-z0-9_-]{0,63}\/[a-z0-9][a-z0-9@+_-]*(\.[a-z0-9@+_-]+)*/#) != nil
    }

    /// `owner/tap` and the short token of a tap cask; nil for anything else.
    static func split(_ full: String) -> (tap: String, name: String)? {
        guard validTapCask(full) else { return nil }
        let parts = full.split(separator: "/").map(String.init)
        return (parts[0] + "/" + parts[1], parts[2])
    }

    /// The name Homebrew files it under (its Caskroom folder): the short token.
    static func shortToken(_ cask: String) -> String { split(cask)?.name ?? cask }

    /// The tap name for a linked repo's owner: `owner/tap` (repo `homebrew-tap`).
    static func tapName(forRepo repo: String) -> String? {
        guard let owner = repo.split(separator: "/").first.map({ $0.lowercased() }),
              owner.wholeMatch(of: #/[a-z0-9][a-z0-9-]{0,38}/#) != nil else { return nil }
        return owner + "/tap"
    }

    // MARK: The cask file (pure)

    struct TapCask: Equatable {
        let token: String
        /// Every `url "…"` outside `livecheck` blocks (one per arch, maybe).
        let urls: [String]
        /// `app "X.app"` stanzas.
        let apps: [String]
        let pkg: Bool
    }

    /// Reads the parts that matter from a cask's Ruby, without running it.
    static func parseCask(_ ruby: String) -> TapCask? {
        var token: String?
        var urls: [String] = [], apps: [String] = []
        var pkg = false
        var livecheckIndent: Int?
        for raw in ruby.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let indent = line.prefix { $0 == " " }.count
            if let open = livecheckIndent {
                if trimmed == "end", indent <= open { livecheckIndent = nil }
                continue
            }
            if trimmed.hasPrefix("livecheck do") { livecheckIndent = indent; continue }
            if token == nil, let m = trimmed.firstMatch(of: #/^cask\s+"([^"]+)"\s+do/#) { token = String(m.1) }
            if let m = trimmed.firstMatch(of: #/^url\s+"([^"]+)"/#) { urls.append(String(m.1)) }
            // A url Homebrew builds in Ruby (not a plain string) can't be checked.
            else if trimmed.hasPrefix("url ") || trimmed == "url" { urls.append("") }
            if let m = trimmed.firstMatch(of: #/^app\s+"([^"]+)"/#) { apps.append(String(m.1)) }
            if trimmed.hasPrefix("pkg ") { pkg = true }
        }
        guard let token else { return nil }
        return TapCask(token: token, urls: urls, apps: apps, pkg: pkg)
    }

    /// True when `url` downloads a release asset of `repo` ("owner/name").
    /// Only the literal start counts: `#{version}` may follow, never precede.
    static func downloadsFrom(repo: String, url: String) -> Bool {
        let parts = repo.split(separator: "/")
        guard parts.count == 2,
              parts.allSatisfy({ $0.wholeMatch(of: #/[A-Za-z0-9._-]+/#) != nil }) else { return false }
        let prefix = "https://github.com/\(parts[0])/\(parts[1])/releases/download/".lowercased()
        let lower = url.lowercased()
        guard lower.hasPrefix(prefix) else { return false }
        // Nothing that climbs out of the repository's downloads.
        return !lower.contains("/../") && !lower.contains("@") && lower.count > prefix.count
    }

    /// A tap cask is accepted only when it has downloads and every one comes
    /// from the linked repo, it installs this app by its file name, it isn't
    /// a pkg installer, and its token is one PrismPack will pass to brew.
    static func accepts(_ cask: TapCask, repo: String, appFile: String) -> Bool {
        guard let tap = tapName(forRepo: repo), validTapCask("\(tap)/\(cask.token)"),
              !cask.pkg, !cask.urls.isEmpty,
              cask.urls.allSatisfy({ downloadsFrom(repo: repo, url: $0) }) else { return false }
        return cask.apps.contains { $0.caseInsensitiveCompare(appFile) == .orderedSame }
    }

    /// Main list: a cask from homebrew/cask that installs this app's file.
    static func mainListMatch(_ casks: [CaskIndex.CaskInfo], appFile: String) -> String? {
        casks.first { cask in
            (cask.tap == nil || cask.tap == "homebrew/cask") && !CaskIndex.isPrerelease(cask.token)
                && !cask.pkg && Adopter.validToken(cask.token)
                && cask.apps.contains { $0.caseInsensitiveCompare(appFile) == .orderedSame }
        }?.token
    }

    // MARK: Looking (network, only when the app's pop-up is open)

    @MainActor private static var found: [String: Offer?] = [:]

    /// The offer for a linked app, looked up once per launch.
    @MainActor static func offer(for app: GitHubApp) async -> Offer? {
        let key = app.repo.lowercased() + "|" + app.appPath
        if let known = found[key] { return known }
        var offer = await look(for: app)
        // Homebrew already holds a record of it: installing would refuse.
        // Installed from the same tap (which passed the repo rule), only
        // the link is left to remove; any other record, nothing is offered.
        if let cask = offer?.cask, ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"]
            .contains(where: { FileManager.default.fileExists(atPath: "\($0)/\(shortToken(cask))") }) {
            if let tap = offer?.tap, installedTap(shortToken(cask))?.lowercased() == tap { offer?.managed = true } else { offer = nil }
        }
        found[key] = offer
        return offer
    }

    private static func look(for app: GitHubApp) async -> Offer? {
        if HomebrewSource.isUnavailable() { return nil }
        let appFile = (app.appPath as NSString).lastPathComponent
        if let casks = try? await CaskIndex.load(), let token = mainListMatch(casks, appFile: appFile) {
            return Offer(cask: token)
        }
        guard let tap = tapName(forRepo: app.repo) else { return nil }
        let owner = String(tap.dropLast(4))
        guard let list = URL(string: "https://api.github.com/repos/\(owner)/homebrew-tap/contents/Casks"),
              let (data, response) = try? await Net.fetch(list),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let files = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        let tokens = files.compactMap { $0["name"] as? String }
            .filter { $0.hasSuffix(".rb") }.map { String($0.dropLast(3)) }
            .filter { validTapCask("\(tap)/\($0)") }
        // Likely names first (the app's or the repo's); a small tap is read whole.
        let squash = { (s: String) in s.lowercased().filter { $0.isLetter || $0.isNumber } }
        let wanted = [squash((appFile as NSString).deletingPathExtension),
                      squash(String(app.repo.split(separator: "/").last ?? ""))]
        let likely = tokens.filter { wanted.contains(squash($0)) }
        let toRead = likely.isEmpty ? (tokens.count <= 10 ? tokens : []) : likely
        for token in toRead {
            // Built from checked parts, never from a URL the answer gave.
            guard let raw = URL(string: "https://raw.githubusercontent.com/\(owner)/homebrew-tap/HEAD/Casks/\(token).rb"),
                  let (body, reply) = try? await Net.fetch(raw),
                  (reply as? HTTPURLResponse)?.statusCode == 200,
                  let cask = parseCask(String(decoding: body, as: UTF8.self)),
                  cask.token == token, accepts(cask, repo: app.repo, appFile: appFile) else { continue }
            return Offer(cask: "\(tap)/\(token)")
        }
        return nil
    }
}
