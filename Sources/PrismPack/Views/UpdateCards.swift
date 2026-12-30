import SwiftUI
import AppKit
import CoreImage

// MARK: - Letter icons

/// An item's own slight variation of its source's colour, so two cards side
/// by side differ but still read as Homebrew brown or npm red.
struct ItemGradient {
    let name: String
    let color: Color

    /// The same on every launch, unlike `hashValue`.
    private var seed: Int { name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } }
    private var shift: CGFloat { (seed % 2 == 0 ? -1 : 1) * CGFloat(9 + seed % 8) / 360 }

    /// Behind white text.
    var fill: LinearGradient {
        let base = color.prominentFill
        return gradient(base.varied(hue: shift, brightness: 1.18), base.varied(hue: -shift, brightness: 0.74))
    }

    /// For a letter on glass.
    var ink: LinearGradient {
        let base = color.readable
        return gradient(base.varied(hue: shift, brightness: 1.12), base.varied(hue: -shift, brightness: 0.86))
    }

    private func gradient(_ a: Color, _ b: Color) -> LinearGradient {
        let lean = CGFloat(seed % 5) * 0.12
        return LinearGradient(colors: [a, b], startPoint: UnitPoint(x: lean, y: 0), endPoint: UnitPoint(x: 1 - lean, y: 1))
    }
}

private extension Color {
    func varied(hue: CGFloat, brightness: CGFloat) -> Color {
        let base = NSColor(self)
        return Color(nsColor: NSColor(name: nil) { appearance in
            var c = base
            appearance.performAsCurrentDrawingAppearance { c = base.usingColorSpace(.sRGB) ?? base }
            let h = (c.hueComponent + hue + 1).truncatingRemainder(dividingBy: 1)
            return NSColor(hue: h, saturation: c.saturationComponent,
                           brightness: min(1, c.brightnessComponent * brightness), alpha: 1)
        })
    }
}

extension View {
    /// Liquid Glass in any shape; a material before macOS 26.
    @ViewBuilder
    func glassPanel<S: InsettableShape>(_ shape: S) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.3), lineWidth: 0.8))
        }
    }
}

/// The icon of anything without one of its own: its first letter in its
/// source's colour, with the source's symbol in the corner. One rule for
/// every source.
struct LetterTile: View {
    let name: String
    let style: SourceStyle
    var size: CGFloat = 32
    var glass = false
    /// Off on Picture cards, where the whole card is in the source's colour.
    var badge = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.9 * 0.27, style: .continuous)
        let gradient = ItemGradient(name: name, color: style.color)
        let letter = Text(LetterIcon.letter(of: name))
            .font(.system(size: size * 0.46, weight: .bold, design: .rounded))
            .frame(width: size * 0.9, height: size * 0.9)
        Group {
            if glass {
                letter.foregroundStyle(gradient.ink).glassPanel(shape)
            } else {
                letter.foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                    .background(gradient.fill, in: shape)
                    .overlay(shape.strokeBorder(.white.opacity(0.35), lineWidth: 0.6))
            }
        }
        .overlay(alignment: .bottomTrailing) { if badge { corner } }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var corner: some View {
        let side = max(13, size * 0.38)
        let shape = RoundedRectangle(cornerRadius: side * 0.3, style: .continuous)
        return Image(systemName: style.symbol)
            .font(.system(size: side * 0.52, weight: .semibold))
            .foregroundStyle(style.color.readable)
            .frame(width: side, height: side)
            .background(Color(nsColor: .controlBackgroundColor), in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
            .offset(x: side * 0.22, y: side * 0.22)
    }
}

/// An update's icon on the Updates page: the app's own, the Apple logo for
/// macOS, else its letter.
struct UpdateIcon: View {
    let item: UpdateItem
    var size: CGFloat = 32
    var onPicture = false
    @AppStorage(BetaOptions.letterIconKey) private var stored = LetterIcon.standard

    /// Whether this item is drawn as a letter.
    @MainActor static func isLetter(_ item: UpdateItem) -> Bool {
        item.sectionID != "macos" && item.appPath.flatMap { IconCache.shared.icon(forApp: $0) } == nil
    }

    var body: some View {
        if Self.isLetter(item) {
            LetterTile(name: item.name, style: SourceStyle.forSource(item.sectionID), size: size,
                       glass: BetaOptions.resolve(stored).isGlass(onPicture: onPicture), badge: !onPicture)
        } else {
            RowIcon(name: item.name, appPath: item.appPath, sectionID: item.sectionID, size: size)
        }
    }
}

// MARK: - Card pieces

/// "1.0 → 1.1"; only the new version when both don't fit, cut in the middle
/// if even that is too long. The tooltip has both in full.
struct VersionChange: View {
    let item: UpdateItem
    let cardStyle: CardStyle

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text("\(item.installedVersion) → \(item.latestVersion)")
            Text("→ \(item.latestVersion)").truncationMode(.middle)
        }
        // A size smaller on the narrow tiles, so "1.9.8 → 2.0.0" fits.
        .font(.system(size: cardStyle == .compact ? 12 : 11, weight: .medium)).monospacedDigit().lineLimit(1)
        // The source's colour; plain on a Picture card's glass.
        .foregroundStyle(cardStyle == .picture ? Color.primary : SourceStyle.forSource(item.sectionID).color.readable)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("\(item.installedVersion) → \(item.latestVersion)")
        .accessibilityElement()
        .accessibilityLabel("\(item.installedVersion) to \(item.latestVersion)")
    }
}

/// One update as a card, in the chosen style. `footer` is the version and
/// button (or the progress); `badges` are the warnings.
struct UpdateCard<Footer: View, Badges: View>: View {
    let item: UpdateItem
    let cardStyle: CardStyle
    /// Release notes, or pinned and caveat notes. Compact only.
    let note: String?
    @ViewBuilder var footer: () -> Footer
    @ViewBuilder var badges: () -> Badges

    @AppStorage(BetaOptions.letterIconKey) private var letterIcon = LetterIcon.standard
    private static var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }
    private var style: SourceStyle { SourceStyle.forSource(item.sectionID) }

    var body: some View {
        switch cardStyle {
        case .compact: compact
        case .square: square
        case .picture: picture
        }
    }

    private var name: some View {
        Text(item.name).font(.body.weight(.semibold)).lineLimit(1).help(item.name)
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                UpdateIcon(item: item, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    name
                    if let note { Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                badges()
            }
            footer().frame(minHeight: 22)
        }
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.primary.opacity(0.05), in: Self.shape)
    }

    private var square: some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .overlay {
                VStack(spacing: 6) {
                    UpdateIcon(item: item, size: 70).frame(maxHeight: .infinity)
                    name
                    footer().frame(minHeight: 22)
                }
                .padding(10)
            }
            .overlay(alignment: .topTrailing) { badges().padding(8) }
            .background(Color.primary.opacity(0.05), in: Self.shape)
    }

    private var picture: some View {
        let isLetter = UpdateIcon.isLetter(item)
        return Color.clear.aspectRatio(1, contentMode: .fit)
            .background { PictureBackdrop(item: item, isLetter: isLetter).clipShape(Self.shape) }
            .overlay {
                Group {
                    if isLetter, !BetaOptions.resolve(letterIcon).isGlass(onPicture: true) {
                        Text(LetterIcon.letter(of: item.name))
                            .font(.system(size: 68, weight: .bold, design: .rounded))
                            .foregroundStyle(.white).shadow(color: .black.opacity(0.28), radius: 4, y: 2)
                            .accessibilityHidden(true)
                    } else {
                        UpdateIcon(item: item, size: 70, onPicture: true)
                    }
                }
                .frame(maxHeight: .infinity)
                .padding(.bottom, 60)
            }
            .overlay(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    footer().frame(minHeight: 22)
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .glassPanel(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .padding(5)
            }
            .overlay(alignment: .topTrailing) { badges().padding(8) }
            .overlay(Self.shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
    }
}

/// Behind a Picture card: the app's own icon enlarged and blurred, or a
/// gradient in the source's colour.
private struct PictureBackdrop: View {
    let item: UpdateItem
    let isLetter: Bool

    var body: some View {
        ZStack {
            Rectangle().fill(ItemGradient(name: item.name, color: SourceStyle.forSource(item.sectionID).color).fill)
            if !isLetter, let path = item.appPath, let image = IconCache.shared.backdrop(forApp: path) {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                RadialGradient(colors: [.white.opacity(0.34), .clear], center: .topLeading, startRadius: 0, endRadius: 130)
            }
        }
    }
}

enum IconBackdrop {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// The middle of an icon (inside its own margin), blurred once and kept
    /// small: a live blur on every card would be drawn at each scroll.
    static func make(from icon: NSImage) -> NSImage? {
        let side = 64
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let whole = icon.size
        icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side),
                  from: NSRect(x: whole.width * 0.17, y: whole.height * 0.17, width: whole.width * 0.66, height: whole.height * 0.66),
                  operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let cg = bitmap.cgImage else { return nil }
        let input = CIImage(cgImage: cg)
        let blurred = input.clampedToExtent().applyingGaussianBlur(sigma: 9)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.3])
            .cropped(to: input.extent)
        guard let out = context.createCGImage(blurred, from: input.extent) else { return nil }
        return NSImage(cgImage: out, size: NSSize(width: side, height: side))
    }
}
