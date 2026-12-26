import AppKit
import SwiftUI

// A borderless SwiftUI window does not reliably forward a drag through its
// context-menu gesture. Own both mouse gestures on a transparent native surface.
struct RingSamplePosition {
    let fraction: CGFloat
    let travel: CGFloat
    let move: (CGFloat) -> Void
    func set(_ value: CGFloat) { move(min(1, max(0, value))) }
}

struct MiniRingInteraction:NSViewRepresentable {
    @Environment(\.quotaPrecision) private var precision
    @Environment(\.pulseStyle) private var theme
    @Environment(\.ringOuterColor) private var outerColor
    @Environment(\.ringInnerColor) private var innerColor
    @Environment(\.glassTransparency) private var transparency
    @Environment(\.glassMaterial) private var material
    @Environment(\.desktopGlassStyle) private var style
    @Environment(\.glassBackgroundTone) private var backgroundTone
    let summary:String
    var remaining:Double?=nil
    var credits:PulseCredits?=nil
    var fresh=true
    var center:RingCenterContent = .credit
    var resetCredits:Int?=nil
    var warnsInRed=true
    var onClick:((NSView)->Void)?=nil
    var onDragBegin:(()->Void)?=nil
    var onDragEnd:((NSWindow)->Void)?=nil
    var clickDescription:String?=nil
    var samplePosition: RingSamplePosition? = nil
    let makeMenu:()->NSMenu
    func makeNSView(context:Context)->MiniRingInteractionView {let view=MiniRingInteractionView();update(view);return view}
    func updateNSView(_ view:MiniRingInteractionView,context:Context) {update(view)}
    private func update(_ view:MiniRingInteractionView) {
        view.makeMenu=makeMenu
        view.outerTint=NSColor(outerColor);view.innerTint=NSColor(innerColor);view.transparency=transparency;view.material=material;view.style=style
        view.backgroundTone=backgroundTone
        view.theme=theme
        view.precision = precision
        view.showsEnglish = PulseL10n.english
        let appearance=style == .glass && backgroundTone != .system ? NSAppearance(named:.darkAqua):nil
        if view.appearance?.name != appearance?.name {view.appearance=appearance}
        view.remaining=fresh ? remaining:nil;view.warnsInRed=warnsInRed
        view.center=center
        view.resetCreditText=fresh ? resetCredits.flatMap{$0 >= 0 ? String($0):nil} ?? "—":"—"
        view.creditText=credits?.display(fresh:fresh,compact:true) ?? "—"
        view.onClick=onClick
        view.onDragBegin=onDragBegin
        view.onDragEnd=onDragEnd
        view.samplePosition = samplePosition
        if let samplePosition {
            view.setAccessibilityRole(.slider)
            view.setAccessibilityLabel(L("示例圆环位置", "Sample ring position"))
            view.setAccessibilityMinValue(0)
            view.setAccessibilityMaxValue(100)
            view.setAccessibilityValue(Int((samplePosition.fraction * 100).rounded()))
            view.setAccessibilityHelp(L("向左或向右移动示例，双击恢复位置。", "Move the ring left or right. Double-click to reset."))
            view.toolTip = L("左右拖动查看玻璃与配色，双击恢复位置。", "Drag left or right to preview the glass and colors. Double-click to reset.")
            return
        }
        view.setAccessibilityRole(.button)
        view.setAccessibilityLabel(L("额度圆环", "Quota ring"))
        let balance=credits?.display(fresh:fresh) ?? L("未提供", "Unavailable")
        let accessible = fresh ? L("\(summary)，Credit 余额 \(balance)，可用重置次数 \(view.resetCreditText) 次",
                                   "\(summary), credit balance \(balance), resets left \(view.resetCreditText)") : summary
        if (view.accessibilityValue() as? String) != accessible {view.setAccessibilityValue(accessible)}
        let clickHint=clickDescription.map{$0 + L("；", ". ")} ?? ""
        let help=clickHint+L("拖动移动；右键调整圆环大小和其他设置", "Drag to move. Right-click to change ring size and other settings.")
        if view.accessibilityHelp() != help {view.setAccessibilityHelp(help)}
        let details = fresh ? L(" · 剩余 credit \(balance) · 内环不表示余额百分比",
                                " · Credit balance \(balance) · The inner ring has no percentage scale") : ""
        let tooltip=summary+details+" · "+clickHint+L("拖动移动，右键调整大小", "Drag to move. Right-click to resize.")
        if view.toolTip != tooltip {view.toolTip=tooltip}
    }
}

final class MiniRingInteractionView:NSView {
    var showsEnglish = PulseL10n.english { didSet { if showsEnglish != oldValue { invalidateRing() } } }
    var precision: QuotaPrecision = .automatic { didSet { if precision != oldValue { invalidateRing() } } }
    var theme = PulseStyle() {didSet{ if theme != oldValue { configureGlass() } }}
    var outerTint=NSColor(pulseMint) {didSet{if outerTint != oldValue {invalidateRing()}}}
    var innerTint=NSColor(pulseCredit) {didSet{if innerTint != oldValue {invalidateRing()}}}
    var material:GlassMaterial = .clear {didSet{if material != oldValue {configureGlass()}}}
    var transparency=GlassPreset.clearTransparency {didSet{if transparency != oldValue {configureGlass()}}}
    var style:SidebarStyle = .glass {didSet{if style != oldValue {configureGlass()}}}
    var backgroundTone:GlassBackgroundTone = .system {didSet{if backgroundTone != oldValue {configureGlass()}}}
    var remaining:Double? {didSet{if remaining != oldValue {invalidateRing()}}}
    var warnsInRed=true {didSet{if warnsInRed != oldValue {ink.needsDisplay=true}}}
    var center:RingCenterContent = .credit {didSet{if center != oldValue {invalidateRing()}}}
    var resetCreditText="—" {didSet{if resetCreditText != oldValue {invalidateRing()}}}
    var creditText="—" {didSet{if creditText != oldValue {invalidateRing()}}}
    var makeMenu:()->NSMenu={NSMenu()}
    var onClick:((NSView)->Void)?
    var onDragBegin:(()->Void)?
    var onDragEnd:((NSWindow)->Void)?
    var eventScreenLocation:(NSEvent)->NSPoint?={event in
        guard let point=event.cgEvent?.location,let mainScreen=NSScreen.screens.first else{return nil}
        return NSPoint(x:point.x,y:mainScreen.frame.maxY-point.y)
    }
    var samplePosition: RingSamplePosition?
    private var sampleDrag: (x: CGFloat, fraction: CGFloat)?
    private var anchor:NSPoint?
    private var origin:NSPoint?
    private var didDrag=false
    private let dragThreshold:CGFloat=3
    private let ink=RingInkView()
    private let inkContainer=NSView()
    private let circleMask=CAShapeLayer()
    private lazy var glassView=DesktopGlassView(content:inkContainer)
    override init(frame:NSRect) {
        super.init(frame:frame)
        setAccessibilityElement(true);setAccessibilityRole(.button);setAccessibilityLabel(L("额度圆环", "Quota ring"))
        ink.owner=self
        inkContainer.addSubview(ink)
        wantsLayer=true
        layer?.mask=circleMask
        addSubview(glassView)
        placeGlass()
        configureGlass()
    }
    required init?(coder:NSCoder) {fatalError("init(coder:) has not been implemented")}
    private func configureGlass() {
        glassView.configure(DesktopGlassAppearance(style:style,material:material,transparency:transparency,
                                                  backgroundTone:backgroundTone, accentInk:theme.accentInk,
                                                  tintAmount:theme.tintAmount, motion:theme.motion, pauseWhenLowPower:theme.pauseWhenLowPower),
                            radius:min(glassView.bounds.width,glassView.bounds.height)/2, interactive:true)
    }
    private func placeGlass() {
        let diameter=min(bounds.width,bounds.height)
        let circle=CGRect(x:bounds.midX-diameter/2,y:bounds.midY-diameter/2,width:diameter,height:diameter)
        // Let the native bevel extend beyond the circular clip, keeping its facets off the visible rim.
        let bleed=min(6,diameter*0.06)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        circleMask.frame=bounds
        circleMask.contentsScale=window?.backingScaleFactor ?? 2
        circleMask.path=CGPath(ellipseIn:circle.offsetBy(dx:-bounds.minX,dy:-bounds.minY),transform:nil)
        CATransaction.commit()
        glassView.frame=circle.insetBy(dx:-bleed,dy:-bleed)
        ink.frame=CGRect(x:bleed,y:bleed,width:diameter,height:diameter)
    }
    override func layout() {
        super.layout()
        placeGlass()
        configureGlass()
    }
    #if PULSE_DESKTOP_PREVIEW
    private(set) var ringInvalidations = 0
    private(set) var ringPaints = 0
    #endif
    private func invalidateRing() {
        #if PULSE_DESKTOP_PREVIEW
        ringInvalidations += 1
        #endif
        // The outer hit surface doesn't draw. Only the inner ink view does.
        ink.needsDisplay = true
    }
    override func viewDidChangeEffectiveAppearance() {super.viewDidChangeEffectiveAppearance();invalidateRing()}
    func paintRing() {
        #if PULSE_DESKTOP_PREVIEW
        ringPaints += 1
        #endif
        let diameter=min(bounds.width,bounds.height)
        guard diameter>0 else{return}
        let width=max(2.5,diameter/16),padding=max(2.5,diameter*5/96)
        let trackBounds=bounds.insetBy(dx:padding+width/2,dy:padding+width/2)
        let track=NSBezierPath(ovalIn:trackBounds)
        track.lineWidth=width
        if remaining==nil {track.setLineDash([3,4],count:2,phase:0)}
        NSColor.labelColor.withAlphaComponent(0.10).setStroke();track.stroke()
        if let remaining,remaining.isFinite,remaining>0 {
            let accent=warnsInRed && remaining<=10 ? NSColor.systemRed:outerTint
            let arc=remaining>=100 ? NSBezierPath(ovalIn:trackBounds):NSBezierPath()
            arc.lineWidth=width;arc.lineCapStyle = .round
            if remaining<100 {
                arc.appendArc(withCenter:NSPoint(x:bounds.midX,y:bounds.midY),radius:diameter/2-padding-width/2,startAngle:90,endAngle:90-remaining*3.6,clockwise:true)
            }
            accent.setStroke();arc.stroke()
        }
        let purple=innerTint
        let inner=NSBezierPath(ovalIn:bounds.insetBy(dx:padding+width+diameter*0.075,dy:padding+width+diameter*0.075))
        inner.lineWidth=max(1.3,width*0.55);inner.setLineDash([2,3],count:2,phase:0)
        (creditText == "—" ? NSColor.secondaryLabelColor:purple).withAlphaComponent(0.55).setStroke();inner.stroke()
        func label(_ string:String,at y:CGFloat,size:CGFloat,color:NSColor) {
            var font=NSFont.systemFont(ofSize:size,weight:.semibold)
            var text=NSAttributedString(string:string,attributes:[.font:font,.foregroundColor:color])
            if text.size().width>diameter*0.5 {
                font=NSFont.systemFont(ofSize:size*diameter*0.5/text.size().width,weight:.semibold)
                text=NSAttributedString(string:string,attributes:[.font:font,.foregroundColor:color])
            }
            text.draw(at:NSPoint(x:bounds.midX-text.size().width/2,y:y-text.size().height/2))
        }
        let percent = precision.number(remaining)
        let mainText=center == .credit ? creditText:center == .percentage ? percent:resetCreditText
        let mint=outerTint
        let color=center == .percentage ? mint:purple
        let showUnit=center != .percentage && diameter>=60
        label(mainText,at:bounds.midY+(showUnit ? diameter*0.12:0),size:diameter*(center == .credit ? 0.20:0.27),color:mainText == "—" ? .secondaryLabelColor:color)
        if showUnit {
            let unit = center == .credit ? "credit" : L("次重置", resetCreditText == "1" ? "reset" : "resets")
            label(unit,at:bounds.midY-diameter*0.04,size:max(8,diameter*0.095),color:color)
            label(precision.percent(remaining),at:bounds.midY-diameter*0.19,size:max(8,diameter*0.11),color:mint)
        }


    }
    override func hitTest(_ point:NSPoint)->NSView? {
        guard super.hitTest(point) != nil else{return nil}
        return containsRingPoint(convert(point,from:superview)) ? self:nil
    }
    private func containsRingPoint(_ local:NSPoint)->Bool {
        guard bounds.width>0,bounds.height>0 else{return false}
        let x=(local.x-bounds.midX)/(bounds.width/2)
        let y=(local.y-bounds.midY)/(bounds.height/2)
        return x*x+y*y<=1
    }
    override var mouseDownCanMoveWindow:Bool {false}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseDown(with event:NSEvent) {
        if let samplePosition {
            if event.clickCount > 1 { samplePosition.set(1); sampleDrag = nil }
            else { sampleDrag = (event.locationInWindow.x, samplePosition.fraction) }
            return
        }
        if event.modifierFlags.contains(.control) {showMenu(event);return}
        guard let window else{return}
        anchor=window.convertPoint(toScreen:event.locationInWindow)
        origin=window.frame.origin
        didDrag=false
    }
    override func mouseDragged(with event:NSEvent) {
        if let samplePosition {
            if let start = sampleDrag {
                samplePosition.set(start.fraction + (event.locationInWindow.x - start.x) / max(1, samplePosition.travel))
            }
            return
        }
        guard let window,let anchor,let origin else{return}
        // Use the event's captured screen position: queued local coordinates can
        // belong to an earlier window frame, and the live cursor can differ for
        // remote or accessibility input.
        let point=eventScreenLocation(event) ?? window.convertPoint(toScreen:event.locationInWindow)
        guard didDrag || hypot(point.x-anchor.x,point.y-anchor.y)>=dragThreshold else{return}
        if !didDrag {onDragBegin?()}
        didDrag=true
        window.setFrameOrigin(NSPoint(x:origin.x+point.x-anchor.x,y:origin.y+point.y-anchor.y))
    }
    override func mouseUp(with event:NSEvent) {
        if samplePosition != nil {
            mouseDragged(with: event)
            sampleDrag = nil
            return
        }
        var shouldClick=false
        if let window,let anchor,origin != nil {
            let point=window.convertPoint(toScreen:event.locationInWindow)
            shouldClick = !didDrag && hypot(point.x-anchor.x,point.y-anchor.y)<dragThreshold && containsRingPoint(convert(event.locationInWindow,from:nil))
            if didDrag && !window.frameAutosaveName.isEmpty {window.saveFrame(usingName:window.frameAutosaveName)}
        }
        let endedDrag=didDrag,draggedWindow=window
        anchor=nil;origin=nil;didDrag=false
        if endedDrag,let draggedWindow {onDragEnd?(draggedWindow)}
        else if shouldClick {onClick?(self)}
    }
    override func rightMouseDown(with event:NSEvent) {if samplePosition == nil {showMenu(event)}}
    override func accessibilityPerformIncrement() -> Bool {
        guard let samplePosition else { return false }
        samplePosition.set(samplePosition.fraction + 0.2)
        return true
    }
    override func accessibilityPerformDecrement() -> Bool {
        guard let samplePosition else { return false }
        samplePosition.set(samplePosition.fraction - 0.2)
        return true
    }
    override func viewDidMoveToWindow() {super.viewDidMoveToWindow();if window==nil {anchor=nil;origin=nil;sampleDrag=nil;didDrag=false}}
    override func accessibilityPerformPress()->Bool {if let samplePosition {samplePosition.set(1);return true};if let onClick {onClick(self)} else {showAccessibleMenu()};return true}
    override func accessibilityPerformShowMenu()->Bool {guard samplePosition == nil else{return false};showAccessibleMenu();return true}
    private func showMenu(_ event:NSEvent) {
        anchor=nil;origin=nil;didDrag=false
        presentMenu(at:convert(event.locationInWindow,from:nil))
    }
    private func showAccessibleMenu() {presentMenu(at:NSPoint(x:0,y:bounds.maxY))}
    private func presentMenu(at point:NSPoint) {
        let menu=makeMenu()
        // Return from the mouse/Accessibility action before entering menu tracking.
        DispatchQueue.main.async {[weak self] in
            guard let self,self.window != nil else{return}
            menu.popUp(positioning:nil,at:point,in:self)
        }
    }
}

private final class RingInkView:NSView {
    weak var owner:MiniRingInteractionView?
    override func draw(_ dirtyRect:NSRect) {owner?.paintRing()}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
}

@MainActor final class MiniRingMenuAction:NSObject {
    private let action:()->Void
    init(_ action:@escaping ()->Void) {self.action=action}
    @objc func run(_ sender:Any?){action()}
    static func item(_ title:String,selected:Bool=false,action:@escaping ()->Void)->NSMenuItem {
        let target=MiniRingMenuAction(action)
        let item=NSMenuItem(title:title,action:#selector(run(_:)),keyEquivalent:"")
        item.target=target;item.representedObject=target;item.state=selected ? .on:.off
        return item
    }
}

final class MiniRingSizeMenuView:NSView {
    private final class DiameterSlider:NSSlider {
        var didEndTracking:(()->Void)?
        override func mouseDown(with event:NSEvent) {
            super.mouseDown(with:event)
            didEndTracking?()
        }
    }
    private let label=NSTextField(labelWithString:"")
    private let slider=DiameterSlider()
    private let change:(Double)->Void
    private let commit:()->Void
    private var lastValue:Double
    private var changed=false
    init(diameter:Double,change:@escaping (Double)->Void,commit:@escaping ()->Void) {
        self.change=change;self.commit=commit;lastValue=MiniRingSizing.normalized(diameter)
        super.init(frame:NSRect(x:0,y:0,width:230,height:62))
        label.frame=NSRect(x:14,y:35,width:202,height:17)
        label.font = .systemFont(ofSize:12);label.stringValue=L("圆环大小：\(Int(lastValue)) 点", "Ring size · \(Int(lastValue)) pt")
        slider.frame=NSRect(x:14,y:9,width:202,height:22)
        slider.minValue=MiniRingSizing.range.lowerBound;slider.maxValue=MiniRingSizing.range.upperBound
        slider.doubleValue=lastValue
        slider.isContinuous=true;slider.controlSize = .small
        slider.didEndTracking={[weak self] in self?.commitChanges()}
        slider.target=self;slider.action=#selector(resize(_:));slider.setAccessibilityLabel(L("圆环直径", "Ring diameter"))
        addSubview(label);addSubview(slider)
    }
    required init?(coder:NSCoder){fatalError("init(coder:) has not been implemented")}
    @objc private func resize(_ sender:NSSlider) {
        let value=MiniRingSizing.normalized(sender.doubleValue);sender.doubleValue=value
        guard value != lastValue else{return}
        lastValue=value;changed=true
        label.stringValue=L("圆环大小：\(Int(value)) 点", "Ring size · \(Int(value)) pt");change(value)
    }
    private func commitChanges() {
        guard changed else{return}
        changed=false;commit()
    }
    override func viewWillMove(toWindow newWindow:NSWindow?) {
        // A menu can close after a keyboard or accessibility edit without a mouse-up.
        if newWindow == nil {commitChanges()}
        super.viewWillMove(toWindow:newWindow)
    }
}

// Attached only to the sticky scene. Never changes the level of NSApp.keyWindow.
struct StickyWindowAccessor:NSViewRepresentable {
    let pinned:Bool
    var contentSize:NSSize?=nil
    var resizable=false
    var circular=false
    var onSizeApplied:((NSWindow)->Void)?=nil
    func makeNSView(context:Context)->AccessView {
        let view=AccessView();view.pinned=pinned;view.contentSize=contentSize;view.resizable=resizable;view.circular=circular;view.onSizeApplied=onSizeApplied;return view
    }
    func updateNSView(_ view:AccessView,context:Context) {view.pinned=pinned;view.contentSize=contentSize;view.resizable=resizable;view.circular=circular;view.onSizeApplied=onSizeApplied;view.apply()}
    static func dismantleNSView(_ view:AccessView,coordinator:()) {view.restore()}
    final class AccessView:NSView {
        var pinned=false
        var contentSize:NSSize?
        var resizable=false
        var circular=false
        var onSizeApplied:((NSWindow)->Void)?
        private var appliedCircular=false
        private var appliedChrome=false
        private var changingChrome=false
        private var originalChrome:Chrome?
        private struct Chrome {
            let style:NSWindow.StyleMask
            let opaque:Bool
            let color:NSColor
            let shadow:Bool
            let movable:Bool
            init(_ window:NSWindow) {
                style=window.styleMask;opaque=window.isOpaque;color=window.backgroundColor
                shadow=window.hasShadow;movable=window.isMovableByWindowBackground
            }
            func restore(_ window:NSWindow) {
                window.styleMask=style;window.isOpaque=opaque;window.backgroundColor=color
                window.hasShadow=shadow;window.isMovableByWindowBackground=movable
            }
        }
        private var appliedSize:NSSize?
        private var appliedResizable=false
        private var originalMinimum=NSSize.zero
        private var originalMaximum=NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        private weak var controlled:NSWindow?
        private var originalLevel:NSWindow.Level = .normal
        private var originalHides=false
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Changing a titled window to borderless temporarily reparents its
            // content view. Keep the original chrome through that native cycle.
            guard !changingChrome else{return}
            if controlled !== window {
                restore()
                controlled=window
                originalLevel=window?.level ?? .normal
                originalHides=window?.hidesOnDeactivate ?? false
                originalMinimum=window?.contentMinSize ?? .zero
                originalMaximum=window?.contentMaxSize ?? originalMaximum
                originalChrome=window.map{Chrome($0)}
            }
            // Finish AppKit's attachment transaction before replacing its frame
            // view; changing style synchronously can detach the incoming content.
            DispatchQueue.main.async {[weak self] in self?.apply()}
        }
        func apply() {
            guard !changingChrome,let window else{return}
            if controlled == nil {
                controlled=window;originalLevel=window.level;originalHides=window.hidesOnDeactivate
                originalMinimum=window.contentMinSize;originalMaximum=window.contentMaxSize
                originalChrome=Chrome(window)
            }
            let top=window.frame.maxY
            let desiredStyle:NSWindow.StyleMask=resizable ? [.borderless,.resizable]:.borderless
            if !appliedChrome || circular != appliedCircular || window.styleMask != desiredStyle {
                changingChrome=true
                window.styleMask=desiredStyle
                window.isOpaque=false;window.backgroundColor = .clear
                window.hasShadow=false;window.isMovableByWindowBackground=true
                appliedCircular=circular;appliedChrome=true;appliedSize=nil
                changingChrome=false
            }
            let level:NSWindow.Level=pinned ? .floating:.normal
            if window.level != level {window.level=level}
            if window.hidesOnDeactivate {window.hidesOnDeactivate=false}
            if let contentSize,contentSize != appliedSize || resizable != appliedResizable {
                appliedSize=contentSize;appliedResizable=resizable
                // SwiftUI's previous content constraints can otherwise block shrinking.
                window.contentMinSize=resizable ? NSSize(width:320,height:320):contentSize
                window.contentMaxSize=resizable ? NSSize(width:440,height:CGFloat.greatestFiniteMagnitude):contentSize
                var frame=window.frameRect(forContentRect:NSRect(origin:.zero,size:contentSize))
                frame.origin=NSPoint(x:window.frame.minX,y:top-frame.height)
                if let screen=window.screen?.visibleFrame {
                    frame.origin.x=max(screen.minX,min(frame.minX,screen.maxX-frame.width))
                    frame.origin.y=max(screen.minY,min(frame.minY,screen.maxY-frame.height))
                }
                window.setFrame(frame,display:true)
                onSizeApplied?(window)
            }
        }
        func restore(){
            guard !changingChrome else{return}
            changingChrome=true
            defer {changingChrome=false}
            if appliedChrome,let controlled {originalChrome?.restore(controlled)}
            controlled?.level=originalLevel;controlled?.hidesOnDeactivate=originalHides
            if appliedSize != nil {controlled?.contentMinSize=originalMinimum;controlled?.contentMaxSize=originalMaximum}
            controlled=nil;appliedSize=nil;appliedCircular=false;appliedChrome=false;originalChrome=nil
        }
    }
}

// Explicit native dragging inside the card keeps borderless cards
// movable even when SwiftUI's context-menu gesture owns the surrounding content.
struct StickyDragHandle:NSViewRepresentable {
    var excludedRect:CGRect = .zero
    var onDragEnd:((NSWindow)->Void)?=nil
    func makeNSView(context:Context)->DragView {
        let view=DragView();view.identifier=NSUserInterfaceItemIdentifier("sticky-drag-handle")
        view.setAccessibilityElement(true);view.setAccessibilityRole(.group)
        updateNSView(view,context:context)
        return view
    }
    func updateNSView(_ view:DragView,context:Context) {
        view.setAccessibilityLabel(L("拖动便签", "Move sticky"))
        view.toolTip=L("在框内按住拖动；右键打开菜单", "Drag the card to move it. Right-click for options.")
        view.excludedRect=excludedRect;view.onDragEnd=onDragEnd
    }
    final class DragView:NSView {
        var excludedRect:CGRect = .zero
        var onDragEnd:((NSWindow)->Void)?
        var eventScreenLocation:(NSEvent)->NSPoint?={event in
            guard let point=event.cgEvent?.location,let main=NSScreen.screens.first else{return nil}
            return NSPoint(x:point.x,y:main.frame.maxY-point.y)
        }
        private var anchor:NSPoint?
        private var origin:NSPoint?
        private var dragging=false
        override var isFlipped:Bool {true}
        override var mouseDownCanMoveWindow:Bool {false}
        override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
        override func mouseDown(with event:NSEvent) {
            guard let window else{return}
            anchor=window.convertPoint(toScreen:event.locationInWindow);origin=window.frame.origin;dragging=false
        }
        override func mouseDragged(with event:NSEvent) {
            guard let window,let anchor,let origin else{return}
            let point=eventScreenLocation(event) ?? window.convertPoint(toScreen:event.locationInWindow)
            guard dragging || hypot(point.x-anchor.x,point.y-anchor.y)>=3 else{return}
            dragging=true
            window.setFrameOrigin(NSPoint(x:origin.x+point.x-anchor.x,y:origin.y+point.y-anchor.y))
        }
        override func mouseUp(with event:NSEvent) {
            let moved=dragging,draggedWindow=window
            anchor=nil;origin=nil;dragging=false
            if moved,let draggedWindow {
                if !draggedWindow.frameAutosaveName.isEmpty {draggedWindow.saveFrame(usingName:draggedWindow.frameAutosaveName)}
                onDragEnd?(draggedWindow)
            }
        }
        override func viewDidMoveToWindow() {super.viewDidMoveToWindow();if window==nil {anchor=nil;origin=nil;dragging=false}}
        override func hitTest(_ point:NSPoint)->NSView? {
            if let event=NSApp.currentEvent,event.type == .rightMouseDown || event.type == .scrollWheel || event.modifierFlags.contains(.control) {return nil}
            let local=convert(point,from:superview)
            guard NSBezierPath(roundedRect:bounds,xRadius:20,yRadius:20).contains(local),
                  !excludedRect.insetBy(dx:-5,dy:-5).contains(local) else {return nil}
            return super.hitTest(point)
        }
    }
}
