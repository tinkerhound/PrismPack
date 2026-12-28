import AppKit
import Testing
@testable import PrismPack

/// Pop-ups that list items keep their buttons on screen.
@MainActor
struct AlertListTests {
    private func alert(_ count: Int) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Move \(count) items to the Trash?"
        alert.setList((1...count).map { "com.example.app\($0)" }, footer: "You can put them back.")
        alert.addButton(withTitle: "Move to Trash")
        alert.addButton(withTitle: "Cancel")
        alert.layout()
        return alert
    }

    @Test func longListsScroll() throws {
        let long = alert(500)
        #expect(long.window.frame.height < 500)
        let text = try #require((long.accessoryView as? NSScrollView)?.documentView as? NSTextView)
        #expect(text.string.hasSuffix("com.example.app500"))
    }

    @Test func shortListsStayPlain() {
        let short = alert(NSAlert.plainListLimit)
        #expect(short.accessoryView == nil)
        #expect(short.informativeText.contains("com.example.app15"))
        #expect(short.window.frame.height < 500)
    }
}
