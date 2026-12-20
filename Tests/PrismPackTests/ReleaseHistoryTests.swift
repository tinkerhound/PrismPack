import Foundation
import Testing
@testable import PrismPack

/// The release list behind Settings → Release notes, from text only.
struct ReleaseHistoryTests {
    @Test func parsesAndDropsDrafts() {
        let json = """
        [{"tag_name":"v2.0.0-beta.1","name":"PrismPack 2.0.0-beta.1","body":"## Hi","html_url":"https://x/1","published_at":"2026-11-05T10:00:00Z","draft":false,"prerelease":true},
         {"tag_name":"v9","name":null,"body":null,"html_url":"https://x/9","published_at":null,"draft":true,"prerelease":false},
         {"tag_name":"v1.8.0","name":"UpdateScout 1.8.0","body":null,"html_url":"https://x/2","published_at":"2026-10-01T10:00:00Z","draft":false,"prerelease":false}]
        """
        let entries = ReleaseHistory.parse(Data(json.utf8))
        #expect(entries.map(\.tag) == ["v2.0.0-beta.1", "v1.8.0"])
        #expect(entries[0].version == "2.0.0-beta.1" && entries[0].prerelease)
        #expect(entries[1].body == "" && entries[1].date != nil)
        #expect(ReleaseHistory.visible(entries, includePrereleases: false).map(\.tag) == ["v1.8.0"])
        #expect(ReleaseHistory.parse(Data("nonsense".utf8)).isEmpty)
    }
}
