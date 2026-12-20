import Foundation
import Testing
@testable import PrismPack

struct FinishedUpdatesTests {
    private func row(_ from: String, _ to: String, source: String = "sparkle", token: String = "/x.app") -> UpdateItem {
        UpdateItem(sourceID: source, name: "Demo", installedVersion: from, latestVersion: to,
                   installToken: token, appPath: "/x.app")
    }

    @Test func finishedOnlyWhenTheDiskReachedTheOffer() {
        #expect(FinishedUpdates.isFinished(row("1.0", "1.1"), onDisk: "1.1"))
        #expect(FinishedUpdates.isFinished(row("1.0", "1.1"), onDisk: "1.2"))
        #expect(!FinishedUpdates.isFinished(row("1.0", "1.2"), onDisk: "1.1"))
        #expect(!FinishedUpdates.isFinished(row("1.0", "1.1"), onDisk: "1.0"))
        #expect(!FinishedUpdates.isFinished(row("1.0", "1.1"), onDisk: nil))
    }

    @Test func unclearVersionsWait() {
        #expect(!FinishedUpdates.isFinished(row("18,2026-11", "18,2026-12"), onDisk: "18.0.13"))
        #expect(!FinishedUpdates.isFinished(row("1.0", "1.1-abc123f"), onDisk: "1.1"))
        #expect(FinishedUpdates.isPlain("1.0.0-beta.4"))
        #expect(!FinishedUpdates.isPlain("dev"))
    }

    @Test func ownRowLeavesWhenRunningTheOffer() {
        let own = row("1.0.0-beta.3", "1.0.0-beta.4", token: SparkleSource.selfUpdateToken)
        #expect(FinishedUpdates.isOwnFinished(own, running: "1.0.0-beta.4"))
        #expect(FinishedUpdates.isOwnFinished(own, running: "1.0.0"))
        #expect(!FinishedUpdates.isOwnFinished(own, running: "1.0.0-beta.3"))
        #expect(!FinishedUpdates.isOwnFinished(own, running: "dev"))
        #expect(!FinishedUpdates.isOwnFinished(row("1", "2"), running: "3"))
    }

    @Test func homebrewIsComparedOnlyForSelfUpdatingCasks() {
        let cask = row("1", "2", source: "homebrew", token: "cask:demo")
        #expect(FinishedUpdates.canCompare(cask, selfUpdatingCasks: ["demo"]))
        #expect(!FinishedUpdates.canCompare(cask, selfUpdatingCasks: []))
        #expect(FinishedUpdates.canCompare(row("1", "2"), selfUpdatingCasks: []))
        #expect(!FinishedUpdates.canCompare(row("1", "2", source: "custom"), selfUpdatingCasks: []))
    }

    @Test func anInstallThatChangedNothingIsNoticed() {
        #expect(FinishedUpdates.didNotChange(row("1.0", "1.1"), onDisk: "1.0"))
        #expect(!FinishedUpdates.didNotChange(row("1.0", "1.1"), onDisk: "1.1"))
        #expect(!FinishedUpdates.didNotChange(row("1.0", "1.0"), onDisk: "1.0"))
        #expect(!FinishedUpdates.didNotChange(row("1.0,5", "1.1,6"), onDisk: "1.0"))
        #expect(!FinishedUpdates.didNotChange(row("1.0", "1.1"), onDisk: nil))
    }

    @Test func ownRowIsNeverAutomatic() {
        let own = row("1.0", "1.1", token: SparkleSource.selfUpdateToken)
        #expect(AutoUpdate.blocker(own, hidden: false, pinned: false, needsAdmin: false, appOpen: false,
                                   enabled: true) != nil)
    }

    @Test func versionIsReadFreshFromDisk() throws {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).app")
        defer { try? FileManager.default.removeItem(at: app) }
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        for version in ["1.0", "1.1"] {
            let data = try PropertyListSerialization.data(
                fromPropertyList: ["CFBundleShortVersionString": version], format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
            #expect(UpdateController.versionOnDisk(app.path) == version)
        }
    }
}

/// Beta 5, item 2 (#12): installer casks found with --greedy.
struct GreedyCasksTests {
    @Test func listedOnlyWhenProvablyOlder() {
        // Real shapes: Nextcloud, SF Symbols, Synology Drive, Zoom for IT Admins.
        #expect(GreedyCasks.installedIfOlder(cask: "35.0.6", short: "34.0.1", build: "34.0.1.0") == "34.0.1")
        #expect(GreedyCasks.installedIfOlder(cask: "27.3,157", short: "27.0", build: "140") == "27.0,140")
        #expect(GreedyCasks.installedIfOlder(cask: "4.2.1,20062", short: "8.2.0", build: "20058") == "8.2.0,20058")
        #expect(GreedyCasks.installedIfOlder(cask: "7.2.5.90525", short: "7.2.1 (88329)", build: "7.2.1.88329")
                == "7.2.1.88329")
        // Same or newer: the app already updated itself.
        #expect(GreedyCasks.installedIfOlder(cask: "35.0.6", short: "35.0.6", build: nil) == nil)
        #expect(GreedyCasks.installedIfOlder(cask: "35.0.6", short: "36.0", build: nil) == nil)
        #expect(GreedyCasks.installedIfOlder(cask: "27.3,157", short: "27.0", build: "157") == nil)
        // A newer build wins over an older-looking version.
        #expect(GreedyCasks.installedIfOlder(cask: "2.0,200", short: "1.0", build: "300") == nil)
        // A hash build falls back to the version.
        #expect(GreedyCasks.installedIfOlder(cask: "2.0,abc123f", short: "1.0", build: "1") == "1.0")
    }

    @Test func unclearVersionsAreNotListed() {
        #expect(GreedyCasks.installedIfOlder(cask: "latest", short: "1.0", build: "1") == nil)
        #expect(GreedyCasks.installedIfOlder(cask: "2.0", short: "dev", build: "12") == nil)
        #expect(GreedyCasks.installedIfOlder(cask: "2.0", short: nil, build: nil) == nil)
        #expect(GreedyCasks.installedIfOlder(cask: "2026-12,abc", short: "1.0", build: "5") == nil)
    }

    @Test func commaVersionsWaitForTheNextCheck() {
        // Item 1 leaves comma versions alone; the next check reads the app again.
        let row = UpdateItem(sourceID: "homebrew", name: "sf-symbols", installedVersion: "27.0,140",
                             latestVersion: "27.3,157", installToken: "cask:sf-symbols",
                             appPath: "/Applications/SF Symbols.app", greedyInstaller: true)
        #expect(!FinishedUpdates.isFinished(row, onDisk: "27.3"))
        #expect(FinishedUpdates.canCompare(row, selfUpdatingCasks: ["sf-symbols"]))
    }

    @Test func appFoundByUninstallPathThenName() {
        let disk: Set<String> = ["/Applications/Nextcloud.app", "/Applications/SF Symbols.app"]
        let named: (String) -> String? = { disk.contains("/Applications/\($0).app") ? "/Applications/\($0).app" : nil }
        #expect(GreedyCasks.locate(deletePaths: ["/Applications/Nextcloud.app"], names: ["SF Symbols"],
                                   exists: disk.contains, named: named) == "/Applications/Nextcloud.app")
        #expect(GreedyCasks.locate(deletePaths: ["/Applications/Gone.app"], names: ["SF Symbols"],
                                   exists: disk.contains, named: named) == "/Applications/SF Symbols.app")
        // Cloudflare WARP / Malwarebytes: a record, but no app.
        #expect(GreedyCasks.locate(deletePaths: ["/usr/local/bin/warp-cli"], names: ["Cloudflare WARP"],
                                   exists: { _ in true }, named: named) == nil)
    }

    @Test func receiptGivesTheOneTopLevelApp() {
        let roots = ["/Applications"]
        let files = ["Synology Drive Client.app",
                     "Synology Drive Client.app/Contents/SharedSupport/Remove Synology Drive Client.app"]
        #expect(GreedyCasks.receiptApp(files: files, base: "/Applications", roots: roots, exists: { _ in true })
                == "/Applications/Synology Drive Client.app")
        #expect(GreedyCasks.receiptApp(files: ["Applications/Nextcloud.app"], base: "/", roots: roots,
                                       exists: { _ in true }) == "/Applications/Nextcloud.app")
        #expect(GreedyCasks.receiptApp(files: ["A.app", "B.app"], base: "/Applications", roots: roots,
                                       exists: { _ in true }) == nil)
        #expect(GreedyCasks.receiptApp(files: ["A.app"], base: "/Applications", roots: roots,
                                       exists: { _ in false }) == nil)
    }

    @Test func neverAutomaticAndUpgradedGreedily() {
        let row = UpdateItem(sourceID: "homebrew", name: "nextcloud", installedVersion: "35.0.1",
                             latestVersion: "35.0.6", installToken: "cask:nextcloud", greedyInstaller: true)
        let needsAdmin = HomebrewSource().needsAdmin(row)
        #expect(needsAdmin)
        #expect(AutoUpdate.blocker(row, hidden: false, pinned: false, needsAdmin: needsAdmin, appOpen: false,
                                   enabled: true, rule: .always) == "Needs your password")
        #expect(UpdateController.commandText(for: row) == "brew upgrade --cask --greedy nextcloud")
        let plain = UpdateItem(sourceID: "homebrew", name: "itsycal", installedVersion: "1", latestVersion: "2",
                               installToken: "cask:itsycal")
        #expect(UpdateController.commandText(for: plain) == "brew upgrade --cask itsycal")
    }

    @Test func savedListsWithoutTheFlagStillLoad() throws {
        let row = UpdateItem(sourceID: "homebrew", name: "x", installedVersion: "1", latestVersion: "2",
                             installToken: "cask:x")
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(row)) as! [String: Any]
        json.removeValue(forKey: "greedyInstaller")
        let back = try JSONDecoder().decode(UpdateItem.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(back.greedyInstaller == nil)
        #expect(back.id == row.id)
    }
}
