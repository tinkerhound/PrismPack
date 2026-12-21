import SwiftUI
import AppKit

/// Full Disk Access (Phase 9). An app can't add itself to the list, and
/// macOS keeps the signature of the copy that was added: switching an old
/// entry off and on doesn't cover a new build (31 Oct 2026 test). So this
/// opens the Settings page next to a small window holding *this* copy's icon,
/// to drag into the list.
enum FullDiskAccess {
    private static var panel: NSPanel?

    /// Whether this running copy has Full Disk Access. macOS has no API for
    /// it; the system privacy database opens only with it, so open it and
    /// close it at once, reading nothing. A new grant shows after a relaunch.
    /// The Safari folder is not checked: access to that folder alone (Files &
    /// Folders) is not Full Disk Access.
    static var isGranted: Bool {
        let fd = open("/Library/Application Support/com.apple.TCC/TCC.db", O_RDONLY)
        if fd >= 0 { Darwin.close(fd) }
        return isFullAccess(privacyDatabaseOpens: fd >= 0, safariFolderOpens: false)
    }

    /// The rule, apart from the file checks so it can be tested: only the
    /// privacy database opening counts. A readable Safari folder never does.
    static func isFullAccess(privacyDatabaseOpens: Bool, safariFolderOpens: Bool) -> Bool {
        privacyDatabaseOpens
    }

    /// macOS 27.3 reworked the privacy lists (Files & Folders, Full Disk
    /// Access, System & App Protection Override).
    static var isMacOS27_3OrLater: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))
    }

    static let purpose = "Apps keep their data in folders macOS guards, so other apps can't change them. With Full Disk Access, \(AppIdentity.name) can move an app's data folders to the Trash when you remove the app or clean up orphaned files. Without it, those folders are listed with Show in Finder so you can move them yourself. Updates and installs never need it."

    /// How to switch it off again, for the macOS in use.
    static var disableSteps: String {
        isMacOS27_3OrLater
            ? "To turn it off: System Settings, Privacy & Security, Full Disk Access, select \(AppIdentity.name) and click \u{2212}."
            : "To turn it off: System Settings, Privacy & Security, Full Disk Access, switch \(AppIdentity.name) off."
    }

    /// How to allow it, for the macOS in use.
    static var allowSteps: String {
        isMacOS27_3OrLater
            ? "Click Allow\u{2026}, then in Full Disk Access click +, choose \(AppIdentity.name), choose Bypass System Protections and confirm."
            : "Click Allow\u{2026}, then drag the \(AppIdentity.name) icon from the small window into the Full Disk Access list and switch it on."
    }

    /// Shown on macOS 27.3 and later, where Apple's confirmation is strongly worded.
    static var warningNote: String {
        "macOS 27.3 warns that the app can read, change, delete and export all your data, view hidden and recently deleted photos, and browse as you on websites. That describes what Full Disk Access allows in general, not something macOS found in \(AppIdentity.name). \(AppIdentity.name) uses it only to move leftover folders to the Trash. The photos and browsing items come with the access and can't be left out."
    }

    /// Opens System Settings on the page with the list. Untested on 27.3. The
    /// old `com.apple.preference.security` address is gone: Apple's 27.3
    /// release notes say it is no longer supported.
    static func openSystemSettingsPage() {
        let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles")!
        NSWorkspace.shared.open(url)
    }

    static func openSettings() {
        openSystemSettingsPage()
        showHelper()
    }

    static func showHelper() {
        if let panel { panel.orderFrontRegardless(); return }
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 360),
                        styleMask: [.titled, .closable, .fullSizeContentView, .utilityWindow],
                        backing: .buffered, defer: false)
        p.titlebarAppearsTransparent = true
        p.title = "Allow \(AppIdentity.name)"
        // Above System Settings, so the icon stays reachable while dragging.
        p.isFloatingPanel = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: FullDiskAccessHelper { close() })
        // The panel follows its content's height (five steps and the 27.3
        // note were clipped at a fixed 360).
        host.sizingOptions = [.preferredContentSize]
        p.contentViewController = host
        // On the display of the window the user clicked from (it opened on the
        // main display even when that was somewhere else, 25 Nov 2026).
        let screen = (NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main)?.visibleFrame
        let height = panelHeight(fitting: host.view.fittingSize.height,
                                 available: (screen?.height ?? 800) - 40)
        p.setContentSize(NSSize(width: 340, height: height))
        if let screen {
            // Top-left, so a taller panel grows downwards and stays on screen.
            p.setFrameTopLeftPoint(NSPoint(x: screen.maxX - 360, y: screen.maxY - 20))
        }
        panel = p
        p.orderFrontRegardless()
    }

    /// The helper panel's height: what its content needs, at least the old
    /// 360, at most what fits on the screen.
    static func panelHeight(fitting: CGFloat, available: CGFloat) -> CGFloat {
        min(max(360, fitting.rounded(.up)), max(360, available))
    }

    static func close() {
        panel?.close()
        panel = nil
    }
}

private struct FullDiskAccessHelper: View {
    let onClose: () -> Void
    private let appURL = Bundle.main.bundleURL
    private let new27 = FullDiskAccess.isMacOS27_3OrLater

    var body: some View {
        VStack(spacing: 14) {
            icon
            Text(new27 ? "Add \(AppIdentity.name) to Full Disk Access" : "Drag this icon into the list").font(.headline)
            Text("macOS guards each app's data folders. Only apps you allow in System Settings may move them to the Trash for you. This is optional.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                // Safe here: the panel has a fixed width, unlike the pages.
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                if new27 {
                    step(1, "Click Open System Settings. It goes to Privacy & Security.")
                    step(2, "Click Full Disk Access, click +, and choose \(AppIdentity.name). Show in Finder finds it for you.")
                    step(3, "Click Bypass System Protections, read the warning, then click Turn On Full Disk Access.")
                    step(4, "Enter your password and click Modify Settings.")
                    step(5, "Quit \(AppIdentity.name) and open it again (or click Quit Now if macOS offers it), then click the prism in the menu bar.")
                } else {
                    step(1, "Open System Settings. It goes straight to Privacy & Security, Full Disk Access. (In Settings' own search it is listed as \"Allow applications to access all user files\".)")
                    step(2, "Drag the icon above into the list, or click + and choose \(AppIdentity.name), and make sure its switch is on.")
                    step(3, "If macOS asks, choose Quit & Reopen. \(AppIdentity.name) restarts in the menu bar: click the prism to open the window again.")
                }
            }
            if new27 {
                Text(FullDiskAccess.warningNote).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Close", action: onClose).glass()
                if new27 {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([appURL]) }.glass()
                }
                Spacer()
                Button("Open System Settings") { FullDiskAccess.openSystemSettingsPage() }.glassProminent(.blue)
            }
        }
        .padding(20)
        .padding(.top, 8)
        .frame(width: 340)
    }

    @ViewBuilder private var icon: some View {
        let image = Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path)).resizable().frame(width: 80, height: 80)
        if new27 {
            // macOS 27.3 no longer takes a dragged icon: only +.
            image
        } else {
            // A plain file URL. `NSItemProvider(contentsOf:)` offered a file
            // copy, which System Settings' list ignored (31 Oct 2026).
            image.onDrag { NSItemProvider(object: appURL as NSURL) }
                .help("Drag into the list in System Settings")
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n).").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            Text(text).font(.callout)
                // Safe here: the panel has a fixed width, unlike the pages.
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
