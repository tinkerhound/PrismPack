import Foundation

/// Beta 5, item 2 (#12): Homebrew installer apps that update themselves.
/// `brew outdated` leaves out casks that update themselves; `--greedy` lists
/// them all, including ones whose app is long gone (Homebrew keeps the record).
/// A pkg cask from that extra list is offered only when its app is found and
/// is provably older. No app, or versions that can't be compared: not listed.
enum GreedyCasks {
    /// Numbers only (157, 20062, 7.2.1.88329).
    static func isNumeric(_ s: String) -> Bool {
        s.range(of: #"^\d+(\.\d+)*$"#, options: .regularExpression) != nil
    }

    /// The installed version to show when the app is provably older than the
    /// cask's version, else nil. A cask version "27.3,157" is version 27.3,
    /// build 157. Builds decide when both sides have numeric ones (Synology
    /// Drive's app says 8.2.0 while its cask says 4.2.1; the builds agree on
    /// the order). Otherwise the app's version is compared with the cask's,
    /// both plain; an app whose version isn't plain ("7.2.1 (88329)") is
    /// compared by its build when that is a dotted version.
    static func installedIfOlder(cask: String, short: String?, build: String?) -> String? {
        let parts = cask.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        let caskShort = parts[0]
        let caskBuild = parts.count > 1 ? parts[1] : nil
        if let caskBuild, isNumeric(caskBuild), let build, isNumeric(build) {
            guard compareVersions(build, caskBuild) == .orderedAscending else { return nil }
            return short.map { "\($0),\(build)" } ?? build
        }
        let app: String?
        if let short, FinishedUpdates.isPlain(short) {
            app = short
        } else if let build, build.contains("."), isNumeric(build) {
            app = build
        } else {
            app = nil
        }
        guard let app, FinishedUpdates.isPlain(caskShort),
              compareVersions(app, caskShort) == .orderedAscending else { return nil }
        return app
    }

    /// Where the cask's app is: the uninstall stanza's .app path, then an app
    /// named after the cask. The caller then tries the pkg receipt
    /// (`appFromReceipts`), which needs pkgutil.
    static func locate(deletePaths: [String], names: [String],
                       exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
                       named: (String) -> String? = AppLocator.find(named:)) -> String? {
        if let hit = deletePaths.first(where: { isAppInRoots($0) && exists($0) }) { return hit }
        return names.lazy.compactMap(named).first
    }

    /// A .app directly in /Applications or ~/Applications.
    static func isAppInRoots(_ path: String, roots: [String] = AppFolders.roots) -> Bool {
        path.hasSuffix(".app") && roots.contains((path as NSString).deletingLastPathComponent)
    }

    /// The one top-level app a receipt lists. `base` is the receipt's volume
    /// and install location; more than one app found means unclear.
    static func receiptApp(files: [String], base: String, roots: [String] = AppFolders.roots,
                           exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> String? {
        let root = base.hasSuffix("/") ? base : base + "/"
        let apps = Set(files.map { root + $0 }.filter { isAppInRoots($0, roots: roots) && exists($0) })
        return apps.count == 1 ? apps.first : nil
    }

    /// Asks pkgutil for the app the cask's receipts installed. Patterns are
    /// the uninstall stanza's `pkgutil` entries, which Homebrew treats as
    /// regular expressions too.
    static func appFromReceipts(_ patterns: [String]) async -> String? {
        let pkgutil = "/usr/sbin/pkgutil"
        var found: Set<String> = []
        for pattern in patterns {
            guard let ids = try? await Shell.run(pkgutil, ["--pkgs=\(pattern)"]), ids.status == 0 else { continue }
            for id in ids.stdout.split(separator: "\n").map(String.init) where !id.isEmpty {
                guard let info = try? await Shell.run(pkgutil, ["--pkg-info-plist", id]), info.status == 0,
                      let plist = try? PropertyListSerialization.propertyList(
                        from: Data(info.stdout.utf8), format: nil) as? [String: Any],
                      let files = try? await Shell.run(pkgutil, ["--files", id]), files.status == 0
                else { continue }
                let volume = plist["volume"] as? String ?? "/"
                let location = plist["install-location"] as? String ?? ""
                let base = (volume as NSString).appendingPathComponent(location)
                if let app = receiptApp(files: files.stdout.split(separator: "\n").map(String.init), base: base) {
                    found.insert(app)
                }
            }
        }
        return found.count == 1 ? found.first : nil
    }

    /// The app's version and build, read from its Info.plist.
    static func versions(of app: String) -> (short: String?, build: String?) {
        let file = NSDictionary(contentsOf: URL(fileURLWithPath: app).appendingPathComponent("Contents/Info.plist"))
        let info = file as? [String: Any] ?? [:]
        return (info["CFBundleShortVersionString"] as? String, info["CFBundleVersion"] as? String)
    }
}
