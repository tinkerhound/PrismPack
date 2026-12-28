import AppKit

extension NSAlert {
    /// The most names shown as plain text; longer lists scroll in a box.
    static let plainListLimit = 15

    /// The names a pop-up is about, with a closing line. An alert grows with
    /// its text, so a long list would push the buttons off the screen.
    func setList(_ names: [String], footer: String) {
        guard names.count > Self.plainListLimit else {
            informativeText = names.joined(separator: "\n") + "\n\n" + footer
            return
        }
        informativeText = footer
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 320, height: 210)   // about 15 rows
        scroll.borderType = .bezelBorder
        scroll.autohidesScrollers = false
        if let text = scroll.documentView as? NSTextView {
            text.string = names.joined(separator: "\n")
            text.isEditable = false
            text.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            text.textColor = .labelColor
            text.textContainerInset = NSSize(width: 4, height: 6)
            text.setAccessibilityLabel("Items to move")
        }
        accessoryView = scroll
    }
}
