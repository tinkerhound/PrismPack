import SwiftUI
import AppKit

/// The Updates page: one tinted glass section per source, each collapsible,
/// with rows inside and an "Update all <section>" button on its header.
struct UpdatesPage: View {
    @EnvironmentObject var controller: UpdateController
    /// Comma-separated ids of collapsed sections, remembered between launches.
    @AppStorage("collapsedSections") private var collapsedRaw = ""
    @AppStorage("showHidden") private var showHidden = false
    static let roll = Animation.smooth(duration: 0.32)

    private var collapsed: Set<String> { Set(collapsedRaw.split(separator: ",").map(String.init)) }

    private func toggle(_ id: String) {
        var set = collapsed
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        withAnimation(Self.roll) { collapsedRaw = set.sorted().joined(separator: ",") }
    }

    /// Every source in display order, for menus that list sources one by one
    /// (the Installed page's Source filter).
    static let sourceOrder = ["homebrew", "mas", "macos", "caskOracle", "components", "sparkle", "custom",
                              "github", "tools", "pip", "npm", "cargo", "gem", "editors", "serato:lite", "serato:pro"]

    /// Sources too small for a section of their own share "Other"; each row
    /// keeps its own source icon and colour.
    static let otherSections: Set<String> = ["custom", "github", "serato:lite", "serato:pro"]

    /// Section order on this page: Other sits where Custom and GitHub were.
    static let order = ["homebrew", "mas", "macos", "caskOracle", "components", "sparkle", "other",
                        "tools", "pip", "npm", "cargo", "gem", "editors"]

    private var grouped: [(id: String, items: [UpdateItem])] {
        let visible = controller.visibleItems
        return Self.order.compactMap { id in
            let items = visible.filter { $0.pageSection == id }
            return items.isEmpty ? nil : (id, items)
        }
    }

    static func title(of sectionID: String) -> String {
        switch sectionID {
        case "tools": "Tools"
        case "editors": "Editor extensions"
        case "leftover": "Leftover drivers"
        case "hidden": "Hidden"
        case "other": "Other"
        case "serato:lite": "Serato DJ Lite"
        case "serato:pro": "Serato DJ Pro"
        default: UpdateController.sourceName(sectionID)
        }
    }

    @AppStorage("updatesLayout") private var layout = CardLayout.list
    @AppStorage(BetaOptions.cardStyleKey) private var cardStyle = CardStyle.standard
    @State private var showingFailures = false
    @AppStorage(Welcome.pendingKey) private var showWelcome = false

    var body: some View {
        VStack(spacing: 0) {
            let nothingToDo = controller.visibleItems.isEmpty && controller.visibleLeftovers.isEmpty
            let hiddenCount = controller.hiddenItems.count + controller.hiddenLeftovers.count
                + controller.hiddenAdoptions.count
            if nothingToDo && hiddenCount == 0 {
                UpToDateView()
            } else {
                ScrollView {
                    // More room between sections.
                    VStack(alignment: .leading, spacing: 20) {
                        if nothingToDo { UpToDateView(compact: true) }
                        ForEach(grouped, id: \.id) { group in
                            section(group.id, count: group.items.count, items: group.items) {
                                rows(for: group)
                            }
                        }
                        leftoverSection
                        hiddenSection
                    }
                    .padding(16)
                    // Collapse state lives in @AppStorage, whose changes land
                    // outside any withAnimation, so animate on the values
                    // themselves, on the whole list: the sections below glide
                    // with the one that's rolling instead of snapping.
                    .animation(Self.roll, value: collapsedRaw)
                    .animation(Self.roll, value: showHidden)
                    .animation(.easeInOut(duration: 0.14), value: layout)
                }
            }
        }
        // The banner and the error summary stay put; sections scroll under
        // them in glass.
        .pinnedHeader {
            VStack(spacing: 0) {
                // The page's controls first, as on the other pages, then the
                // banners.
                PageControls {
                    HStack {
                        Text("Click an app for details, release notes and hide options.")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        LayoutSwitch(layout: $layout)
                    }
                    if Welcome.showsBanner { renameBanner }
                    AdoptionBanner()
                    DuplicatesNote()
                }
            }
        }
        .pinnedHeader(edge: .bottom) { errorSummary }
        .toolbar { UpdatesToolbar() }
        .navigationSubtitle(subtitle)
    }

    private var subtitle: String {
        let count = controller.visibleItems.count
        let checked = controller.isSpinning ? "Checking…"
            : controller.state.lastCheck.map { "Checked \($0.formatted(.relative(presentation: .named)))" }
        let available = count == 0 ? "Up to date" : "\(count) available"
        return [checked, available].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private func rows(for group: (id: String, items: [UpdateItem])) -> some View {
        // Apps the App Store has to update itself collapse into one hand-off
        // row: per-app rows would offer a button that can't do anything.
        let handoff = group.items.filter { !$0.scriptedInstall && $0.sourceID == "mas" }
        let rows = group.items.filter { !handoff.contains($0) }
        if layout == .cards {
            // Cards inside each source's section; the App
            // Store hand-off is always the first card.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: BetaOptions.resolve(cardStyle).minimumWidth), spacing: 10)], spacing: 10) {
                if !handoff.isEmpty { AppStoreHandoffRow(items: handoff, asCard: true) }
                ForEach(rows) { item in UpdateRow(item: item, asCard: true) }
            }
            .padding(.bottom, 4)
            .transition(.opacity)
        } else {
            ForEach(rows) { item in
                UpdateRow(item: item)
                if item.id != rows.last?.id || !handoff.isEmpty { Divider() }
            }
            if !handoff.isEmpty { AppStoreHandoffRow(items: handoff) }
        }
    }

    // MARK: Sections

    private func section<Content: View>(_ id: String, count: Int, items: [UpdateItem] = [],
                                        expanded: Bool? = nil, onToggle: (() -> Void)? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        let style = SourceStyle.forSource(id)
        let isExpanded = expanded ?? !collapsed.contains(id)
        let title = Self.title(of: id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button { (onToggle ?? { toggle(id) })() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right")
                            .font(.caption.bold()).foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: 10)
                        GlassIconTile(style: style, size: 22)
                        Text(title).font(.headline)
                        Text("\(count)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 7).padding(.vertical, 1)
                            .background(style.color.opacity(0.25), in: Capsule())
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isExpanded ? "Hide \(title)" : "Show \(title)")
                headerButton(id: id, title: title, items: items)
            }
            .frame(height: 30)

            // The rows stay in the layout; their height rolls between zero and
            // natural size, clipped at the header, while they fade. Nothing
            // slides, so the wording fades in place as the section rolls.
            // A little room at the sides so the clip below doesn't cut the
            // buttons' glass edges.
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, 4)
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: isExpanded ? nil : 0, alignment: .top)
                .clipped()
                .opacity(isExpanded ? 1 : 0)
                .allowsHitTesting(isExpanded)
                .accessibilityHidden(!isExpanded)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .modifier(SectionPanel(color: style.color))
    }

    @ViewBuilder
    private func headerButton(id: String, title: String, items: [UpdateItem]) -> some View {
        let installable = items.filter { $0.scriptedInstall && !controller.isPinned($0) }
        if !installable.isEmpty {
            Button(installable.count > 1 ? "Update all \(title)" : "Update \(title)") {
                controller.updateAll(sectionID: id)
            }
            .glass().controlSize(.small).buttonBorderShape(.capsule)
        } else if id == "macos", !items.isEmpty {
            // macOS installs happen in System Settings.
            Button("Update macOS") {
                if let url = URL(string: SystemUpdateSource.settingsURL) { NSWorkspace.shared.open(url) }
            }
            .glass().controlSize(.small).buttonBorderShape(.capsule)
            .help("Opens Software Update in System Settings")
        } else if id == "mas", items.contains(where: { !$0.scriptedInstall }) {
            Button("Open App Store") { NSWorkspace.shared.open(URL(string: "macappstore://showUpdatesPage")!) }
                .glass().controlSize(.small).buttonBorderShape(.capsule)
        }
    }

    /// Third-party kexts in /Library/Extensions that macOS isn't loading.
    @ViewBuilder
    private var leftoverSection: some View {
        let leftovers = controller.visibleLeftovers
        if !leftovers.isEmpty {
            section("leftover", count: leftovers.count) {
                ForEach(leftovers) { kext in
                    LeftoverRow(kext: kext)
                    if kext.id != leftovers.last?.id { Divider() }
                }
            }
        }
    }

    /// Everything the user chose to ignore, collapsed by default.
    @ViewBuilder
    private var hiddenSection: some View {
        let items = controller.hiddenItems
        let kexts = controller.hiddenLeftovers
        let adoptions = controller.hiddenAdoptions
        if !items.isEmpty || !kexts.isEmpty || !adoptions.isEmpty {
            section("hidden", count: items.count + kexts.count + adoptions.count, expanded: showHidden,
                    onToggle: { withAnimation(Self.roll) { showHidden.toggle() } }) {
                // Dividers only between rows, never after the last one.
                ForEach(items) { item in
                    HiddenRow(item: item)
                    if item.id != items.last?.id || !kexts.isEmpty { Divider() }
                }
                ForEach(kexts) { kext in
                    HiddenLeftoverRow(kext: kext)
                    if kext.id != kexts.last?.id || !adoptions.isEmpty { Divider() }
                }
                ForEach(adoptions) { candidate in
                    HiddenAdoptionRow(candidate: candidate)
                    if candidate.id != adoptions.last?.id { Divider() }
                }
            }
        }
    }

    /// Replays the "UpdateScout is now PrismPack" pop-up.
    private var renameBanner: some View {
        Button {
            showWelcome = true
        } label: {
            // A rainbow strip, the same shape as the orange updates strip on
            // Installed and Discover.
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                Text("UpdateScout is now \(AppIdentity.name)")
                Text("·").foregroundStyle(.secondary)
                Text("See what's new").foregroundStyle(Color.accentColor)
                Spacer(minLength: 0)
            }
            .font(.callout)
            .strip(LinearGradient(colors: PrismBlur.spectrum.map { $0.opacity(0.22) },
                                  startPoint: .leading, endPoint: .trailing))
        }
        .buttonStyle(.plain)
        .help("Why the new name")
    }

    @ViewBuilder
    private var errorSummary: some View {
        // An error saved before Homebrew was known to be unavailable here
        // has nothing to fix; Setup explains it.
        let errors = controller.state.sourceErrors.filter { $0.key != "homebrew" || !HomebrewSource.isUnavailable() }
        if !errors.isEmpty {
            let failures = CheckFailures(errors: errors, order: Self.sourceOrder, name: UpdateController.sourceName)
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.orange.readable)
                VStack(alignment: .leading, spacing: 1) {
                    Text(failures.title).fontWeight(.semibold)
                    Text(failures.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button("Details") { showingFailures = true }
                    .buttonStyle(.link)
                    .popover(isPresented: $showingFailures, arrowEdge: .top) {
                        CheckFailuresView(failures: failures, lastGood: controller.state.lastGoodCheck).popupClose()
                    }
                Button(controller.isSpinning ? "Checking…" : "Try Again") { controller.checkNow() }
                    .glass().controlSize(.small)
                    .disabled(controller.isSpinning)
            }
            .font(.callout)
            // The same strip as "12 updates available" on the other pages.
            .strip(Color.orange.opacity(0.14))
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }
}

/// Which sources the last check couldn't read, in the page's order.
struct CheckFailures {
    let rows: [(id: String, name: String, message: String)]

    init(errors: [String: String], order: [String], name: (String) -> String) {
        rows = errors.map { ($0.key, name($0.key), $0.value) }
            .sorted { (order.firstIndex(of: $0.0) ?? .max, $0.1) < (order.firstIndex(of: $1.0) ?? .max, $1.1) }
    }

    var title: String {
        rows.count == 1 ? "\(rows[0].name) couldn't be checked" : "\(rows.count) sources couldn't be checked"
    }

    /// One source: its own message. More: who, and why when it's the same for all.
    var summary: String {
        if rows.count == 1 { return rows[0].message }
        let names = rows.map(\.name)
        let who = names.count == 2 ? names.joined(separator: " and ")
            : names.count == 3 ? "\(names[0]), \(names[1]) and \(names[2])"
            : "\(names[0]), \(names[1]) and \(names.count - 2) more"
        return who + (rows.allSatisfy { $0.message == SourceTimeout.message } ? " took too long." : " had a problem.")
    }
}

private struct CheckFailuresView: View {
    let failures: CheckFailures
    let lastGood: [String: Date]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Couldn't be checked").font(.headline)
            ForEach(failures.rows, id: \.id) { row in
                HStack(alignment: .top, spacing: 8) {
                    GlassIconTile(style: SourceStyle.forSource(row.id), size: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.name)
                        Text(row.message).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        if let date = lastGood[row.id] {
                            Text("Last checked \(date.formatted(.relative(presentation: .named)))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Text("Updates found earlier stay listed. The next check tries again.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
    }
}

/// Check Now and Update All, in the window's unified toolbar.
struct UpdatesToolbar: ToolbarContent {
    @EnvironmentObject var controller: UpdateController

    var body: some ToolbarContent {
        // Two separate items with a gap, so each sits in its own bubble
        // instead of both squeezed into one.
        ToolbarItem(placement: .primaryAction) {
            // A plain toolbar button, so it gets the system's own glass,
            // hover and press.
            // The arrow spins while any check runs (here or in the background).
            // Not disabled while checking: a dimmed button hid the spin.
            Button { if !controller.isChecking { controller.checkNow() } } label: {
                Label(controller.isSpinning ? "Checking…" : "Check Now", systemImage: "arrow.clockwise")
                    .spinning(controller.isSpinning)
            }
            .help(controller.isChecking ? "Checking…" : "Check every source for updates now")
        }
        if #available(macOS 26.0, *) {
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        ToolbarItem(placement: .primaryAction) {
            if controller.visibleItems.contains(where: { $0.scriptedInstall }) {
                // The system's toolbar glass, hover and press, with the
                // icon's colours as a faint blur inside.
                Button { controller.updateAll() } label: {
                    Text("Update All").fontWeight(.semibold)
                        .padding(.horizontal, 6)
                        .background { PrismBlur() }
                }
                .help("Update everything listed (major upgrades ask first)")
            }
        }
    }
}

/// "Everything is up to date": the app's prism, large, with a faint sheen.
struct UpToDateView: View {
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 6 : 12) {
            ZStack {
                PrismSheen().opacity(0.55).mask(PrismShape())
                PrismShape().stroke(.white.opacity(0.85), lineWidth: compact ? 1.5 : 2.5)
                PrismRidge().stroke(.white.opacity(0.7), lineWidth: compact ? 1 : 1.8)
            }
            .frame(width: compact ? 44 : 96, height: compact ? 40 : 86)
            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
            Text("Everything is up to date").font(compact ? .headline : .title2.weight(.semibold))
            if !compact {
                Text("PrismPack checks again on its own. Check Now looks right away.".replacingOccurrences(
                    of: "PrismPack", with: AppIdentity.name))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity)
        .padding(.vertical, compact ? 8 : 0)
    }
}

/// The prism outline: a triangle with softened corners.
struct PrismShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p.strokedPath(.init(lineWidth: 0.01, lineJoin: .round)).union(p)
    }
}

/// The off-centre ridge that makes the triangle read as a 3D prism.
struct PrismRidge: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let ridge = CGPoint(x: r.minX + r.width * 0.58, y: r.maxY - r.height * 0.22)
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: ridge)
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: ridge)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        return p
    }
}
