import AppKit
import SwiftUI

/// One Tool's visual language: paper and ink, plus one quiet green. See docs/UI-PLAN.md §2.
enum Theme {
    // MARK: Colours (each adapts to light and dark mode)

    static let canvas = Color.adaptive(light: 0xF7F5F1, dark: 0x1A1F1D)
    static let panel = Color.adaptive(light: 0xEFECE6, dark: 0x212826)
    static let surface = Color.adaptive(light: 0xFFFFFF, dark: 0x252C2A)
    static let well = Color.adaptive(light: 0xF1EEE8, dark: 0x1F2523)
    static let hairline = Color.adaptive(light: 0x000000, lightAlpha: 0.09, dark: 0xFFFFFF, darkAlpha: 0.10)
    static let ink = Color.adaptive(light: 0x1E2321, dark: 0xE9EDEA)
    static let secondaryInk = Color.adaptive(light: 0x5C6460, dark: 0xA2ACA7)
    static let accent = Color.adaptive(light: 0x2E4039, dark: 0xD3E2DA)
    static let onAccent = Color.adaptive(light: 0xF6F4F0, dark: 0x16201C)
    static let highlight = Color.adaptive(light: 0x3F7A64, dark: 0x86C2A8)
    /// Fills behind white text (selection, toggles, segmented controls). Same in both modes, so white text stays readable.
    static let control = Color.adaptive(light: 0x3F7A64, dark: 0x3F7A64)
    /// Text and ticks on `control`.
    static let onControl = Color.adaptive(light: 0xFFFFFF, dark: 0xFFFFFF)
    static let warning = Color.adaptive(light: 0xA4562A, dark: 0xE6A57E)

    // MARK: Metrics

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 20
        static let xl: CGFloat = 28
        static let xxl: CGFloat = 40
    }

    enum Radius {
        static let control: CGFloat = 8
        static let tile: CGFloat = 12
        static let stage: CGFloat = 18
    }

    /// The main column, margins included. The window has one fixed size (`MainWindow`),
    /// so this fills the space beside the 270 pt sidebar evenly.
    static let contentWidth: CGFloat = 930
}

extension Color {
    /// A colour that switches with the system appearance.
    static func adaptive(light: UInt32, lightAlpha: CGFloat = 1, dark: UInt32, darkAlpha: CGFloat = 1) -> Color {
        let lightColor = NSColor.fromHex(light, alpha: lightAlpha)
        let darkColor = NSColor.fromHex(dark, alpha: darkAlpha)
        return Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? darkColor : lightColor
        })
    }
}

extension NSColor {
    static func fromHex(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: alpha)
    }
}

// MARK: - Buttons

/// The one main action on a screen: filled ink.
struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, fullWidth: fullWidth)
    }
}

private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let fullWidth: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .foregroundStyle(Theme.onAccent)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.accent))
            .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.35)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
    }
}

/// Secondary actions: a hairline outline on the surface colour.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietButtonBody(configuration: configuration)
    }
}

private struct QuietButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(Theme.ink)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .fill(configuration.isPressed ? Theme.well : Theme.surface)
            )
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.hairline))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
    }
}

/// Small text actions ("Show in Finder", "Clear", "Start Over"): the accent green, no box.
struct TextLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TextLinkBody(configuration: configuration)
    }
}

private struct TextLinkBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .foregroundStyle(Theme.highlight)
            .underline(isHovered && isEnabled)
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

// MARK: - Small building blocks

/// A 1-point divider in the hairline colour.
struct Hairline: View {
    var vertical = false

    var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }
}

/// The small line above a page title: icon + context.
struct Eyebrow: View {
    let symbol: String
    let text: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 12))
            .foregroundStyle(Theme.secondaryInk)
            .labelStyle(.titleAndIcon)
    }
}

/// Eyebrow, a calm regular-weight title, and one explanatory line.
struct PageTitle: View {
    let eyebrowSymbol: String
    let eyebrow: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Eyebrow(symbol: eyebrowSymbol, text: eyebrow)
            Text(title)
                .font(.system(size: 30, weight: .regular))
                .tracking(-0.4)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.system(size: 14))
                .lineSpacing(3)
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A section heading followed by a hairline, used instead of heavy group boxes.
struct SectionHeading: View {
    let title: String
    var trailing: AnyView? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if let trailing { trailing }
            }
            Hairline()
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// A step number in a small circle. Ink when it is the step to do now, a tick once done, faint when later.
struct StepBadge: View {
    let number: Int
    var isDone = false
    var isActive = true

    var body: some View {
        ZStack {
            Circle().fill(isDone ? Theme.control : (isActive ? Theme.ink : Color.clear))
            if !isDone && !isActive { Circle().strokeBorder(Theme.hairline, lineWidth: 1.5) }
            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.onControl)
            } else {
                Text("\(number)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isActive ? Theme.canvas : Theme.secondaryInk)
            }
        }
        .frame(width: 20, height: 20)
        .animation(.easeOut(duration: 0.2), value: isDone)
        .accessibilityHidden(true)
    }
}

/// A numbered step heading: badge, title, hairline. Tool screens read 1 → 2 → 3, top to bottom.
struct StepHeading: View {
    let number: Int
    let title: String
    var isDone = false
    var isActive = true
    var trailing: AnyView? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: 10) {
                StepBadge(number: number, isDone: isDone, isActive: isActive)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isActive || isDone ? Theme.ink : Theme.secondaryInk)
                Spacer()
                if let trailing { trailing }
            }
            Hairline()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Step \(number): \(title)\(isDone ? ", done" : "")")
        .accessibilityAddTraits(.isHeader)
    }
}

/// A row of steps joined by short lines, with the current one in ink. Shows where you are at a glance.
struct StepTrail: View {
    let steps: [String]
    /// Zero-based. Steps before it show a tick.
    let current: Int

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, title in
                if index > 0 {
                    Capsule()
                        .fill(index <= current ? Theme.highlight.opacity(0.6) : Theme.hairline)
                        .frame(width: 24, height: 1.5)
                }
                HStack(spacing: 6) {
                    StepBadge(number: index + 1, isDone: index < current, isActive: index == current)
                    Text(title)
                        .font(.system(size: 13, weight: index == current ? .semibold : .regular))
                        .foregroundStyle(index == current ? Theme.ink : Theme.secondaryInk)
                        .lineLimit(1)
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of \(steps.count): \(steps[min(current, steps.count - 1)])")
    }
}

struct MetaItem: Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

/// Label/value columns split by hairlines, like a spec sheet.
struct MetaRow: View {
    let items: [MetaItem]

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Hairline(vertical: true).frame(height: 34)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.label)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondaryInk)
                        Text(item.value)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.ink)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, index == 0 ? 0 : Theme.Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, Theme.Space.m)
            Hairline()
        }
    }
}

/// A rounded drop area that lights up while files are dragged over it.
struct DropWell<Content: View>: View {
    let isTargeted: Bool
    let dashed: Bool
    let cornerRadius: CGFloat
    /// When set, the whole empty well is one big button: click anywhere to choose files.
    let onChoose: (() -> Void)?
    let content: Content
    @State private var isHovered = false

    init(isTargeted: Bool, dashed: Bool = true, cornerRadius: CGFloat = Theme.Radius.stage,
         onChoose: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.isTargeted = isTargeted
        self.dashed = dashed
        self.cornerRadius = cornerRadius
        self.onChoose = onChoose
        self.content = content()
    }

    private var isLit: Bool { isTargeted || (isHovered && onChoose != nil) }

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(isTargeted ? Theme.highlight.opacity(0.10) : (isLit ? Theme.highlight.opacity(0.05) : Theme.well))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(isTargeted ? Theme.highlight : (isLit ? Theme.highlight.opacity(0.55) : Theme.hairline),
                                  style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: dashed && !isTargeted ? [6, 5] : []))
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .onTapGesture { onChoose?() }
            .onHover { hovering in
                guard onChoose != nil else { return }
                isHovered = hovering
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
            .onChange(of: onChoose == nil) { _, isOff in
                // The well filled up while the pointer was over it: stop looking like a button.
                if isOff && isHovered { isHovered = false; NSCursor.pop() }
            }
            .animation(.easeOut(duration: 0.15), value: isLit)
    }
}

/// A tool's symbol on a softly tinted tile (the only place category colour appears).
struct ToolIcon: View {
    let tool: ToolID
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: tool.symbol)
            .font(.system(size: size * 0.46, weight: .regular))
            .foregroundStyle(tool.category.color)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.28)
                    .fill(tool.category.color.opacity(0.12))
            )
            .accessibilityHidden(true)
    }
}

/// A quiet, clickable row for a tool: icon, title and one line of explanation.
struct ToolRow: View {
    let tool: ToolID
    let highlighted: Bool
    let action: () -> Void
    @State private var isHovered = false

    init(tool: ToolID, highlighted: Bool = false, action: @escaping () -> Void) {
        self.tool = tool
        self.highlighted = highlighted
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.m) {
                ToolIcon(tool: tool, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tool.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Text(tool.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .fill(isHovered || highlighted ? Theme.ink.opacity(0.06) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(tool.title)
        .accessibilityHint(tool.subtitle)
    }
}

/// Lays children out left to right and wraps to a new line when the row is full (like words in a sentence).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let isFirst = rows[rows.count - 1].indices.isEmpty
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += isFirst ? size.width : size.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

// MARK: - Liquid Glass

extension View {
    /// Liquid Glass on macOS 26 and later; a frosted material on macOS 14 and 15.
    @ViewBuilder
    /// `tint` washes the glass with paper, for bars that sit over busy text.
    func glassSurface<S: Shape>(in shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(macOS 26, *) {
            let glass: Glass = tint.map { Glass.regular.tint($0) } ?? .regular
            glassEffect(interactive ? glass.interactive() : glass, in: shape)
        } else {
            background(shape.fill(.regularMaterial))
        }
    }
}
