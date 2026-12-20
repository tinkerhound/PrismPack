import Foundation
import AppKit
import Network

/// Automatic installs (Phase 8). Off until turned on in Settings. Runs on a
/// schedule after a check: from the background agent when PrismPack's window
/// app isn't running, otherwise from the app's own install queue. Never for
/// anything that needs a password, an open app, macOS, custom sources, betas,
/// major upgrades, or anything hidden or pinned.
enum AutoUpdate {
    enum Schedule: String, CaseIterable, Identifiable {
        case daily, weekly, everyCheck
        var id: String { rawValue }
        var title: String {
            switch self {
            case .daily: "Daily"
            case .weekly: "Weekly"
            case .everyCheck: "Every check"
            }
        }
    }

    /// A per-app override of the global switch.
    enum Rule: String, CaseIterable, Identifiable {
        case always, never
        var id: String { rawValue }
    }

    // MARK: Settings

    private static var defaults: UserDefaults { .standard }

    static var enabled: Bool {
        get { defaults.bool(forKey: "autoUpdateEnabled") }
        set { defaults.set(newValue, forKey: "autoUpdateEnabled") }
    }

    static var schedule: Schedule {
        get { defaults.string(forKey: "autoUpdateSchedule").flatMap(Schedule.init) ?? .daily }
        set { defaults.set(newValue.rawValue, forKey: "autoUpdateSchedule") }
    }

    /// Skip runs on a phone hotspot or in Low Data Mode.
    static var unmeteredOnly: Bool {
        get { defaults.bool(forKey: "autoUpdateUnmeteredOnly") }
        set { defaults.set(newValue, forKey: "autoUpdateUnmeteredOnly") }
    }

    static var lastRun: Date? {
        get { defaults.object(forKey: "autoUpdateLastRun") as? Date }
        set { defaults.set(newValue, forKey: "autoUpdateLastRun") }
    }

    /// Per-app rules, keyed like the Hide lists (`UpdateItem.appKey`).
    static func rule(for appKey: String) -> Rule? {
        (defaults.dictionary(forKey: "autoUpdateRules")?[appKey] as? String).flatMap(Rule.init)
    }

    static func setRule(_ rule: Rule?, for appKey: String) {
        var all = defaults.dictionary(forKey: "autoUpdateRules") ?? [:]
        all[appKey] = rule?.rawValue
        defaults.set(all, forKey: "autoUpdateRules")
    }

    /// Apps kept at their installed version: never automatic, not in Update
    /// All; a newer version is still listed.
    static var pinned: Set<String> {
        get { Set(defaults.stringArray(forKey: "pinnedApps") ?? []) }
        set { defaults.set(Array(newValue).sorted(), forKey: "pinnedApps") }
    }

    // MARK: Rules

    /// Sources whose installs routinely ask for a password, or that change
    /// more than the app (cask replacement, drivers), or run the user's own
    /// commands. Never automatic.
    static let excludedSources: Set<String> = ["macos", "custom", "mas", "components", "caskOracle"]

    /// Why an update won't install on its own, or nil when it will.
    static func blocker(_ item: UpdateItem, hidden: Bool, pinned: Bool, needsAdmin: Bool, appOpen: Bool,
                        enabled: Bool = AutoUpdate.enabled, rule: Rule? = nil) -> String? {
        if hidden { return "Hidden" }
        if pinned { return "Pinned" }
        if rule == .never { return "Set to never update automatically" }
        if !enabled && rule != .always { return "Automatic updates are off" }
        if !item.scriptedInstall || excludedSources.contains(item.sourceID) { return "Only updated by hand" }
        // PrismPack's own row only opens its updater, which needs a click.
        if item.installToken == SparkleSource.selfUpdateToken { return "Only updated by hand" }
        if item.isMajorUpgrade { return "Major upgrade" }
        if VersionParts(item.latestVersion).track > 0 { return "Beta" }
        if needsAdmin { return "Needs your password" }
        if appOpen { return openReason }
        return nil
    }

    /// The blocker for an app that's open: it waits, and is tried again at
    /// later checks once it's quit.
    static let openReason = "Open right now"

    /// Can install automatically, leaving aside whether the app is open.
    static func isEligible(_ item: UpdateItem, hidden: Bool, needsAdmin: Bool, activity: [ActivityEntry]) -> Bool {
        !hasGivenUp(item, activity: activity) && blocker(item, hidden: hidden, pinned: isPinned(item),
                                                       needsAdmin: needsAdmin, appOpen: false,
                                                       rule: rule(for: item.appKey)) == nil
    }

    /// What one automatic run does. When due: everything eligible that isn't
    /// open. When not due: only what waited for its app to be quit. Open apps
    /// wait for a later check. The scheduled slot is spent only when
    /// something was actually tried.
    static func plan(eligible: [UpdateItem], isOpen: (UpdateItem) -> Bool, due: Bool, waiting: Set<String>)
        -> (run: [UpdateItem], waiting: Set<String>, spendSlot: Bool) {
        let considered = due ? eligible : eligible.filter { waiting.contains($0.id) }
        let openIDs = Set(considered.filter(isOpen).map(\.id))
        let run = considered.filter { !openIDs.contains($0.id) }
        return (run, openIDs, due && !run.isEmpty)
    }

    /// A run should look at the updates: one is due, or something is waiting
    /// for its app to be quit.
    static func shouldLook(due: Bool, waiting: Set<String>) -> Bool { due || !waiting.isEmpty }

    // MARK: Held-back runs

    static let heldItemID = "auto-held"
    static let heldMetered = "On a phone hotspot or in Low Data Mode, and automatic updates are set to Wi-Fi or Ethernet only."
    static let heldLocked = "Another automatic run was still going."

    /// A held-back run is noted in Activity at most once a day.
    static func shouldNoteHeld(activity: [ActivityEntry], now: Date = Date()) -> Bool {
        !activity.contains { $0.itemID == heldItemID && now.timeIntervalSince($0.date) < 24 * 3600 }
    }

    @discardableResult
    static func noteHeld(_ reason: String) -> Store.State {
        Store.mutate { s in
            guard shouldNoteHeld(activity: s.activity) else { return }
            s.log(ActivityEntry(kind: .skipped, title: "Automatic updates held back", detail: reason, itemID: heldItemID))
        }
    }

    /// Automatic updates give up on an update after this many failures in a
    /// row (Signal and Spotify were retried over 1,000 times in six days).
    /// Updating by hand still works, and a new version starts the count again.
    static let maxAutomaticFailures = 2

    static func hasGivenUp(_ item: UpdateItem, activity: [ActivityEntry]) -> Bool {
        var failures = 0
        for entry in activity where entry.itemID == item.id {
            guard entry.kind == .failed else { break }
            failures += 1
            if failures >= maxAutomaticFailures { return true }
        }
        return false
    }

    /// A run is due by the schedule. A little slack, so a daily run doesn't
    /// slip a whole check interval each day.
    static func isDue(now: Date = Date(), last: Date? = AutoUpdate.lastRun,
                      schedule: Schedule = AutoUpdate.schedule) -> Bool {
        guard let last else { return true }
        let elapsed = now.timeIntervalSince(last)
        switch schedule {
        case .everyCheck: return true
        case .daily: return elapsed >= 23 * 3600
        case .weekly: return elapsed >= 7 * 24 * 3600 - 3600
        }
    }

    /// On a phone hotspot or in Low Data Mode (macOS's expensive or
    /// constrained network).
    static func onMeteredNetwork() async -> Bool {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                monitor.cancel()
                continuation.resume(returning: path.isExpensive || path.isConstrained)
            }
            monitor.start(queue: DispatchQueue(label: "AutoUpdate.network"))
        }
    }

    /// The app is running, so replacing it would mean quitting it.
    static func isOpen(_ item: UpdateItem) -> Bool {
        guard let path = item.appPath else { return false }
        return NSWorkspace.shared.runningApplications.contains {
            $0.bundleURL?.standardizedFileURL.path == URL(fileURLWithPath: path).standardizedFileURL.path
        }
    }

    // MARK: One run at a time, across the app and the agent

    private static var lockURL: URL { Store.supportDirectory.appendingPathComponent("auto-update.lock") }

    /// An exclusive lock for a run, or nil while another process holds it.
    /// Released when the descriptor is closed (or the process exits).
    static func acquireLock() -> Int32? {
        let fd = open(lockURL.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return nil }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 { close(fd); return nil }
        return fd
    }

    static func releaseLock(_ fd: Int32) { flock(fd, LOCK_UN); close(fd) }

    /// PrismPack's window app is running (not this headless agent).
    static var appIsRunning: Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        let me = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .contains { $0.processIdentifier != me && $0.activationPolicy != .prohibited }
    }

    // MARK: Headless

    /// After a background check: install what's eligible, one at a time, and
    /// log it. Leaves it to the app when the app is running. Returns the
    /// names updated and those that failed (empty when nothing ran).
    static func runHeadless() async -> (updated: [String], failed: [String]) {
        guard isActive, !appIsRunning else { return ([], []) }
        let due = isDue()
        guard shouldLook(due: due, waiting: Store.load().autoWaiting) else { return ([], []) }
        if unmeteredOnly, await onMeteredNetwork() { noteHeld(heldMetered); return ([], []) }
        guard let lock = acquireLock() else { noteHeld(heldLocked); return ([], []) }
        defer { releaseLock(lock) }

        let state = Store.load()
        await HomebrewSource.lookUpInstallerCasks(state.items.compactMap(HomebrewSource.caskToken(of:)))
        let eligible = state.items.filter { item in
            isEligible(item, hidden: state.isHidden(item),
                       needsAdmin: UpdateController.source(for: item.sourceID)?.needsAdmin(item) ?? true,
                       activity: state.activity)
        }
        let decision = plan(eligible: eligible, isOpen: isOpen, due: due, waiting: state.autoWaiting)
        Store.mutate { $0.autoWaiting = decision.waiting }
        if decision.spendSlot { lastRun = Date() }
        let items = decision.run
        var updated: [String] = [], failed: [String] = []
        for item in items {
            guard let source = UpdateController.source(for: item.sourceID) else { continue }
            let started = Date()
            do {
                try await Shell.$noPasswordPrompt.withValue(true) {
                    try await source.install(item) { _ in }
                }
                try FinishedUpdates.verify(item)
                updated.append(item.name)
                Store.mutate {
                    $0.items.removeAll { $0.id == item.id }
                    $0.log(ActivityEntry(kind: .updated, title: "\(item.name) \(item.installedVersion) to \(item.latestVersion)",
                                         detail: "Automatically · \(UpdateController.sourceName(item.sourceID))",
                                         itemID: item.id, sourceID: item.sourceID,
                                         seconds: Int(Date().timeIntervalSince(started).rounded()),
                                         fromVersion: item.installedVersion, toVersion: item.latestVersion,
                                         how: "Automatically", command: UpdateController.commandText(for: item),
                                         appPath: item.appPath,
                                         versionAfter: UpdateController.versionOnDisk(item.appPath),
                                         note: item.installedVersion == item.latestVersion
                                             ? "The version didn't change. The source still says it is out of date." : nil))
                }
            } catch {
                failed.append(item.name)
                if case PrismPackError.staleCaskUpgrade = error { Notifier.notifyNeedsRepair(name: item.name, itemID: item.id) }
                Store.mutate {
                    $0.log(ActivityEntry(kind: .failed, title: item.logTitle,
                                         detail: "Automatically · \(UpdateController.sourceName(item.sourceID)) · \(error.localizedDescription)",
                                         itemID: item.id, sourceID: item.sourceID,
                                         fromVersion: item.installedVersion, toVersion: item.latestVersion,
                                         how: "Automatically", command: UpdateController.commandText(for: item),
                                         appPath: item.appPath))
                }
            }
        }
        return (updated, failed)
    }

    /// Anything could install automatically: the switch is on, or some app
    /// is set to Always.
    static var isActive: Bool {
        enabled || (defaults.dictionary(forKey: "autoUpdateRules") ?? [:]).values.contains { $0 as? String == Rule.always.rawValue }
    }

    static func isPinned(_ item: UpdateItem) -> Bool { item.isPinned || pinned.contains(item.appKey) }
}
