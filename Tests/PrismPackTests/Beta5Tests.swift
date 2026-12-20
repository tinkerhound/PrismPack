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
