import AppKit
import SwiftUI

struct DesktopQuotaRing:View {
    let value:DesktopQuotaValue
    var lineWidth:CGFloat=6
    var fontSize:CGFloat=32
    var credits:PulseCredits?=nil
    var resetCredits:Int?=nil
    var body:some View {
        GeometryReader {proxy in
            QuotaRing(remaining:value.remaining,stale:value.remaining == nil,size:min(proxy.size.width,proxy.size.height),credits:credits,resetCredits:resetCredits)
        }.aspectRatio(1,contentMode:.fit)
    }
}

struct DesktopQuotaMeter:View {
    let remaining:Double?
    let stale:Bool
    @Environment(\.quotaPrecision) private var precision
    private var fraction:CGFloat {guard let remaining,remaining.isFinite else{return 0};return CGFloat(max(0,min(100,remaining))/100)}
    private var color:Color {stale ? .gray:(remaining ?? 100)<=10 ? .red:pulseMint}
    var body:some View {
        GeometryReader {geometry in
            Capsule().fill(Color.primary.opacity(0.08))
                .overlay(alignment:.leading) {Capsule().fill(color).frame(width:geometry.size.width*fraction)}
        }.frame(height:5)
            .accessibilityElement().accessibilityLabel(L("剩余额度", "Remaining quota"))
            .accessibilityValue(stale || remaining?.isFinite != true ? L("未知", "Unknown") : precision.percent(remaining))
    }
}

struct SidebarHandle: View {
    @Environment(\.quotaPrecision) private var precision
    let snapshot: PulseSnapshot
    var handleStyle: SidebarHandleStyle = .bar
    var handleColor: String? = nil
    var running = true
    var action: () -> Void
    private var quota: DesktopQuotaValue {
        DesktopQuotaValue(remaining: snapshot.primary?.remaining, fresh: running && !snapshot.stale)
    }
    @Environment(\.pulseStyle) private var theme
    private var indicatorColor: Color { RingPalette.color(handleColor, fallback: theme.accent) }

    var body: some View {
        Button(action: action) {
            Group {
                if handleStyle == .bar {
                    ZStack(alignment:.bottom) {
                        Capsule().fill(indicatorColor.opacity(0.18))
                        Capsule().fill(indicatorColor).frame(height:30*quota.fraction)
                    }.frame(width:4,height:30)
                } else {
                    VStack(spacing:2) {
                        ForEach(Array(handleStyle.levels(remaining:quota.remaining ?? 0).enumerated().reversed()),id:\.offset) { _,level in
                            Capsule().fill(indicatorColor.opacity(quota.remaining == nil ? 0.12:0.16+0.84*level))
                                .frame(width:4,height:handleStyle == .dots ? 4:6)
                        }
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("打开用量总览", "Open usage overview"))
        .accessibilityValue(quota.summary(precision))
    }
}

struct SidebarRailOutline: Shape {
    let side: SidebarSide
    var expanded = true

    func path(in rect: CGRect) -> Path {
        let w=rect.width,h=rect.height
        let flare=min(expanded ? SidebarGeometry.railFlare:6,h/4)
        let radius=min(expanded ? DesktopGlassAppearance.railRadius:5,(h-2*flare)/2,w/2)
        let neck=min(expanded ? 24:6,w/2)
        func point(_ x:CGFloat,_ y:CGFloat)->CGPoint {
            CGPoint(x:side == .right ? rect.minX+x:rect.maxX-x,y:rect.minY+y)
        }
        var path=Path()
        path.move(to:point(w,0))
        path.addCurve(to:point(w-neck,flare),control1:point(w-2,flare*0.72),control2:point(w-neck*0.44,flare))
        path.addLine(to:point(radius,flare))
        path.addQuadCurve(to:point(0,flare+radius),control:point(0,flare))
        path.addLine(to:point(0,h-flare-radius))
        path.addQuadCurve(to:point(radius,h-flare),control:point(0,h-flare))
        path.addLine(to:point(w-neck,h-flare))
        path.addCurve(to:point(w,h),control1:point(w-neck*0.44,h-flare),control2:point(w-2,h-flare*0.72))
        path.closeSubpath()
        return path
    }
}

struct SidebarCalloutOutline: Shape {
    let side: SidebarSide
    let tipOffset: CGFloat

    func path(in rect: CGRect) -> Path {
        let w=rect.width,h=rect.height
        let body=max(0,w-SidebarGeometry.calloutDepth)
        let radius=min(DesktopGlassAppearance.cardRadius,body/2,h/3)
        let half=min(SidebarGeometry.calloutHalfHeight,h/2-radius)
        let tip=max(radius+half,min(tipOffset,h-radius-half))
        func point(_ x:CGFloat,_ y:CGFloat)->CGPoint {
            CGPoint(x:side == .right ? rect.minX+x:rect.maxX-x,y:rect.minY+y)
        }
        var path=Path()
        path.move(to:point(radius,0))
        path.addLine(to:point(body-radius,0))
        path.addQuadCurve(to:point(body,radius),control:point(body,0))
        path.addLine(to:point(body,tip-half))
        path.addQuadCurve(to:point(body+3,tip-half*0.58),control:point(body,tip-half*0.78))
        path.addLine(to:point(w,tip))
        path.addLine(to:point(body+3,tip+half*0.58))
        path.addQuadCurve(to:point(body,tip+half),control:point(body,tip+half*0.78))
        path.addLine(to:point(body,h-radius))
        path.addQuadCurve(to:point(body-radius,h),control:point(body,h))
        path.addLine(to:point(radius,h))
        path.addQuadCurve(to:point(0,h-radius),control:point(0,h))
        path.addLine(to:point(0,radius))
        path.addQuadCurve(to:point(radius,0),control:point(0,0))
        path.closeSubpath()
        return path
    }
}

/// Use a system glass shape for the asymmetric surfaces hosted in the AppKit panels.
struct SidebarDockGlass<Outline: Shape>: ViewModifier {
    let outline: Outline
    var interactive = true
    @Environment(\.pulseStyle) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pulseLowPower) private var lowPower
    @Environment(\.desktopGlassStyle) private var style
    @Environment(\.glassMaterial) private var material
    @Environment(\.glassTransparency) private var transparency
    @Environment(\.glassBackgroundTone) private var backgroundTone
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        Group {
            if style == .solid || reduceTransparency {
                content.background(Color(nsColor:.windowBackgroundColor),in:outline)
            } else if #available(macOS 26.0,*) {
                let appearance=DesktopGlassAppearance(style:style,material:material,transparency:transparency,backgroundTone:backgroundTone,accentInk:theme.accentInk,tintAmount:theme.tintAmount,motion:theme.motion)
                let glass:Glass=material == .clear ? .clear:.regular
                let motion=theme.effectiveMotion(reduceMotion:reduceMotion,lowPower:lowPower)
                content.background(.black.opacity(appearance.darkeningOpacity),in:outline)
                    .glassEffect(glass.tint(appearance.nativeTint.map { Color(nsColor:$0) }).interactive(interactive && motion == .natural),in:outline)
            } else {
                content.background {
                    outline.fill(.regularMaterial)
                        .overlay {if backgroundTone != .system {outline.fill(.black.opacity(backgroundTone == .dark ? 0.24:0.44))}}
                }
            }
        }.contentShape(outline)
    }
}

// Native popup retains the sidebar while its menu is tracking, including on
// non-activating panels. Do not rebuild its items during a snapshot refresh.
struct SidebarDisplayPicker:NSViewRepresentable {
    let displays:[DesktopDisplay]
    let selected:String
    let select:(String)->Void
    let tracking:(Bool)->Void
    func makeCoordinator()->Coordinator {Coordinator(select:select,tracking:tracking)}
    func makeNSView(context:Context)->NSPopUpButton {
        let view=NSPopUpButton(frame:.zero,pullsDown:false)
        view.controlSize = .small;view.font = .systemFont(ofSize:11)
        view.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        view.setContentHuggingPriority(.defaultLow,for:.horizontal)
        view.cell?.lineBreakMode = .byTruncatingTail
        view.cell?.wraps=false
        view.target=context.coordinator;view.action=#selector(Coordinator.changed(_:))
        return view
    }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:NSPopUpButton,context:Context)->CGSize? {
        let width=proposal.width.flatMap{$0.isFinite ? $0:nil} ?? nsView.intrinsicContentSize.width
        return CGSize(width:max(0,width),height:max(24,nsView.intrinsicContentSize.height))
    }
    func updateNSView(_ view:NSPopUpButton,context:Context) {
        let state=context.coordinator;state.select=select;state.tracking=tracking
        view.setAccessibilityLabel(L("侧边栏显示器", "Sidebar display"))
        guard !state.open else{return}
        let ids=displays.map(\.id)
        if state.ids != ids || state.names != displays.map(\.name) {
            view.removeAllItems()
            for (index,display) in displays.enumerated() {
                view.addItem(withTitle:"\(index+1). \(display.name)")
                view.lastItem?.representedObject=display.id
            }
            state.ids=ids;state.names=displays.map(\.name)
        }
        view.menu?.delegate=state
        if let index=ids.firstIndex(of:selected) {view.selectItem(at:index)}
        view.toolTip=L("选择侧边栏所在显示器 · ", "Choose sidebar display · ")+(displays.first{$0.id==selected}?.name ?? "")
    }
    final class Coordinator:NSObject,NSMenuDelegate {
        var select:(String)->Void
        var tracking:(Bool)->Void
        var ids:[String]=[],names:[String]=[]
        var open=false
        init(select:@escaping (String)->Void,tracking:@escaping (Bool)->Void) {self.select=select;self.tracking=tracking}
        @objc func changed(_ sender:NSPopUpButton) {if let id=sender.selectedItem?.representedObject as? String {select(id)}}
        func menuWillOpen(_ menu:NSMenu) {open=true;tracking(true)}
        func menuDidClose(_ menu:NSMenu) {open=false;tracking(false)}
    }
}
