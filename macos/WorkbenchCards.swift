import SwiftUI

let workbenchAmber = Color(nsColor: NSColor(name: nil) { appearance in
    if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
        return NSColor(srgbRed: 1, green: 0.77, blue: 0.43, alpha: 1)
    }
    return NSColor(srgbRed: 0.53, green: 0.30, blue: 0.045, alpha: 1)
})

// Shared by the three workbench pages. Keep the floating desktop surfaces independent.
private struct WorkbenchCardSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pulseStyle) private var theme
    @Environment(\.colorSchemeContrast) private var contrast
    let inset: CGFloat
    let accent: Color?
    let selected: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
        content.padding(inset).frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(scheme == .dark ? Color(red: 0.145, green: 0.16, blue: 0.18) : Color.white)
                shape.fill(theme.accent.opacity(scheme == .dark ? 0.028 : 0.009))
                if let accent {
                    shape.fill(LinearGradient(colors: [accent.opacity(scheme == .dark ? 0.12 : 0.09), .clear],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .overlay {
                shape.strokeBorder(selected ? theme.accent : Color.primary.opacity(contrast == .increased ? 0.38 : 0.10), lineWidth: selected ? 1.6 : 1)
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    func workbenchCard(inset: CGFloat = 20, accent: Color? = nil, selected: Bool = false) -> some View {
        modifier(WorkbenchCardSurface(inset: inset, accent: accent, selected: selected))
    }
}

struct WorkbenchMeter: View {
    let fraction: Double
    var tint: Color? = nil
    @Environment(\.pulseStyle) private var theme
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.09))
                Capsule().fill(tint ?? theme.accent).frame(width: geometry.size.width * min(1, max(0, fraction)))
            }
        }.frame(height: 6).accessibilityHidden(true)
    }
}

struct WorkbenchRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        @Environment(\.pulseStyle) private var theme
        let configuration: ButtonStyle.Configuration
        @State private var hovering = false
        var body: some View {
            configuration.label
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(theme.accent.opacity(configuration.isPressed ? 0.12 : hovering ? 0.06 : 0))
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

struct WorkbenchCardLink: View {
    @Environment(\.pulseStyle) private var theme
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
            }.font(.callout.weight(.medium)).foregroundStyle(theme.accent).padding(4)
        }.buttonStyle(WorkbenchRowButtonStyle())
    }
}

/// Keep glass on navigation and controls. The content layer uses an opaque
/// background for legibility and never needs a continuous rendering loop.
struct PulseBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pulseStyle) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body: some View {
        ZStack {
            (scheme == .light ? Color(white: 0.967) : Color(white: 0.103))
            if theme.material != .solid && !reduceTransparency {
                LinearGradient(colors: [theme.accent.opacity(0.055), .clear, theme.companion.opacity(0.045)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [theme.accent.opacity(0.09 + theme.tintAmount * 0.25), .clear],
                               center: UnitPoint(x: 0.04, y: 0.18), startRadius: 5, endRadius: 370)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct PulseNavigationSurface: ViewModifier {
    @Environment(\.pulseStyle) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pulseLowPower) private var lowPower
    var radius: CGFloat = 22

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if theme.material == .solid || reduceTransparency || contrast == .increased {
            content.background(Color(nsColor: .controlBackgroundColor), in: shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.35 : 0.11)).allowsHitTesting(false) }
        } else if #available(macOS 26.0, *), theme.material == .liquid {
            content.glassEffect(.regular.tint(theme.accent.opacity(theme.tintAmount * 0.46)), in: shape)
                .overlay {
                    GlassRim(radius: radius, motion: theme.effectiveMotion(reduceMotion: reduceMotion, lowPower: lowPower))
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
        } else {
            content.background(.regularMaterial, in: shape)
                .overlay { shape.strokeBorder(Color.primary.opacity(0.09)).allowsHitTesting(false) }
        }
    }
}

struct PulseLayoutControl: View {
    let layout: OverviewLayout
    let select: (OverviewLayout) -> Void
    @Environment(\.pulseStyle) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pulseLowPower) private var lowPower
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Namespace private var selection

    private var motion: PulseMotion {
        theme.effectiveMotion(reduceMotion: reduceMotion, lowPower: lowPower)
    }
    private var animation: Animation? {
        switch motion {
        case .natural: return .snappy(duration: 0.28)
        case .subtle: return .easeOut(duration: 0.14)
        case .still: return nil
        }
    }
    private var liquid: Bool { theme.material == .liquid && !reduceTransparency && contrast != .increased }
    var body: some View {
        Group {
            if #available(macOS 26.0, *), liquid {
                GlassEffectContainer(spacing: 4) { buttons }
            } else { buttons }
        }
        .padding(3)
        .background(.primary.opacity(0.055), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("总览布局", "Overview layout"))
    }

    private var buttons: some View {
        HStack(spacing: 4) {
            ForEach(OverviewLayout.allCases) { item in
                let chosen = layout == item
                Button { if !chosen { select(item) } } label: {
                    let glyph = Image(systemName: item.symbol)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(chosen ? theme.accent : Color.secondary)
                        .frame(width: 38, height: 28).contentShape(Capsule())
                    if #available(macOS 26.0, *), liquid, chosen {
                        // Inside GlassEffectContainer an independent backdrop is
                        // elevated above its siblings. Embed the symbol in the glass.
                        glyph.glassEffect(.regular.tint(theme.accent.opacity(theme.tintAmount))
                            .interactive(motion == .natural), in: .capsule)
                            .glassEffectID("selection", in: selection)
                    } else {
                        glyph.background {
                            if chosen {
                                Capsule().fill(Color(nsColor: .controlBackgroundColor))
                                    .matchedGeometryEffect(id: "selection", in: selection)
                            }
                        }
                    }
                }.buttonStyle(.plain)
                    .accessibilityLabel(item.title).accessibilityAddTraits(chosen ? .isSelected : [])
                    .help(item.title)
            }
        }.animation(animation, value: layout)
    }
}

/// A local, non-hit-testing rim above the native material. Only the masked
/// border changes. No display link, global mouse monitor or SwiftUI state.
private struct GlassRim: NSViewRepresentable {
    let radius: CGFloat
    let motion: PulseMotion
    func makeNSView(context: Context) -> GlassRimView { GlassRimView() }
    func updateNSView(_ view: GlassRimView, context: Context) {
        view.configure(radius: radius, motion: motion)
    }
}

final class GlassRimView: NSView {
    private let gleam = CAGradientLayer()
    private let outline = CAShapeLayer()
    private var tracking: NSTrackingArea?
    private var motion = PulseMotion.still
    private var radius: CGFloat = 0
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(false)
        gleam.type = .radial
        gleam.colors = [NSColor.white.withAlphaComponent(0.82).cgColor,
                        NSColor.white.withAlphaComponent(0.26).cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        gleam.locations = [0, 0.48, 1]
        gleam.opacity = 0
        outline.fillColor = nil
        outline.strokeColor = NSColor.white.cgColor
        outline.lineWidth = 1.35
        gleam.mask = outline
        layer?.addSublayer(gleam)
    }
    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(radius: CGFloat, motion: PulseMotion) {
        if self.radius != radius { self.radius = radius; needsLayout = true }
        if self.motion != motion { self.motion = motion; updateTrackingAreas() }
    }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gleam.frame = bounds
        outline.frame = gleam.bounds
        let rect = outline.bounds.insetBy(dx: 0.8, dy: 0.8)
        if !rect.isEmpty {
            outline.path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        outline.contentsScale = window?.backingScaleFactor ?? 2
        CATransaction.commit()
    }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); updateTrackingAreas() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking); self.tracking = nil }
        gleam.opacity = 0
        guard window != nil, motion != .still else { return }
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect]
        if motion == .natural { options.insert(.mouseMoved) }
        let next = NSTrackingArea(rect: .zero, options: options, owner: self)
        addTrackingArea(next)
        tracking = next
    }
    override func mouseEntered(with event: NSEvent) { illuminate(event) }
    override func mouseMoved(with event: NSEvent) { illuminate(event) }
    override func mouseExited(with event: NSEvent) { gleam.opacity = 0 }

    private func illuminate(_ event: NSEvent) {
        guard tracking != nil, bounds.width > 0, bounds.height > 0 else { return }
        let point = convert(event.locationInWindow, from: nil)
        let start = CGPoint(x: point.x / bounds.width, y: point.y / bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gleam.startPoint = start
        gleam.endPoint = CGPoint(x: start.x + 138 / bounds.width, y: start.y + 138 / bounds.height)
        gleam.opacity = motion == .natural ? 0.78 : 0.40
        CATransaction.commit()
    }
}
