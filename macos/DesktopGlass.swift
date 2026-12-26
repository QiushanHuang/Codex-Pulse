import AppKit
import SwiftUI

private let readableClearTint = NSColor(name:nil) { appearance in
    appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? .black : .white
}

extension DesktopGlassAppearance {
    var nativeTint:NSColor? {
        guard tintStrength > 0.005 else{return nil}
        let color = material == .clear ? readableClearTint : NSColor.windowBackgroundColor
        guard let accentInk, tintAmount > 0.001 else { return color.withAlphaComponent(tintStrength) }
        let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let neutral = color.usingColorSpace(.sRGB) ?? (dark ? .black : .white)
        return (neutral.blended(withFraction: tintAmount, of: accentInk.resolved(darkMode: dark)) ?? neutral)
            .withAlphaComponent(tintStrength)
    }
}

/// Each desktop window owns one glass surface and puts its contents inside it.
final class DesktopGlassView: NSView {
    let content: NSView
    private let solid = NSView()
    private let shadedContent=NSView()
    private let shade=NSView()
    private var backdrop: NSView?
    private var settings: DesktopGlassAppearance?
    private var radius: CGFloat = 0
    private var interactive = false
    private var accessibilityObserver: NSObjectProtocol?
    private var powerObserver: NSObjectProtocol?

    init(content: NSView) {
        self.content = content
        super.init(frame: .zero)
        solid.wantsLayer = true
        solid.layer?.cornerCurve = .continuous
        solid.layer?.masksToBounds = true
        shade.wantsLayer=true
        shade.layer?.cornerCurve = .continuous
        fill(shadedContent,with:shade)
        powerObserver = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyMaterial() }
        }
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyMaterial() }
        }
    }

    required init?(coder: NSCoder) { fatalError("Use init(content:)") }

    deinit {
        if let powerObserver { NotificationCenter.default.removeObserver(powerObserver) }
        if let accessibilityObserver { NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver) }
    }

    func configure(_ settings: DesktopGlassAppearance?, radius: CGFloat, interactive: Bool = false) {
        guard self.settings != settings || self.radius != radius || self.interactive != interactive || content.superview == nil
        else { return }
        self.settings = settings
        self.radius = radius
        self.interactive = interactive
        applyMaterial()
    }

    private var cornerRadius: CGFloat {
        bounds.isEmpty ? radius : min(radius, bounds.width / 2, bounds.height / 2)
    }

    private func applyMaterial() {
        guard let settings else { _ = install(nil); return }
        if settings.style == .glass && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            if #available(macOS 26.0, *) {
                let glass = backdrop as? NSGlassEffectView ?? NSGlassEffectView()
                glass.style = settings.renderedMaterial == .clear ? .clear : .regular
                glass.cornerRadius = cornerRadius
                effectiveAppearance.performAsCurrentDrawingAppearance { glass.tintColor = settings.nativeTint }
                let motion = settings.motion.effective(
                    reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                    lowPower: settings.pauseWhenLowPower && ProcessInfo.processInfo.isLowPowerModeEnabled
                )
                let responds = interactive && motion == .natural
                // This selector is public on macOS 27. Keep building against macOS 26 SDKs too.
                let setter = NSSelectorFromString("setEffectIsInteractive:")
                if glass.responds(to: setter) { glass.setValue(responds, forKey: "effectIsInteractive") }
                _ = install(glass)
                let host=settings.prefersDarkGlass ? shadedContent:content
                if glass.contentView !== host {
                    glass.contentView=nil
                    prepare(host:host,bounds:glass.bounds)
                    glass.contentView=host
                }
                updateShade(settings)
                return
            }
            let material = backdrop as? NSVisualEffectView ?? NSVisualEffectView()
            material.material = .popover
            material.blendingMode = .behindWindow
            material.state = .active
            material.wantsLayer = true
            material.layer?.cornerRadius = cornerRadius
            material.layer?.masksToBounds = true
            _ = install(material)
            let host=settings.prefersDarkGlass ? shadedContent:content
            if host.superview !== material {
                prepare(host:host,bounds:material.bounds)
                fill(material,with:host)
            }
            updateShade(settings)
            return
        }
        solid.layer?.cornerRadius = cornerRadius
        updateSolidColor()
        if install(solid) { fill(solid, with: content) }
    }

    override func layout() {
        super.layout()
        if #available(macOS 26.0, *), let glass = backdrop as? NSGlassEffectView {
            glass.cornerRadius = cornerRadius
        } else {
            backdrop?.layer?.cornerRadius = cornerRadius
        }
        shade.layer?.cornerRadius=cornerRadius
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if #available(macOS 26.0, *), let glass = backdrop as? NSGlassEffectView {
            effectiveAppearance.performAsCurrentDrawingAppearance { glass.tintColor = settings?.nativeTint }
        }
        updateSolidColor()
    }

    private func updateSolidColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            solid.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
    }

    private func install(_ view: NSView?) -> Bool {
        guard backdrop !== view || content.superview == nil else { return false }
        if #available(macOS 26.0, *), let glass = backdrop as? NSGlassEffectView { glass.contentView = nil }
        content.removeFromSuperview()
        shadedContent.removeFromSuperview()
        backdrop?.removeFromSuperview()
        backdrop = view
        fill(self, with: view ?? content)
        return true
    }

    private func prepare(host:NSView,bounds:CGRect) {
        content.removeFromSuperview()
        shadedContent.removeFromSuperview()
        host.frame=bounds
        host.autoresizingMask=[.width,.height]
        if host === shadedContent {fill(shadedContent,with:content)}
    }

    private func updateShade(_ settings:DesktopGlassAppearance) {
        shade.layer?.cornerRadius=cornerRadius
        shade.layer?.backgroundColor=NSColor.black.withAlphaComponent(settings.darkeningOpacity).cgColor
    }

    private func fill(_ parent: NSView, with child: NSView) {
        child.frame = parent.bounds
        child.autoresizingMask = [.width, .height]
        parent.addSubview(child)
    }
}

struct DesktopGlassSurface<Content: View>: NSViewRepresentable {
    var style: SidebarStyle? = nil
    var radius: CGFloat
    var softensBackdrop = false
    var interactive = false
    @Environment(\.pulseStyle) private var theme
    @ViewBuilder var content: () -> Content
    @Environment(\.desktopGlassStyle) private var desktopStyle
    @Environment(\.glassMaterial) private var material
    @Environment(\.glassTransparency) private var transparency
    @Environment(\.glassBackgroundTone) private var backgroundTone
    @Environment(\.ringOuterColor) private var outer
    @Environment(\.ringInnerColor) private var inner
    @Environment(\.ringCenterContent) private var center
    @Environment(\.quotaPrecision) private var precision
    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale

    private var root: AnyView {
        AnyView(content()
            .environment(\.pulseStyle, theme)
            .environment(\.ringOuterColor, outer)
            .environment(\.ringInnerColor, inner)
            .environment(\.ringCenterContent, center)
            .environment(\.quotaPrecision, precision)
            .environment(\.glassMaterial, material)
            .environment(\.glassTransparency, transparency)
            .environment(\.glassBackgroundTone, backgroundTone)
            .environment(\.desktopGlassStyle, desktopStyle)
            .environment(\.locale, locale)
            .environment(\.colorScheme, scheme))
    }

    func makeNSView(context: Context) -> DesktopGlassView {
        let hosting = NSHostingView(rootView: root)
        hosting.sizingOptions = []
        return DesktopGlassView(content: hosting)
    }

    func updateNSView(_ view: DesktopGlassView, context: Context) {
        (view.content as? NSHostingView<AnyView>)?.rootView = root
        view.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        view.configure(DesktopGlassAppearance(style:style ?? desktopStyle,material:material,transparency:transparency,
                                               softensBackdrop:softensBackdrop,backgroundTone:backgroundTone,
                                               accentInk:theme.accentInk,tintAmount:theme.tintAmount,motion:theme.motion,pauseWhenLowPower:theme.pauseWhenLowPower),
                       radius: radius, interactive: interactive)
    }
}

struct SidebarSurface: View {
    var style: SidebarStyle = .glass
    var radius: CGFloat = DesktopGlassAppearance.cardRadius
    var softensBackdrop = false
    var body: some View {
        DesktopGlassSurface(style:style,radius:radius,softensBackdrop:softensBackdrop) {Color.clear}
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
