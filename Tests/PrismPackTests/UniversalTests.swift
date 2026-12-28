import Foundation
import Testing
@testable import PrismPack

/// One app for Apple silicon and Intel: each Mac gets downloads it can run.
struct UniversalTests {
    private func pick(_ names: [String], _ processor: Processor) -> String? {
        let release = GitHubAPI.Release(tag: "v1", notes: nil, htmlURL: "",
                                        assets: names.map { GitHubAPI.Asset(name: $0, url: "https://x/\($0)", size: 1) })
        return GitHubAPI.pickAsset(release, for: processor)?.name
    }

    @Test func gitHubDownloadsMatchTheProcessor() {
        let both = ["App-arm64.dmg", "App-x86_64.dmg"]
        #expect(pick(both, .intel) == "App-x86_64.dmg")
        #expect(pick(both, .appleSilicon) == "App-arm64.dmg")
        #expect(pick(["App-aarch64.zip"], .intel) == nil)
        #expect(pick(["App-intel.dmg"], .appleSilicon) == nil)
        #expect(pick(["App.dmg", "App-arm64.dmg"], .intel) == "App.dmg")
        #expect(pick(["App-universal.zip", "App-arm64.dmg"], .intel) == "App-universal.zip")
        // Naming both means universal.
        #expect(pick(["App-arm64-x86_64.dmg"], .intel) == "App-arm64-x86_64.dmg")
        #expect(pick(["App-arm64-x86_64.dmg"], .appleSilicon) == "App-arm64-x86_64.dmg")
    }

    @Test func intelNeverGetsAWindowsDownload() {
        #expect(pick(["App-win-x64.zip", "App-mac.zip"], .intel) == "App-mac.zip")
        #expect(pick(["App-win-x64.zip", "App-linux-amd64.zip"], .intel) == nil)
        #expect(pick(["App-darwin-x64.zip"], .intel) == "App-darwin-x64.zip")
        #expect(pick(["Winner.dmg"], .intel) == "Winner.dmg")
    }

    @Test func extensionsMatchTheProcessor() {
        func usable(_ platform: String?, _ processor: Processor) -> Bool {
            Marketplace.usable(platform.map { ["targetPlatform": $0] } ?? [:], engine: nil, on: processor)
        }
        #expect(usable("darwin-x64", .intel) && !usable("darwin-arm64", .intel))
        #expect(usable("darwin-arm64", .appleSilicon) && !usable("darwin-x64", .appleSilicon))
        #expect(usable(nil, .intel) && usable("universal", .intel))
    }

    @Test func sparkleSkipsAppleSiliconOnlyReleasesOnIntel() {
        #expect(!AppcastParser.meetsHardwareRequirements(["arm64"], on: .intel))
        #expect(AppcastParser.meetsHardwareRequirements([], on: .intel))
        #expect(AppcastParser.meetsHardwareRequirements(["arm64"], on: .appleSilicon))
    }

    @Test func anAppThatCannotOpenIsRefused() {
        let arm = NSBundleExecutableArchitectureARM64, intel = NSBundleExecutableArchitectureX86_64
        #expect(!Processor.intel.runs(architectures: [arm]))
        #expect(Processor.intel.runs(architectures: [arm, intel]))
        #expect(Processor.intel.runs(architectures: nil))
        #expect(Processor.appleSilicon.runs(architectures: [intel]))
    }

    @Test func variationNames() {
        #expect(CaskIndex.variationKey(macOS: 14, on: .intel) == "sonoma")
        #expect(CaskIndex.variationKey(macOS: 26, on: .appleSilicon) == "arm64_tahoe")
        #expect(CaskIndex.variationKey(macOS: 99, on: .intel) == nil)
    }

    private let casks = Data("""
    [{"token":"same","name":["Same"],"version":"1.0","variations":{}},
     {"token":"older","name":["Older"],"version":"2.0","url":"https://x/arm.dmg",
      "variations":{"sonoma":{"version":"1.5","url":"https://x/intel.dmg"}}},
     {"token":"nothere","name":["Not here"],"version":"3.0","variations":{"sonoma":{"version":null}}},
     {"token":"gone","name":["Gone"],"version":"3.0","variations":{"sonoma":{"disabled":true}}},
     {"token":"armonly","name":["Arm only"],"version":"4.0","depends_on":{"arch":[{"type":"arm","bits":64}]}},
     {"token":"intelonly","name":["Intel only"],"version":"5.0","depends_on":{"arch":[{"type":"intel","bits":64}]}}]
    """.utf8)

    @Test func homebrewDetailsFollowTheMac() throws {
        let intel = try CaskIndex.parse(casks, variation: "sonoma", on: .intel)
        #expect(intel.map(\.token) == ["same", "older", "intelonly"])
        #expect(intel[1].version == "1.5" && intel[1].url == "https://x/intel.dmg")
        let arm = try CaskIndex.parse(casks, variation: "arm64_golden_gate", on: .appleSilicon)
        #expect(arm.map(\.version) == ["1.0", "2.0", "3.0", "3.0", "4.0", "5.0"])
    }

    @Test func discoverFollowsTheMac() throws {
        #expect(try DiscoverCatalog.testCasks(casks, variation: "sonoma", on: .intel)
                == ["same": "1.0", "older": "1.5", "intelonly": "5.0"])
        #expect(try DiscoverCatalog.testCasks(casks, variation: "arm64_golden_gate", on: .appleSilicon).count == 6)
    }

    @Test func homebrewIsOnlyUnavailableOnIntelWithoutACopy() {
        #expect(HomebrewSource.isUnavailable(on: .intel, brew: nil))
        #expect(!HomebrewSource.isUnavailable(on: .intel, brew: "/usr/local/bin/brew"))
        #expect(!HomebrewSource.isUnavailable(on: .appleSilicon, brew: nil))
    }

    @Test func setupWithoutHomebrew() {
        func tool(_ id: String, installed: Bool = false, optional: Bool = false) -> DependencyManager.Dependency {
            .init(id: id, name: id, purpose: "Checks", installed: installed, brewFormula: id == "brew" ? nil : id,
                  manualURL: id == "brew" ? "https://brew.sh" : nil, optional: optional)
        }
        let tools = [tool("brew"), tool("mas"), tool("node", optional: true), tool("rust", installed: true, optional: true)]
        let intel = DependencyManager.adjusted(tools, homebrewUnavailable: true)
        #expect(intel.map(\.id) == ["brew", "mas", "rust"])
        #expect(intel[0].unavailable && intel[0].inSetup && intel[0].optional && intel[0].manualURL == nil)
        #expect(intel[1].brewFormula == nil && intel[1].manualURL == MASSource.releasesURL && !intel[1].optional)
        #expect(DependencyManager.adjusted(tools, homebrewUnavailable: false).map(\.id) == tools.map(\.id))
    }

    @Test func masIsFoundWhereverItsInstallersPutIt() {
        #expect(Shell.searchDirs(for: "mas").suffix(2) == ["/usr/local/opt/mas/bin", "/opt/local/bin"])
        #expect(!Shell.searchDirs(for: "npm").contains("/opt/local/bin"))
    }
}
