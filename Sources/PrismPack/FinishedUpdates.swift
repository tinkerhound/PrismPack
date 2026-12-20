import Foundation

/// Beta 5, item 1: a finished update leaves the list without a recheck. The
/// version on disk decides; when versions can't be compared safely, the row
/// waits for the next check.
enum FinishedUpdates {
    /// Plain versions only (1.2.3, 1.0.0-beta.4). Homebrew's comma versions,
    /// hashes and dates with letters are not compared.
    static func isPlain(_ version: String) -> Bool {
        version.range(of: #"^\d+(\.\d+)*(-?(alpha|beta|rc)[.-]?\d*)?$"#,
                      options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The version on disk moved past the row's installed version and reached
    /// the one it offers.
    static func isFinished(_ item: UpdateItem, onDisk: String?) -> Bool {
        guard let onDisk, [onDisk, item.installedVersion, item.latestVersion].allSatisfy(isPlain) else { return false }
        return compareVersions(onDisk, item.installedVersion) == .orderedDescending
            && compareVersions(onDisk, item.latestVersion) != .orderedAscending
    }

    /// PrismPack's own row, once the running version is at least the offered one.
    static func isOwnFinished(_ item: UpdateItem, running: String) -> Bool {
        item.installToken == SparkleSource.selfUpdateToken
            && isPlain(running) && isPlain(item.latestVersion)
            && compareVersions(running, item.latestVersion) != .orderedAscending
    }

    /// Rows whose installed version was read from the app itself. Others would
    /// come straight back at the next check: Homebrew goes by its own record
    /// unless the cask updates itself.
    static func canCompare(_ item: UpdateItem, selfUpdatingCasks: Set<String>) -> Bool {
        guard item.appPath != nil, item.installToken != SparkleSource.selfUpdateToken else { return false }
        switch item.sourceID {
        case "sparkle", "mas", "caskOracle": return true
        case "homebrew":
            return item.installToken.hasPrefix("cask:")
                && selfUpdatingCasks.contains(String(item.installToken.dropFirst("cask:".count)))
        default: return false
        }
    }

    /// After an install that reported success: the app is provably still the
    /// old version.
    static func didNotChange(_ item: UpdateItem, onDisk: String?) -> Bool {
        guard let onDisk, isPlain(onDisk), isPlain(item.latestVersion) else { return false }
        return onDisk == item.installedVersion
            && compareVersions(onDisk, item.latestVersion) == .orderedAscending
    }

    /// Throws when an install finished but left the old version in place.
    static func verify(_ item: UpdateItem) throws {
        let onDisk = UpdateController.versionOnDisk(item.appPath)
        if didNotChange(item, onDisk: onDisk) {
            throw VersionUnchanged(name: item.name, version: item.installedVersion)
        }
    }

    static func entry(for item: UpdateItem, onDisk: String) -> ActivityEntry {
        let how = "Updated outside PrismPack"
        return ActivityEntry(kind: .updated, title: "\(item.name) \(item.installedVersion) to \(onDisk)",
                             detail: how, itemID: item.id, sourceID: item.sourceID,
                             fromVersion: item.installedVersion, toVersion: onDisk, how: how,
                             appPath: item.appPath, versionAfter: onDisk)
    }
}

struct VersionUnchanged: LocalizedError {
    let name: String
    let version: String
    var errorDescription: String? { "The update finished, but \(name) is still version \(version)." }
}
