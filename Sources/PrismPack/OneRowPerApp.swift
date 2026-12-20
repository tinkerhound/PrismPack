import Foundation

/// Beta 5, item 3 (#13): an app Homebrew manages is listed from Homebrew
/// only. DisplayLink was seen by Homebrew ("18,2026-12"), its Sparkle feed
/// (18.0.13) and a custom entry, and the versions never agree, so the Sparkle
/// and custom rows were false updates.
enum OneRowPerApp {
    /// The installed cask an app bundle belongs to.
    struct Owner: Equatable {
        let token: String
        /// An app (not pkg) cask that updates itself: plain `brew outdated`
        /// leaves it out and `--greedy` rows are pkg casks only, so the app's
        /// own Sparkle feed stays its updater unless Homebrew lists it.
        let updatesItself: Bool
    }

    /// Sources whose row gives way to Homebrew's for the same app.
    static let yielding: Set<String> = ["sparkle", "custom"]

    /// The key an item is matched by: its bundle's file name, else its name.
    static func key(for item: UpdateItem) -> String {
        let file = item.appPath.map { ($0 as NSString).lastPathComponent } ?? item.name + ".app"
        return file.lowercased()
    }

    static func key(forApp app: String) -> String {
        ((app as NSString).lastPathComponent).lowercased()
    }

    /// Drops Sparkle and custom rows for apps an installed cask manages.
    /// PrismPack's own row is never dropped (it updates through Sparkle).
    static func filter(_ items: [UpdateItem], owners: [String: Owner]) -> [UpdateItem] {
        let listed = Set(items.filter { $0.sourceID == "homebrew" && $0.installToken.hasPrefix("cask:") }
            .map { String($0.installToken.dropFirst("cask:".count)) })
        return items.filter { item in
            guard yielding.contains(item.sourceID), item.installToken != SparkleSource.selfUpdateToken,
                  let owner = owners[key(for: item)] else { return true }
            return owner.updatesItself && !listed.contains(owner.token)
        }
    }

    /// App file name (lowercased) → its cask. Pkg casks are resolved only
    /// when a Sparkle or custom row is left unmatched, since that can call
    /// pkgutil.
    static func owners(records: [Duplicates.CaskRecord], items: [UpdateItem]) async -> [String: Owner] {
        var owners: [String: Owner] = [:]
        for r in records where !r.isPkg {
            for app in r.apps { owners[key(forApp: app)] = Owner(token: r.token, updatesItself: r.autoUpdates) }
        }
        let open = items.filter { yielding.contains($0.sourceID) && owners[key(for: $0)] == nil }
        guard !open.isEmpty else { return owners }
        for r in records where r.isPkg {
            var app = GreedyCasks.locate(deletePaths: r.deletePaths, names: r.names)
            if app == nil, !r.receipts.isEmpty { app = await GreedyCasks.appFromReceipts(r.receipts) }
            if let app { owners[key(forApp: app)] = Owner(token: r.token, updatesItself: false) }
        }
        return owners
    }
}
