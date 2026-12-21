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

struct OneRowPerAppTests {
    private func row(_ source: String, _ name: String, app: String?, token: String = "t") -> UpdateItem {
        UpdateItem(sourceID: source, name: name, installedVersion: "1.0", latestVersion: "2.0",
                   installToken: token, appPath: app)
    }
    private let displayLink = "/Applications/DisplayLink Manager.app"

    @Test func homebrewManagedAppDropsSparkleAndCustomRows() {
        let owners = ["displaylink manager.app": OneRowPerApp.Owner(token: "displaylink", updatesItself: false)]
        let items = [row("sparkle", "DisplayLink Manager", app: displayLink),
                     row("custom", "DisplayLink Manager", app: displayLink),
                     row("sparkle", "Other", app: "/Applications/Other.app")]
        #expect(OneRowPerApp.filter(items, owners: owners).map(\.name) == ["Other"])
    }

    @Test func selfUpdatingAppCaskKeepsSparkleUnlessHomebrewListsIt() {
        let owners = ["iterm.app": OneRowPerApp.Owner(token: "iterm2", updatesItself: true)]
        let sparkle = row("sparkle", "iTerm", app: "/Applications/iTerm.app")
        #expect(OneRowPerApp.filter([sparkle], owners: owners).count == 1)
        let brew = row("homebrew", "iterm2", app: nil, token: "cask:iterm2")
        #expect(OneRowPerApp.filter([sparkle, brew], owners: owners).map(\.sourceID) == ["homebrew"])
    }

    @Test func ownRowAndOtherSourcesStay() {
        let owners = ["prismpack.app": OneRowPerApp.Owner(token: "prismpack", updatesItself: false)]
        let own = row("sparkle", "PrismPack", app: "/Applications/PrismPack.app", token: SparkleSource.selfUpdateToken)
        let mas = row("mas", "PrismPack", app: "/Applications/PrismPack.app")
        #expect(OneRowPerApp.filter([own, mas], owners: owners).count == 2)
    }

    @Test func customRowWithoutAppMatchesByName() {
        let owners = ["tool.app": OneRowPerApp.Owner(token: "tool", updatesItself: false)]
        #expect(OneRowPerApp.filter([row("custom", "Tool", app: nil)], owners: owners).isEmpty)
    }

    @Test func sparklePackageUpdatesAreNeverInstalled() {
        var latest = AppcastParser.Latest(version: "2.0")
        latest.enclosureURL = "https://example.com/Demo-2.0.zip"
        #expect(!latest.isPackage)
        latest.enclosureURL = "https://example.com/Demo-2.0.PKG?x=1"
        #expect(latest.isPackage)
        latest.enclosureURL = "https://example.com/Demo-2.0.zip"
        latest.installationType = "interactive-package"
        #expect(latest.isPackage)
        latest.edSignature = "sig"
        #expect(SparkleInstaller.plan(appPath: "/nonexistent.app", latest: latest) == nil)
    }

    @Test func legacyExampleDroppedOnlyWhenUnchanged() {
        var edited = CustomSource.legacySeed
        edited.notes = "mine"
        let other = CustomSource.Entry(name: "Other", remoteURL: "https://example.com")
        #expect(CustomSource.withoutLegacySeed([CustomSource.legacySeed, other]) == [other])
        #expect(CustomSource.withoutLegacySeed([edited, other]) == nil)
        #expect(CustomSource.withoutLegacySeed([]) == nil)
    }
}

struct SystemUpdateBuildTests {
    @Test func buildsAddedWhenVersionsReadTheSame() {
        let r = SystemUpdateSource.withBuilds(installed: "27.4", installedBuild: "26D5030a",
                                              latest: "27.4", label: "macOS 27.4 Beta-26D5036g")
        #expect(r.installed == "27.4 (26D5030a)" && r.latest == "27.4 (26D5036g)")
    }

    @Test func versionsLeftAloneOtherwise() {
        let up = SystemUpdateSource.withBuilds(installed: "27.3", installedBuild: "26D100",
                                               latest: "27.4", label: "macOS 27.4 Beta-26D5036g")
        #expect(up.installed == "27.3" && up.latest == "27.4")
        let noBuild = SystemUpdateSource.withBuilds(installed: "27.4", installedBuild: "26D5030a",
                                                    latest: "27.4", label: "macOS 27.4")
        #expect(noBuild.latest == "27.4")
        #expect(SystemUpdateSource.isMacOS(title: "macOS 27.4 Beta", label: "x"))
        #expect(!SystemUpdateSource.isMacOS(title: "SF Symbols", label: "SFSymbolsAuto-27.3"))
    }
}

/// Item 5 (#14, #15): Serato DJ Lite and DJ Pro share one bundle ID.
struct SeratoTests {
    private let lite = SeratoSource.editions[0]
    private let pro = SeratoSource.editions[1]

    /// Trimmed from Serato's download page (December 2026): the current
    /// version, the archive's older one, and the Mac installer's file name.
    private let proPage = """
        <h1 class="mb-0 mt-0 text-center">Download Serato DJ Pro</h1>
        <h2>What’s New in 5.2.0</h2><p>Serato DJ Pro 5.1.0 is now supported for use with macOS 27.</p>
        "Click to download manually.","Serato DJ Pro 5.2.0 should be downloading automatically.",
        "Serato DJ Pro 5.1.0 should be downloading automatically.",
        156268,"Serato DJ Pro 5.2.0.pkg","text\\u002Fhtml; charset=UTF-8",1055715688,"macOS installer"
        """
    private let litePage = """
        <h1>Download Serato DJ Lite</h1>
        "Serato DJ Lite 5.1.0 should be downloading automatically.","Serato DJ Lite 5.2.0 should be downloading automatically."
        """

    private func app(_ name: String, _ version: String, folder: String = "/Applications") -> AppFacts {
        AppFacts(name: name, path: "\(folder)/\(name).app", bundleID: "com.serato.seratodj", version: version)
    }

    @Test func readsTheNewestVersionFromEachPage() {
        #expect(SeratoSource.latestVersion(in: proPage, edition: pro) == "5.2.0")
        #expect(SeratoSource.latestVersion(in: litePage, edition: lite) == "5.2.0")
        // One edition's page never answers for the other.
        #expect(SeratoSource.latestVersion(in: proPage, edition: lite) == nil)
    }

    @Test func aChangedPageGivesNoVersion() {
        #expect(SeratoSource.latestVersion(in: "<h1>Download Serato DJ Pro</h1><p>Get the latest</p>", edition: pro) == nil)
        #expect(SeratoSource.latestVersion(in: "", edition: pro) == nil)
    }

    @Test func editionsAreFoundByNameAndPath() {
        let apps = [app("Serato DJ Lite", "5.2.0"), app("Serato DJ Pro", "4.0.5")]
        #expect(SeratoSource.copy(of: lite, in: apps) == .init(path: "/Applications/Serato DJ Lite.app", version: "5.2.0"))
        #expect(SeratoSource.copy(of: pro, in: apps) == .init(path: "/Applications/Serato DJ Pro.app", version: "4.0.5"))
        #expect(SeratoSource.copy(of: pro, in: [app("Serato DJ Lite", "5.2.0")]) == nil)
    }

    @Test func rowOpensTheDownloadPageOnlyWhenNewer() throws {
        let copy = SeratoSource.Copy(path: "/Applications/Serato DJ Pro.app", version: "4.0.5")
        let row = try #require(SeratoSource.item(for: pro, copy: copy, latest: "5.2.0"))
        #expect(!row.scriptedInstall)
        #expect(row.url == "https://serato.com/dj/pro/downloads")
        #expect(row.appPath == copy.path)
        #expect(row.id == "serato|serato:pro|Serato DJ Pro|5.2.0")
        #expect(SeratoSource.item(for: pro, copy: copy, latest: "4.0.5") == nil)
    }

    @Test func editionsAreNotDuplicatesButTwoCopiesAre() {
        func named(_ file: String, _ plist: String?) -> AppFacts {
            AppFacts(name: file, path: "/Applications/\(file).app", bundleID: "com.serato.seratodj",
                     version: "1.0", plistName: plist)
        }
        // Serato's own Info.plist names differ: two editions, no card.
        #expect(Duplicates.copyKey(named("Serato DJ Lite", "Serato DJ Lite"))
                != Duplicates.copyKey(named("Serato DJ Pro", "Serato DJ Pro")))
        // Finder's renamed copies keep their plist name: still one card.
        #expect(Duplicates.copyKey(named("Foo", "Foo")) == Duplicates.copyKey(named("Foo copy", "Foo")))
        #expect(Duplicates.copyKey(named("Foo", "Foo")) == Duplicates.copyKey(named("Foo 2", "Foo")))
        // No plist name: the file name without Finder's suffix.
        #expect(Duplicates.copyKey(named("Foo", nil)) == Duplicates.copyKey(named("Foo copy", nil)))
        #expect(Duplicates.copyKey(named("Foo", nil)) == Duplicates.copyKey(named("Foo copy 3", nil)))
        #expect(Duplicates.copyKey(named("Serato DJ Lite", nil)) != Duplicates.copyKey(named("Serato DJ Pro", nil)))
    }

    @Test func aBrokenPageKeepsTheOtherEditionsRow() {
        let row = UpdateItem(sourceID: "serato", name: "Serato DJ Pro", installedVersion: "4.0.5",
                             latestVersion: "5.2.0", installToken: "serato:pro", scriptedInstall: false)
        let error: Error = PartialDetection(items: [row], message: "Couldn't read")
        #expect((error as? PartialDetection)?.items == [row])
        #expect(error.localizedDescription == "Couldn't read")
    }

    @Test func seratoIsABuiltInSourceWithItsOwnStyle() {
        #expect(UpdateController.allSources.contains { $0.id == "serato" })
        #expect(SourceStyle.forSource("serato").symbol == "headphones")
        // Two apps, a title and a colour each, listed under Other.
        #expect(UpdatesPage.title(of: "serato:lite") == "Serato DJ Lite")
        #expect(UpdatesPage.title(of: "serato:pro") == "Serato DJ Pro")
        #expect(SourceStyle.forSource("serato:lite").color == Theme.seratoGreen)
        #expect(SourceStyle.forSource("serato:pro").color == Theme.seratoBlue)
        let row = UpdateItem(sourceID: "serato", name: "Serato DJ Pro", installedVersion: "4.0.5",
                             latestVersion: "5.2.0", installToken: "serato:pro", scriptedInstall: false)
        #expect(row.sectionID == "serato:pro")
        #expect(row.pageSection == "other")
    }
}

/// GitHub releases, Custom and Serato share one "Other" section on Updates.
struct OtherSectionTests {
    private func item(_ source: String, token: String = "x") -> UpdateItem {
        UpdateItem(sourceID: source, name: "App", installedVersion: "1.0", latestVersion: "1.1",
                   installToken: token)
    }

    @Test func smallSourcesShareOtherWhereCustomAndGitHubWere() {
        #expect(item("github").pageSection == "other")
        #expect(item("custom").pageSection == "other")
        #expect(item("serato", token: "serato:lite").pageSection == "other")
        #expect(item("homebrew", token: "cask:app").pageSection == "homebrew")
        #expect(item("sparkle").pageSection == "sparkle")
        // Rows keep their own source for icon and colour.
        #expect(item("github").sectionID == "github")
        let order = UpdatesPage.order
        #expect(order.firstIndex(of: "other") == order.firstIndex(of: "sparkle").map { $0 + 1 })
        for id in UpdatesPage.otherSections { #expect(!order.contains(id)) }
        #expect(UpdatesPage.title(of: "other") == "Other")
        // The Installed page's Source menu still lists them one by one.
        for id in UpdatesPage.otherSections { #expect(UpdatesPage.sourceOrder.contains(id)) }
    }
}

/// The "UpdateScout is now PrismPack" pop-up shows once per Mac.
struct WelcomeTests {
    @Test func welcomeQueuesOnceOnly() throws {
        let suite = "prismpack.tests.welcome.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(Welcome.prepare(defaults: defaults))
        #expect(defaults.bool(forKey: Welcome.pendingKey))
        defaults.set(false, forKey: Welcome.pendingKey)
        #expect(!Welcome.prepare(defaults: defaults))
        #expect(!defaults.bool(forKey: Welcome.pendingKey))
        #expect(!RenameWelcome.changes.isEmpty)
    }
}

struct AutoUpdateSlotTests {
    private func item(_ id: String) -> UpdateItem {
        UpdateItem(sourceID: "homebrew", name: id, installedVersion: "1.0", latestVersion: "1.1",
                   installToken: "cask:\(id)", appPath: "/Applications/\(id).app")
    }

    @Test func dueRunSkipsOpenAppsAndSpendsTheSlot() {
        let a = item("a"), b = item("b")
        let plan = AutoUpdate.plan(eligible: [a, b], isOpen: { $0.name == "b" }, due: true, waiting: [])
        #expect(plan.run.map(\.name) == ["a"])
        #expect(plan.waiting == [b.id])
        #expect(plan.spendSlot)
    }

    @Test func nothingTriedKeepsTheSlot() {
        let plan = AutoUpdate.plan(eligible: [item("a")], isOpen: { _ in true }, due: true, waiting: [])
        #expect(plan.run.isEmpty)
        #expect(!plan.spendSlot)
        #expect(AutoUpdate.plan(eligible: [], isOpen: { _ in false }, due: true, waiting: []).spendSlot == false)
    }

    @Test func betweenRunsOnlyWaitingAppsAreTried() {
        let a = item("a"), b = item("b"), c = item("c")
        // b was open at the last run and is now quit; c is still open.
        let plan = AutoUpdate.plan(eligible: [a, b, c], isOpen: { $0.name == "c" }, due: false, waiting: [b.id, c.id])
        #expect(plan.run.map(\.name) == ["b"])
        #expect(plan.waiting == [c.id])
        #expect(!plan.spendSlot)
        #expect(AutoUpdate.shouldLook(due: false, waiting: [c.id]))
        #expect(!AutoUpdate.shouldLook(due: false, waiting: []))
    }

    @Test func heldBackNotedOnceADay() {
        let now = Date()
        var held = ActivityEntry(kind: .skipped, title: "Automatic updates held back", itemID: AutoUpdate.heldItemID)
        held.date = now.addingTimeInterval(-3600)
        #expect(AutoUpdate.shouldNoteHeld(activity: [], now: now))
        #expect(!AutoUpdate.shouldNoteHeld(activity: [held], now: now))
        held.date = now.addingTimeInterval(-25 * 3600)
        #expect(AutoUpdate.shouldNoteHeld(activity: [held], now: now))
    }

    @Test func openAppIsAWaitNotABlock() {
        let reason = AutoUpdate.blocker(item("a"), hidden: false, pinned: false, needsAdmin: false,
                                        appOpen: true, enabled: true)
        #expect(reason == AutoUpdate.openReason)
    }
}

struct BackgroundRunTests {
    @Test func keepsTheNewestFifty() {
        var s = Store.State()
        let base = Date(timeIntervalSince1970: 1_000_000)
        for i in 0..<60 {
            let start = base.addingTimeInterval(Double(i) * 60)
            s.recordBackgroundRun(BackgroundRun(start: start, end: start.addingTimeInterval(5), result: "\(i)"))
        }
        #expect(s.backgroundRuns.count == 50)
        #expect(s.backgroundRuns.first?.result == "59")
        #expect(s.backgroundRuns.last?.result == "10")
    }

    @Test func summaryInPlainWords() {
        #expect(BackgroundRun.summary(found: 0, errors: 0, updated: 0, failed: 0) == "No new updates")
        #expect(BackgroundRun.summary(found: 2, errors: 1, updated: 1, failed: 1)
                == "2 new updates · 1 updated automatically · 1 couldn't update · 1 source had a problem")
    }

    @Test func oldStateFilesStillLoadAndNewFieldsRoundTrip() throws {
        let old = try Store.decode(Data(#"{"notified":["x"]}"#.utf8))
        #expect(old.backgroundRuns.isEmpty && old.autoWaiting.isEmpty && old.notified == ["x"])
        var s = Store.State()
        s.autoWaiting = ["a"]
        s.recordBackgroundRun(BackgroundRun(start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 9), result: "ok"))
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let back = try Store.decode(enc.encode(s))
        #expect(back.autoWaiting == ["a"] && back.backgroundRuns == s.backgroundRuns)
    }

    @Test func overdueAfterTwoIntervals() {
        let now = Date()
        #expect(!LaunchAgentHealth.isOverdue(lastCheck: nil, intervalMinutes: 60, now: now))
        #expect(!LaunchAgentHealth.isOverdue(lastCheck: now.addingTimeInterval(-119 * 60), intervalMinutes: 60, now: now))
        #expect(LaunchAgentHealth.isOverdue(lastCheck: now.addingTimeInterval(-121 * 60), intervalMinutes: 60, now: now))
    }
}

struct NotificationGateTests {
    private func item(_ id: String) -> UpdateItem {
        UpdateItem(sourceID: "homebrew", name: id, installedVersion: "1.0", latestVersion: "1.1", installToken: "cask:\(id)")
    }

    @Test func onlyAllowedStatusesCount() {
        #expect(Notifier.isAllowed(.authorized))
        #expect(Notifier.isAllowed(.provisional))
        #expect(!Notifier.isAllowed(.denied))
        #expect(!Notifier.isAllowed(.notDetermined))
    }
}

// In the serialized Homebrew-quirk suite: merge drains its shared list.
extension BrewQuirkTests {
    @Test func notMarkedNotifiedWhenNotificationsAreOff() {
        var s = Store.State()
        let a = UpdateItem(sourceID: "homebrew", name: "a", installedVersion: "1.0", latestVersion: "1.1", installToken: "cask:a")
        _ = UpdateController.merge(items: [a], errors: [:], leftovers: [], canNotify: false, into: &s)
        #expect(s.notified.isEmpty)
        #expect(s.activity.count == 1)
        // The next check doesn't log it again, and once allowed it's announced.
        _ = UpdateController.merge(items: [a], errors: [:], leftovers: [], canNotify: false, into: &s)
        #expect(s.activity.count == 1)
        let fresh = UpdateController.merge(items: [a], errors: [:], leftovers: [], canNotify: true, into: &s)
        #expect(fresh.map(\.id) == [a.id])
        #expect(s.notified == [a.id])
    }
}

@Suite struct FullDiskAccessRuleTests {
    @Test func safariFolderAloneIsNotFullDiskAccess() {
        #expect(!FullDiskAccess.isFullAccess(privacyDatabaseOpens: false, safariFolderOpens: true))
        #expect(!FullDiskAccess.isFullAccess(privacyDatabaseOpens: false, safariFolderOpens: false))
        #expect(FullDiskAccess.isFullAccess(privacyDatabaseOpens: true, safariFolderOpens: false))
    }

    @Test func noBetaWording() {
        #expect(!FullDiskAccess.warningNote.localizedCaseInsensitiveContains("beta"))
        #expect(FullDiskAccess.warningNote.contains("Read") == false)
    }
}

struct GitHubToHomebrewTests {
    private let spreadPaper = """
    cask "spreadpaper" do
      version "1.11.0"
      sha256 "93177c3c39dc74f13b108d2eeb90765c1b07f8963b075796cb4a4d7593dec292"

      url "https://github.com/spreadpaper/SpreadPaper/releases/download/v#{version}/SpreadPaper.zip"
      name "SpreadPaper"
      homepage "https://spreadpaper.app/"

      livecheck do
        url "https://example.com/appcast.xml"
        strategy :github_latest
      end

      app "SpreadPaper.app"
    end
    """

    @Test func tapCaskTokensAreStrict() {
        #expect(GitHubToHomebrew.validTapCask("spreadpaper/tap/spreadpaper"))
        #expect(GitHubToHomebrew.validTapCask("some-owner/tap/app.name@beta"))
        #expect(!GitHubToHomebrew.validTapCask("spreadpaper"))
        #expect(!GitHubToHomebrew.validTapCask("a/b/c/d"))
        #expect(!GitHubToHomebrew.validTapCask("-x/tap/app"))
        #expect(!GitHubToHomebrew.validTapCask("owner/-tap/app"))
        #expect(!GitHubToHomebrew.validTapCask("owner/tap/--force"))
        #expect(!GitHubToHomebrew.validTapCask("owner/tap/.."))
        #expect(!GitHubToHomebrew.validTapCask("owner/tap/a..b"))
        #expect(!GitHubToHomebrew.validTapCask("Owner/tap/app"))
        #expect(!GitHubToHomebrew.validTapCask("owner/tap/app; rm -rf ~"))
        #expect(!GitHubToHomebrew.validTapCask("owner/tap/app\n"))
        #expect(!GitHubToHomebrew.validTapCask("owner/tap/$(x)"))
        #expect(!GitHubToHomebrew.validTapCask("owner//app"))
    }

    @Test func jobsAcceptTapCasksOnlyForGitHub() {
        let tap = "spreadpaper/tap/spreadpaper"
        #expect(Adopter.validJobCask(Adopter.Job(action: "github", cask: tap, appPath: "/Applications/SpreadPaper.app")))
        #expect(!Adopter.validJobCask(Adopter.Job(action: "replace", cask: tap, appPath: "/x.app")))
        #expect(!Adopter.validJobCask(Adopter.Job(action: "switch", cask: tap, appPath: "/x.app")))
        #expect(Adopter.validJobCask(Adopter.Job(action: "github", cask: "spreadpaper", appPath: "/x.app")))
        // The token round-trips, slashes and all.
        let job = Adopter.Job(action: "github", cask: tap, appPath: "/Applications/SpreadPaper.app")
        #expect(Adopter.Job(token: job.token) == job)
        #expect(job.record == "spreadpaper")
        #expect(GitHubToHomebrew.split(tap)?.tap == "spreadpaper/tap")
        #expect(GitHubToHomebrew.tapName(forRepo: "SpreadPaper/SpreadPaper") == "spreadpaper/tap")
    }

    @Test func parsesTheCaskWithoutLivecheckURLs() {
        let cask = GitHubToHomebrew.parseCask(spreadPaper)
        #expect(cask?.token == "spreadpaper")
        #expect(cask?.urls == ["https://github.com/spreadpaper/SpreadPaper/releases/download/v#{version}/SpreadPaper.zip"])
        #expect(cask?.apps == ["SpreadPaper.app"])
        #expect(cask?.pkg == false)
    }

    @Test func acceptsOnlyDownloadsFromTheLinkedRepo() {
        let cask = GitHubToHomebrew.parseCask(spreadPaper)!
        #expect(GitHubToHomebrew.accepts(cask, repo: "spreadpaper/SpreadPaper", appFile: "SpreadPaper.app"))
        // Another repo of the same owner, or another owner, doesn't count.
        #expect(!GitHubToHomebrew.accepts(cask, repo: "spreadpaper/Other", appFile: "SpreadPaper.app"))
        #expect(!GitHubToHomebrew.accepts(cask, repo: "someone/SpreadPaper", appFile: "SpreadPaper.app"))
        // A different app file.
        #expect(!GitHubToHomebrew.accepts(cask, repo: "spreadpaper/SpreadPaper", appFile: "Other.app"))
        let repo = "o/App"
        #expect(GitHubToHomebrew.downloadsFrom(repo: repo, url: "https://github.com/o/app/releases/download/v1/App.dmg"))
        #expect(!GitHubToHomebrew.downloadsFrom(repo: repo, url: "https://github.com/o/App/releases/download/"))
        #expect(!GitHubToHomebrew.downloadsFrom(repo: repo, url: "https://github.com/o/App-evil/releases/download/v1/A.dmg"))
        #expect(!GitHubToHomebrew.downloadsFrom(repo: repo, url: "https://github.com/o/App/releases/download/../../x/A.dmg"))
        #expect(!GitHubToHomebrew.downloadsFrom(repo: repo, url: "http://github.com/o/App/releases/download/v1/A.dmg"))
        #expect(!GitHubToHomebrew.downloadsFrom(repo: repo, url: "https://evil.com/https://github.com/o/App/releases/download/v1"))
        #expect(!GitHubToHomebrew.downloadsFrom(repo: repo, url: "https://github.com/o/App/archive/v1.zip"))
    }

    @Test func everyArchURLMustComeFromTheRepo() {
        let mixed = """
        cask "app" do
          on_arm do
            url "https://github.com/o/App/releases/download/v1/App-arm.dmg"
          end
          on_intel do
            url "https://cdn.example.com/App-intel.dmg"
          end
          app "App.app"
        end
        """
        let cask = GitHubToHomebrew.parseCask(mixed)!
        #expect(cask.urls.count == 2)
        #expect(!GitHubToHomebrew.accepts(cask, repo: "o/App", appFile: "App.app"))
        let pkg = GitHubToHomebrew.parseCask("""
        cask "app" do
          url "https://github.com/o/App/releases/download/v1/App.pkg"
          pkg "App.pkg"
        end
        """)!
        #expect(!GitHubToHomebrew.accepts(pkg, repo: "o/App", appFile: "App.app"))
        let built = GitHubToHomebrew.parseCask("cask \"app\" do\n  url do\n  end\n  app \"App.app\"\nend")!
        #expect(!GitHubToHomebrew.accepts(built, repo: "o/App", appFile: "App.app"))
    }

    @Test func receiptNamesTheTap() {
        let receipt = #"{"installed_on_request": true, "source": {"tap": "spreadpaper/tap", "version": "1.11.0"}}"#
        #expect(GitHubToHomebrew.receiptTap(Data(receipt.utf8)) == "spreadpaper/tap")
        #expect(GitHubToHomebrew.receiptTap(Data("{}".utf8)) == nil)
        #expect(GitHubToHomebrew.receiptTap(Data("not json".utf8)) == nil)
    }

    @Test func mainListMatchesTheAppFileFromHomebrewCaskOnly() {
        var main = CaskIndex.CaskInfo(token: "spreadpaper", version: "1", homepage: nil, appNames: [])
        main.apps = ["SpreadPaper.app"]
        var other = main; other.tap = "someone/tap"
        #expect(GitHubToHomebrew.mainListMatch([other, main], appFile: "spreadpaper.app") == "spreadpaper")
        #expect(GitHubToHomebrew.mainListMatch([other], appFile: "SpreadPaper.app") == nil)
        var pkg = main; pkg.pkg = true
        #expect(GitHubToHomebrew.mainListMatch([pkg], appFile: "SpreadPaper.app") == nil)
    }
}

struct MicrosoftAutoUpdateTests {
    typealias MAU = MicrosoftAutoUpdate

    @Test func modeFromValue() {
        #expect(MAU.Mode(value: "Manual") == .manual)
        #expect(MAU.Mode(value: "AutomaticCheck") == .automaticCheck)
        #expect(MAU.Mode(value: "AutomaticDownload") == .automaticDownload)
        #expect(MAU.Mode(value: nil) == .automaticDownload)
        #expect(MAU.Mode(value: "manual") == .automaticDownload)
        #expect(MAU.Mode(value: 1) == .automaticDownload)
    }

    @Test func buttonsFollowTheState() {
        let unset = MAU.State(value: nil, forced: false)
        #expect(unset.canSetManual && !unset.canReset)
        let manual = MAU.State(value: "Manual", forced: false)
        #expect(!manual.canSetManual && manual.canReset)
        let check = MAU.State(value: "AutomaticCheck", forced: false)
        #expect(check.canSetManual && check.canReset)
        let managed = MAU.State(value: "AutomaticDownload", forced: true)
        #expect(!managed.canSetManual && !managed.canReset)
    }

    @Test func readBackDecidesWhetherItTook() {
        #expect(MAU.took(wanted: .manual, readBack: MAU.State(value: "Manual", forced: false)))
        #expect(!MAU.took(wanted: .manual, readBack: MAU.State(value: "AutomaticCheck", forced: false)))
        #expect(!MAU.took(wanted: .automaticDownload, readBack: MAU.State(value: nil, forced: false)))
        #expect(MAU.took(wanted: nil, readBack: MAU.State(value: nil, forced: false)))
        #expect(!MAU.took(wanted: nil, readBack: MAU.State(value: "Manual", forced: false)))
    }
}
