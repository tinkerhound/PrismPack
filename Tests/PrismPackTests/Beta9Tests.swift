import Foundation
import Testing
@testable import PrismPack

/// Card styles, checks that run too long, and the strip that reports them.
struct Beta9Tests {
    private func item(_ source: String, _ name: String, _ latest: String = "2.0", app: String? = nil) -> UpdateItem {
        var item = UpdateItem(sourceID: source, name: name, installedVersion: "1.0", latestVersion: latest,
                              url: "https://x", caveat: nil, installToken: name)
        item.appPath = app
        return item
    }

    // MARK: Beta options

    @Test func onlyBetasHaveTheOptions() {
        #expect(BetaOptions.isAvailable(version: "1.0.0-beta.9") && BetaOptions.isAvailable(version: "dev"))
        #expect(!BetaOptions.isAvailable(version: "1.0.0") && !BetaOptions.isAvailable(version: "1.2.3"))
    }

    @Test func aReleaseIgnoresWhatWasChosenInABeta() {
        #expect(BetaOptions.resolve(CardStyle.picture, available: true) == .picture)
        #expect(BetaOptions.resolve(CardStyle.picture, available: false) == .compact)
        #expect(BetaOptions.resolve(LetterIcon.glass, available: false) == .automatic)
    }

    @Test func letterIcons() {
        #expect(LetterIcon.letter(of: "@angular/cli") == "A" && LetterIcon.letter(of: "7zip") == "7" && LetterIcon.letter(of: "") == "?")
        #expect(LetterIcon.automatic.isGlass(onPicture: true) && !LetterIcon.automatic.isGlass(onPicture: false))
        #expect(LetterIcon.glass.isGlass(onPicture: false) && !LetterIcon.colour.isGlass(onPicture: true))
    }

    // MARK: Failed sources

    @Test func aFailedSourceKeepsItsRowsAndHiddenMarks() {
        let brew = item("homebrew", "git"), npm = item("npm", "typescript"), gone = item("npm", "gone")
        var s = Store.State()
        s.items = [brew, npm, gone]
        s.dismissed = [brew.id]
        s.notified = [brew.id, npm.id]
        let before = Date(timeIntervalSince1970: 1000)
        s.lastCheck = before
        let fresh = UpdateController.merge(items: [npm], errors: ["homebrew": SourceTimeout.message], keepRows: ["homebrew"],
                                           leftovers: [], into: &s)
        #expect(fresh.isEmpty)
        #expect(Set(s.items.map(\.name)) == ["git", "typescript"])
        #expect(s.dismissed == [brew.id] && s.notified == [brew.id, npm.id])
        #expect(s.lastGoodCheck == ["homebrew": before])
        // Failing again keeps the date it last worked; working again clears it.
        _ = UpdateController.merge(items: [npm], errors: ["homebrew": "x"], keepRows: ["homebrew"], leftovers: [], into: &s)
        #expect(s.lastGoodCheck == ["homebrew": before])
        _ = UpdateController.merge(items: [npm], errors: [:], leftovers: [], into: &s)
        #expect(s.items == [npm] && s.lastGoodCheck.isEmpty && s.dismissed.isEmpty)
    }

    @Test func keptRowsNeverDuplicateAnApp() {
        var s = Store.State()
        s.items = [item("homebrew", "signal", app: "/Applications/Signal.app"), item("homebrew", "zed")]
        _ = UpdateController.merge(items: [item("sparkle", "Signal Desktop", app: "/Applications/Signal.app"), item("homebrew", "zed", "3.0")],
                                   errors: ["homebrew": "x"], keepRows: ["homebrew"], leftovers: [], into: &s)
        #expect(s.items.map(\.name).sorted() == ["Signal Desktop", "zed"])
        #expect(s.items.first { $0.name == "zed" }?.latestVersion == "3.0")
    }

    // MARK: Time limit

    private struct Sleeper: UpdateSource {
        let id = "sleeper", displayName = "Sleeper"
        let seconds: String
        func detect() async throws -> [UpdateItem] {
            _ = try await Shell.run("/bin/sleep", [seconds])
            return []
        }
        func install(_ item: UpdateItem, progress: @escaping @Sendable (String) -> Void) async throws {}
    }

    @Test func aSlowCheckTimesOutAndItsCommandStops() async throws {
        let marker = "61.\(Int.random(in: 100_000...999_999))"
        let result = await DetectionTimeout.detect(Sleeper(seconds: marker), limit: .milliseconds(400))
        guard case .failure(let error) = result else { Issue.record("should time out"); return }
        #expect(error is SourceTimeout)
        try await Task.sleep(for: .milliseconds(400))
        #expect(try await Shell.run("/usr/bin/pgrep", ["-f", "sleep \(marker)"]).status == 1)
    }

    @Test func aQuickCheckIsNotTouched() async {
        guard case .success = await DetectionTimeout.detect(Sleeper(seconds: "0.05"), limit: .seconds(20)) else {
            Issue.record("should finish"); return
        }
        #expect(DetectionTimeout.seconds(background: true) > DetectionTimeout.seconds(background: false))
    }

    // MARK: The strip

    private func failures(_ errors: [String: String]) -> CheckFailures {
        CheckFailures(errors: errors, order: ["homebrew", "npm", "gem", "editors"], name: { $0.uppercased() })
    }

    @Test func theStripSaysWhoAndWhy() {
        let slow = SourceTimeout.message
        let one = failures(["npm": "No network."])
        #expect(one.title == "NPM couldn't be checked" && one.summary == "No network.")
        #expect(failures(["npm": slow, "homebrew": slow]).summary == "HOMEBREW and NPM took too long.")
        let four = failures(["gem": slow, "editors": slow, "npm": slow, "homebrew": slow])
        #expect(four.title == "4 sources couldn't be checked" && four.summary == "HOMEBREW, NPM and 2 more took too long.")
        #expect(failures(["gem": "x", "npm": slow, "homebrew": slow]).summary == "HOMEBREW, NPM and GEM had a problem.")
    }
}
