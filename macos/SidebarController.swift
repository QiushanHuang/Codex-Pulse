import AppKit
import SwiftUI

final class SidebarPanel:NSPanel {
    var acceptsKeyboard=false
    var primaryEventHandler:((NSEvent)->Bool)?
    var contextMenuProvider:(()->NSMenu?)?
    var contextMenuBegan:(()->Void)?
    var contextMenuEnded:(()->Void)?
    var presentContextMenu:(NSMenu,NSEvent,NSView)->Void = {menu,event,view in
        NSMenu.popUpContextMenu(menu,with:event,for:view)
    }
    override var canBecomeKey:Bool {acceptsKeyboard}
    override var canBecomeMain:Bool {false}
    func presentForClick(activateApp: Bool = true) {
        if activateApp && !NSApp.isActive {NSApp.activate()}
        makeKeyAndOrderFront(nil)
        if !activateApp && !NSApp.isActive {orderFrontRegardless()}
        makeFirstResponder(nil)
    }
    func contextMenu(for event:NSEvent)->NSMenu? {
        guard event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) else {return nil}
        return contextMenuProvider?()
    }
    override func sendEvent(_ event:NSEvent) {
        // Route before SwiftUI buttons and glass hit-testing consume the event.
        guard let menu=contextMenu(for:event),let contentView else {
            if primaryEventHandler?(event) == true {return}
            super.sendEvent(event);return
        }
        contextMenuBegan?()
        defer {contextMenuEnded?()}
        presentContextMenu(menu,event,contentView)
    }
}

enum SidebarHoverSurface { case handle, detail, preview }

@MainActor final class SidebarController:NSObject,ObservableObject {
    @Published private(set) var overviewOpen=false
    @Published private(set) var railOpen=false
    @Published private(set) var hoverSource:SidebarQuotaSource?
    @Published private(set) var hoverTipOffset=CGFloat.zero
    private weak var model:PulseModel?
    private var preferences=DesktopPreferences()
    private(set) var handlePanel:SidebarPanel?
    private(set) var detailPanel:SidebarPanel?
    private(set) var hoverDetailPanel:SidebarPanel?
    private var railTimer:Timer?
    private var previewHideTimer:Timer?
    private var globalClick:Any?
    private var localEvents:Any?
    private var screenObserver:NSObjectProtocol?
    private var accessibilityObserver:NSObjectProtocol?
    private var keyObserver:NSObjectProtocol?
    private var resizeObserver:NSObjectProtocol?
    private var preservingResizeFrame=false
    private var resizeSession:SidebarResizeSession?
    private var currentScreenID=""
    // A menu invocation belongs to this desktop session. Keep the user's saved
    // display / follow-primary setting available for the next launch.
    private var menuScreenID: String?
    private var dragOrigin:CGFloat?
    private var dragPosition:Double?
    private var hovering:Set<SidebarHoverSurface>=[]
    private var pointedSource:SidebarQuotaSource?
    private(set) var measuredPreviewHeight:CGFloat?
    private var pendingPreferences:DesktopPreferences?
    private var configurationScheduled=false
    private var presentationReady=false
    private var contextMenuTracking=false
    private var pointerAnchor:NSPoint?
    private var freeDragOrigin:NSPoint?
    private var freeDragging=false
    var eventScreenLocation:(NSEvent)->NSPoint?={event in
        guard let point=event.cgEvent?.location,let main=NSScreen.screens.first else{return nil}
        return NSPoint(x:point.x,y:main.frame.maxY-point.y)
    }
    var displays:[DesktopDisplay] {NSScreen.screens.map{DesktopDisplay(id:Self.screenID($0),name:$0.localizedName,frame:$0.visibleFrame)}}
    var selectedDisplayID:String {screen.map{Self.screenID($0)} ?? ""}
    func selectDisplay(_ id:String) {
        guard displays.contains(where:{$0.id==id}) else{return}
        if model?.saveDesktopSettings(["sidebarScreenID":id,"sidebarFollowPrimary":false]) == true {
            menuScreenID = nil
            positionPanels()
        }
    }
    func isPresented(on id: String) -> Bool {
        guard let handlePanel, handlePanel.isVisible, handlePanel.isOnActiveSpace, !NSApp.isHidden else {return false}
        return currentScreenID == id
    }
    func revealFromMenu(on id: String) {
        guard let model, displays.contains(where: { $0.id == id }) else {return}
        if !model.desktopPreferences.sidebarEnabled && !model.saveDesktopSettings(["sidebarEnabled":true]) {return}
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        start()
        dismiss()
        hovering.removeAll()
        closeHoverRail()
        menuScreenID = id
        configure(model.desktopPreferences)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.menuScreenID == id, self.preferences.sidebarEnabled,
                  self.model?.desktopPreferences.sidebarEnabled == true else {return}
            self.positionPanels()
            self.handlePanel?.orderFrontRegardless()
            if !self.overviewOpen { self.toggleDetails(activateApp: false) }
        }
    }
    private func followPrimary() {
        if model?.saveDesktopSettings(["sidebarFollowPrimary":true]) == true {
            menuScreenID = nil
            positionPanels()
        }
    }
    func trackMenu(_ tracking:Bool) {
        contextMenuTracking=tracking
        if tracking {
            railTimer?.invalidate();railTimer=nil
            previewHideTimer?.invalidate();previewHideTimer=nil
        } else {
            refreshRail()
            schedulePreviewHide()
        }
    }

    init(model:PulseModel) {
        self.model=model
        super.init()
        screenObserver=NotificationCenter.default.addObserver(forName:NSApplication.didChangeScreenParametersNotification,object:nil,queue:.main){[weak self] _ in
            MainActor.assumeIsolated {
                guard let self else {return}
                if let id = self.menuScreenID, PulseMenuDisplay.current(id) == nil { self.menuScreenID = nil }
                self.objectWillChange.send()
                self.positionPanels()
            }
        }
        accessibilityObserver=NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,object:nil,queue:.main){[weak self] _ in
            MainActor.assumeIsolated {self?.updateChrome()}
        }
    }
    static func screenID(_ screen:NSScreen)->String {
        PulseMenuDisplay.displayID(screen)
    }
    private var screen:NSScreen? {
        let screens=NSScreen.screens
        if let menuScreenID, let target = screens.first(where: { Self.screenID($0) == menuScreenID }) {
            return target
        }
        let primary=String(CGMainDisplayID())
        let previous=currentScreenID.isEmpty ? NSScreen.main.map(Self.screenID) ?? "" : currentScreenID
        let selected=preferences.sidebarDisplayID(primary:primary,previous:previous,available:screens.map(Self.screenID))
        return screens.first {Self.screenID($0)==selected}
    }
    func configure(_ next:DesktopPreferences) {
        // PulseModel may be initialized inside SwiftUI's StateObject graph update.
        // Creating/layouting another NSHostingView there reenters AttributeGraph.
        // Apply the latest settings after that update, coalescing rapid changes.
        pendingPreferences=next
        guard presentationReady,!configurationScheduled else{return}
        configurationScheduled=true
        DispatchQueue.main.async {[weak self] in
            guard let self,let next=self.pendingPreferences else{return}
            self.pendingPreferences=nil;self.configurationScheduled=false
            self.applyConfiguration(next)
        }
    }
    func start() {
        // The first SwiftUI window must establish its openWindow actions before
        // a floating panel can become the application's first visible window.
        guard !presentationReady else{return}
        presentationReady=true
        configure(pendingPreferences ?? preferences)
    }
    private func applyConfiguration(_ next:DesktopPreferences) {
        let changed=preferences != next
        if !next.sidebarEnabled || (preferences.sidebarEnabled &&
            (next.sidebarFollowPrimary != preferences.sidebarFollowPrimary || next.sidebarScreenID != preferences.sidebarScreenID)) {
            menuScreenID = nil
        }
        preferences=next
        guard next.sidebarEnabled else {
            if handlePanel != nil {disable()}
            return
        }
        if handlePanel==nil {
            createPanels()
        } else if changed {
            if let hoverSource,!railSources.contains(hoverSource) {clearHoverSource()}
            refreshRail()
            positionPanels()
        }
        applyAppearance()
    }
    func applyAppearance() {
        guard let model else{return}
        let choice=preferences.prefersDarkGlass ? PulseAppearance.dark:model.appearance
        let appearance:NSAppearance?=choice == .system ? nil:NSAppearance(named:choice == .dark ? .darkAqua:.aqua)
        for case let panel? in [handlePanel,detailPanel,hoverDetailPanel] where panel.appearance?.name != appearance?.name {
            panel.appearance=appearance
        }
    }
    private func updateChrome() {
        let freestanding=preferences.sidebarLayout.showsDials && preferences.sidebarStyle == .glass
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        (detailPanel?.contentView as? DesktopGlassView)?.configure(
            freestanding ? nil:preferences.glassAppearance,radius:DesktopGlassAppearance.cardRadius)
    }
    private var handleTitle: String { L("Codex Pulse 侧边入口", "Codex Pulse Sidebar") }
    private var detailTitle: String { L("Codex Pulse 侧边详情", "Codex Pulse Sidebar Details") }
    private var previewTitle: String { L("Codex Pulse 来源详情", "Codex Pulse Source Details") }
    fileprivate func refreshPanelTitles() {
        handlePanel?.title = handleTitle
        detailPanel?.title = detailTitle
        hoverDetailPanel?.title = previewTitle
    }
    private func panel(title:String,keyboard:Bool)->SidebarPanel {
        var mask:NSWindow.StyleMask=[.borderless,.nonactivatingPanel]
        if keyboard {mask.insert(.resizable)}
        let panel=SidebarPanel(contentRect:.zero,styleMask:mask,backing:.buffered,defer:false)
        panel.title=title;panel.acceptsKeyboard=keyboard;panel.isFloatingPanel=true
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false
        panel.hidesOnDeactivate=false;panel.isReleasedWhenClosed=false
        panel.level = .floating;panel.acceptsMouseMovedEvents=true
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.canJoinAllApplications,.ignoresCycle]
        panel.isMovable=false;panel.isMovableByWindowBackground=false
        return panel
    }
    private func createPanels() {
        guard let model else{return}
        let handle=panel(title:handleTitle,keyboard:false)
        let detail=panel(title:detailTitle,keyboard:true)
        handle.identifier=NSUserInterfaceItemIdentifier("pulse-sidebar-handle")
        detail.identifier=NSUserInterfaceItemIdentifier("pulse-sidebar-detail")
        let handleContent=NSHostingView(rootView:SidebarHandleRoot(model:model,controller:self))
        let detailContent=NSHostingView(rootView:SidebarDetailRoot(model:model,controller:self))
        handleContent.sizingOptions=[];detailContent.sizingOptions=[]
        handle.contentView=handleContent
        detail.contentView=DesktopGlassView(content:detailContent)
        for surface in [handle,detail] {
            surface.contextMenuProvider={[weak self] in self?.makeContextMenu()}
            surface.contextMenuBegan={[weak self] in self?.trackMenu(true)}
            surface.contextMenuEnded={[weak self] in self?.trackMenu(false)}
        }
        handle.primaryEventHandler={[weak self] event in self?.handlePointer(event) ?? false}
        detail.primaryEventHandler={[weak self] event in self?.handleResizePointer(event) ?? false}
        handlePanel=handle;detailPanel=detail
        keyObserver=NotificationCenter.default.addObserver(forName:NSWindow.didResignKeyNotification,object:detail,queue:.main){[weak self] _ in
            MainActor.assumeIsolated {if self?.contextMenuTracking != true && self?.resizeSession == nil {self?.dismiss()}}
        }
        resizeObserver=NotificationCenter.default.addObserver(forName:NSWindow.didEndLiveResizeNotification,object:detail,queue:.main){[weak self] _ in
            MainActor.assumeIsolated {self?.rememberDetailSize()}
        }
        refreshRail()
        positionPanels();handle.orderFrontRegardless()
    }
    private func disable() {
        closeHoverRail()
        removeEventMonitors()
        if let keyObserver {NotificationCenter.default.removeObserver(keyObserver)};keyObserver=nil
        if let resizeObserver {NotificationCenter.default.removeObserver(resizeObserver)};resizeObserver=nil
        preservingResizeFrame=false
        resizeSession=nil
        handlePanel?.orderOut(nil);detailPanel?.orderOut(nil)
        handlePanel?.contentView=nil;detailPanel?.contentView=nil
        hoverDetailPanel?.contentView=nil
        handlePanel=nil;detailPanel=nil;hoverDetailPanel=nil
        hovering.removeAll();dragOrigin=nil;dragPosition=nil;overviewOpen=false
        contextMenuTracking=false;pointerAnchor=nil;freeDragOrigin=nil;freeDragging=false
    }
    func positionPanels() {
        guard preferences.sidebarEnabled,pointerAnchor==nil,let screen else{return}
        updateChrome()
        currentScreenID=Self.screenID(screen)
        let visible=screen.visibleFrame
        let side=preferences.sidebarSide
        let compact=SidebarGeometry.handle(in:visible,side:side,
                                        position:dragPosition ?? preferences.sidebarPosition)
        let handle=railOpen ? SidebarGeometry.hoverRail(in:visible,handle:compact,side:side,count:railSources.count):compact
        if handlePanel?.frame != handle {handlePanel?.setFrame(handle,display:true)}
        positionHoverDetail(rail:handle,in:visible)
        guard let detail=detailPanel else{return}
        guard !detail.inLiveResize,!preservingResizeFrame,resizeSession == nil else{return}
        let maximum=NSSize(width:min(960,max(1,visible.width-16)),height:min(1200,max(1,visible.height-16)))
        detail.contentMaxSize=maximum
        let frame: CGRect
        if preferences.sidebarLayout == .detail {
            let height=preferences.sidebarDetailHeight.map{CGFloat($0)} ?? preferences.sidebarContent.preferredHeight(
                quotaCount:model?.snapshot.windows.count ?? 0,taskCount:model?.snapshot.tasks.count ?? 0,
                antigravityGroups:preferences.antigravityEnabled ? max(2,model?.snapshot.antigravity?.groups.count ?? 0):0)
            let width=CGFloat(preferences.sidebarDetailWidth ?? 376)
            detail.contentMinSize=NSSize(width:min(300,maximum.width),height:min(200,maximum.height))
            frame=SidebarGeometry.detail(in:visible,handle:handle,side:side,preferredHeight:height,preferredWidth:width)
        } else {
            let size=preferences.sidebarLayout.quotaSize(count:preferences.antigravityEnabled ? 3:1)
            frame=SidebarGeometry.quotaDetail(in:visible,handle:handle,side:side,size:size)
            detail.contentMinSize=frame.size
            detail.contentMaxSize=frame.size
        }
        if detail.frame != frame {detail.setFrame(frame,display:true)}
    }
    private func rememberDetailSize() {
        guard preferences.sidebarLayout == .detail,let detail=detailPanel,let screen,!preservingResizeFrame else{return}
        var frame=detail.frame
        frame.origin.x=max(screen.visibleFrame.minX+8,min(frame.minX,screen.visibleFrame.maxX-frame.width-8))
        frame.origin.y=max(screen.visibleFrame.minY+8,min(frame.minY,screen.visibleFrame.maxY-frame.height-8))
        if frame != detail.frame {detail.setFrame(frame,display:true)}
        preservingResizeFrame=true
        model?.saveDesktopSettings(["sidebarDetailWidth":Double(frame.width.rounded()),"sidebarDetailHeight":Double(frame.height.rounded())])
        DispatchQueue.main.async {[weak self] in self?.preservingResizeFrame=false}
    }
    func handleResizePointer(_ event:NSEvent)->Bool {
        guard preferences.sidebarLayout == .detail,let detail=detailPanel else{return false}
        switch event.type {
        case .leftMouseDown:
            resizeSession=SidebarResizeSession(frame:detail.frame,point:detail.convertPoint(toScreen:event.locationInWindow))
            return resizeSession != nil
        case .leftMouseDragged:
            guard let resizeSession,let screen else{return false}
            let point=eventScreenLocation(event) ?? detail.convertPoint(toScreen:event.locationInWindow)
            detail.setFrame(resizeSession.frame(at:point,in:screen.visibleFrame),display:true)
            return true
        case .leftMouseUp:
            guard let session=resizeSession else{return false}
            resizeSession=nil
            if detail.frame != session.original {rememberDetailSize()}
            return true
        default:return false
        }
    }

    private var railSources:[SidebarQuotaSource] {SidebarQuotaSource.visible(antigravity:preferences.antigravityEnabled)}

    func hover(_ inside:Bool,surface:SidebarHoverSurface) {
        guard pointerAnchor==nil,resizeSession==nil else{return}
        guard surface != .preview || railOpen else{return}
        if inside {hovering.insert(surface)} else {hovering.remove(surface)}
        if surface == .handle && !inside {pointedSource=nil}
        refreshRail()
        schedulePreviewHide()
    }

    private func refreshRail() {
        railTimer?.invalidate();railTimer=nil
        guard preferences.sidebarEnabled,!contextMenuTracking,pointerAnchor==nil,dragOrigin==nil else{return}
        let shouldOpen = !preferences.sidebarAutoHide || overviewOpen || hovering.contains(.handle) || hovering.contains(.preview)
        guard shouldOpen != railOpen else{return}
        if shouldOpen {
            railOpen=true
            positionPanels()
            return
        }
        // A short delay lets the pointer move between the source and its callout.
        railTimer=Timer.scheduledTimer(withTimeInterval:0.28,repeats:false){[weak self] _ in
            MainActor.assumeIsolated {
                guard let self else{return}
                self.closeHoverRail()
                self.positionPanels()
            }
        }
    }

    func hoverProvider(_ source:SidebarQuotaSource,inside:Bool) {
        guard railOpen,!overviewOpen,!contextMenuTracking,pointerAnchor==nil,railSources.contains(source) else{return}
        if inside {
            pointedSource=source
            if hoverSource != source {
                measuredPreviewHeight=nil
                hoverSource=source
                if hoverDetailPanel==nil,let model {
                    let popup=panel(title:previewTitle,keyboard:false)
                    popup.identifier=NSUserInterfaceItemIdentifier("pulse-sidebar-provider")
                    let hosted=NSHostingView(rootView:SidebarProviderRoot(model:model,controller:self))
                    hosted.sizingOptions=[]
                    popup.contentView=hosted
                    hoverDetailPanel=popup
                    applyAppearance()
                }
                positionPanels()
            }
        } else if pointedSource == source {
            pointedSource=nil
        }
        schedulePreviewHide()
    }

    private func schedulePreviewHide() {
        previewHideTimer?.invalidate();previewHideTimer=nil
        guard hoverSource != nil, pointedSource==nil, !hovering.contains(.preview), !contextMenuTracking else{return}
        previewHideTimer=Timer.scheduledTimer(withTimeInterval:0.24,repeats:false){[weak self] _ in
            MainActor.assumeIsolated {self?.clearHoverSource()}
        }
    }

    private func clearHoverSource() {
        previewHideTimer?.invalidate();previewHideTimer=nil
        pointedSource=nil
        if hoverSource != nil {hoverSource=nil}
        measuredPreviewHeight=nil
        hovering.remove(.preview)
        if hoverDetailPanel?.isVisible == true {hoverDetailPanel?.orderOut(nil)}
    }

    private func closeHoverRail() {
        railTimer?.invalidate();railTimer=nil
        if railOpen {railOpen=false}
        clearHoverSource()
    }

    private func positionHoverDetail(rail:CGRect,in screen:CGRect) {
        guard railOpen,let hoverDetailPanel,let hoverSource,let index=railSources.firstIndex(of:hoverSource) else{return}
        let anchor=SidebarGeometry.hoverRowCenter(in:rail,index:index,count:railSources.count)
        let size=SidebarGeometry.hoverPreviewSize(source:hoverSource,showsTasks:preferences.sidebarContent.shows(.tasks),
                                                 measuredHeight:measuredPreviewHeight)
        let bounds=SidebarGeometry.hoverPreview(in:screen,rail:rail,side:preferences.sidebarSide,rowCenterY:anchor,
                                               size:size)
        guard bounds.width>=200,bounds.height>=110 else {hoverDetailPanel.orderOut(nil);return}
        let tip=SidebarGeometry.arrowOffset(in:bounds,rowCenterY:anchor)
        if hoverTipOffset != tip {hoverTipOffset=tip}
        if hoverDetailPanel.frame != bounds {hoverDetailPanel.setFrame(bounds,display:true)}
        if !hoverDetailPanel.isVisible {hoverDetailPanel.orderFrontRegardless()}
    }
    func updatePreviewHeight(_ height:CGFloat,source:SidebarQuotaSource) {
        guard height.isFinite,height>0 else{return}
        let measured=ceil(height)
        DispatchQueue.main.async {[weak self] in
            guard let self,self.hoverSource==source,self.measuredPreviewHeight != measured,
                  let rail=self.handlePanel?.frame,let screen=self.screen else{return}
            self.measuredPreviewHeight=measured
            self.positionHoverDetail(rail:rail,in:screen.visibleFrame)
        }
    }
    func toggleDetails(activateApp: Bool = true) {
        guard preferences.sidebarEnabled else{return}
        if overviewOpen {dismiss();return}
        clearHoverSource()
        overviewOpen=true
        refreshRail()
        positionPanels();detailPanel?.presentForClick(activateApp: activateApp)
        installEventMonitors()
    }
    func dismiss() {
        guard overviewOpen else{return}
        if resizeSession != nil {resizeSession=nil;rememberDetailSize()}
        overviewOpen=false;removeEventMonitors();detailPanel?.orderOut(nil)
        hovering.remove(.detail)
        refreshRail()
    }
    func handlePointer(_ event:NSEvent)->Bool {
        // sendEvent also routes high-frequency mouse movement, scrolling and key
        // events here. Resolve global coordinates only for an actual gesture.
        guard event.type == .leftMouseDown ||
              (pointerAnchor != nil && (event.type == .leftMouseDragged || event.type == .leftMouseUp)),
              let handle=handlePanel else{return false}
        let point=eventScreenLocation(event) ?? handle.convertPoint(toScreen:event.locationInWindow)
        switch event.type {
        case .leftMouseDown:
            railTimer?.invalidate();railTimer=nil
            previewHideTimer?.invalidate();previewHideTimer=nil
            pointerAnchor=point
            freeDragOrigin=handle.frame.origin
            freeDragging=false
            return true
        case .leftMouseDragged:
            guard let anchor=pointerAnchor else{return false}
            guard freeDragging || hypot(point.x-anchor.x,point.y-anchor.y)>=4 else{return true}
            if !freeDragging {
                freeDragging=true
                if railOpen,let screen {
                    closeHoverRail()
                    let compact=SidebarGeometry.handle(in:screen.visibleFrame,side:preferences.sidebarSide,
                                                       position:preferences.sidebarPosition)
                    handle.setContentSize(compact.size)
                    freeDragOrigin=NSPoint(x:anchor.x-compact.width/2,y:anchor.y-compact.height/2)
                    updateChrome()
                }
                dismiss()
            }
            guard let origin=freeDragOrigin else{return false}
            handle.setFrameOrigin(NSPoint(x:origin.x+point.x-anchor.x,y:origin.y+point.y-anchor.y))
            return true
        case .leftMouseUp:
            guard let anchor=pointerAnchor else{return false}
            let moved=freeDragging,click=hypot(point.x-anchor.x,point.y-anchor.y)<4
            pointerAnchor=nil;freeDragOrigin=nil;freeDragging=false
            hovering.removeAll()
            if moved {finishDrag(at:point)} else if click {toggleDetails()}
            else {closeHoverRail();positionPanels();refreshRail()}
            return true
        default:return false
        }
    }
    func finishDrag(at point:NSPoint) {
        if let target=DesktopDocking.target(at:point,displays:displays) {applyDock(target);return}
        showFloating(at:point,preset:.custom,size:.mini)
    }
    func place(_ preset:DesktopPositionPreset,on screenID:String,x:Double=0.5,y:Double=0.5) {
        guard let model else{return}
        if preset == .custom {model.saveDesktopSettings(["positionPreset":preset.rawValue]);return}
        guard let display=displays.first(where:{$0.id==screenID}) ?? displays.first else{return}
        if let side=preset.side {
            guard applyDock(DesktopDockTarget(screenID:display.id,side:side,position:preset.position),preset:preset) else{return}
            model.windows.hideSticky()
        } else {showFloating(at:DesktopPlacement.point(x:x,y:y,in:display.frame),preset:preset)}
    }
    func placeCustomSticky(on screenID:String,x:Double,y:Double) {
        guard let display=displays.first(where:{$0.id==screenID}) ?? displays.first else{return}
        showFloating(at:DesktopPlacement.point(x:x,y:y,in:display.frame),preset:.custom)
    }
    private func floatingSettings(at point:NSPoint,preset:DesktopPositionPreset)->[String:Any] {
        guard let display=displays.first(where:{$0.frame.contains(point)}) ?? displays.first else{return [:]}
        let fractions=DesktopPlacement.fractions(point,in:display.frame)
        return ["positionPreset":preset.rawValue,"placementScreenID":display.id,"stickyPositionX":Double(fractions.x),"stickyPositionY":Double(fractions.y)]
    }
    private func showFloating(at point:NSPoint,preset:DesktopPositionPreset,size:StickySize?=nil) {
        guard let model,model.windows.hasWindow(.sticky) || model.statusBar?.openWindow != nil else {positionPanels();refreshRail();return}
        var settings=floatingSettings(at:point,preset:preset);settings["sidebarEnabled"]=false
        if let size {settings["stickySize"]=size.rawValue}
        guard model.saveDesktopSettings(settings),!model.desktopPreferences.sidebarEnabled else {
            positionPanels();refreshRail();return
        }
        model.windows.placeNextSticky(at:point,whenSize:size == nil ? nil:model.desktopPreferences.stickyContentSize)
        if !NSApp.isActive {NSApp.activate()}
        if !model.windows.presentExisting(.sticky) {model.statusBar?.openWindow?("sticky")}
    }
    @discardableResult func dockSticky(_ window:NSWindow)->Bool {
        guard let model else{return false}
        guard let target=DesktopDocking.target(for:window.frame,displays:displays) else {
            model.saveDesktopSettings(floatingSettings(at:NSPoint(x:window.frame.midX,y:window.frame.midY),preset:.custom))
            return false
        }
        guard applyDock(target) else{return false}
        model.stickyExpansion?.dismiss()
        model.windows.hideStickyForDocking(window)
        return true
    }
    @discardableResult private func applyDock(_ target:DesktopDockTarget,preset:DesktopPositionPreset = .custom)->Bool {
        guard let model else{return false}
        let followsPrimary=preferences.sidebarFollowPrimary && target.screenID==String(CGMainDisplayID())
        // Keep the current entry point available if saving the destination fails.
        guard model.saveDesktopSettings([
            "sidebarEnabled":true,"sidebarSide":target.side.rawValue,"sidebarScreenID":target.screenID,
            "sidebarFollowPrimary":followsPrimary,"sidebarPosition":target.position,
            "placementScreenID":target.screenID,"positionPreset":preset.rawValue
        ]) else {
            positionPanels();refreshRail()
            return false
        }
        menuScreenID = nil
        closeHoverRail()
        hovering.removeAll();dismiss()
        DispatchQueue.main.async {[weak self] in
            guard let self else{return}
            self.refreshRail();self.positionPanels()
        }
        return true
    }
    func makeContextMenu()->NSMenu {
        let menu=NSMenu();menu.autoenablesItems=false
        guard let model else{return menu}
        func item(_ title:String,_ id:String,selected:Bool=false,_ action:@escaping ()->Void)->NSMenuItem {
            let result=MiniRingMenuAction.item(title,selected:selected,action:action)
            result.identifier=NSUserInterfaceItemIdentifier(id)
            return result
        }
        menu.addItem(item(overviewOpen ? L("收起详情", "Hide Details"):L("展开详情", "Show Details"),"sidebar.details"){[weak self] in self?.toggleDetails()})
        menu.addItem(.separator())
        let center=NSMenuItem(title:L("便签环内显示", "Sticky Ring Content"),action:nil,keyEquivalent:"")
        center.identifier=NSUserInterfaceItemIdentifier("sidebar.center")
        let centerMenu=NSMenu()
        for choice in RingCenterContent.allCases {
            centerMenu.addItem(item(choice.title,"sidebar.center."+choice.rawValue,selected:model.desktopPreferences.ringCenter==choice){[weak model] in
                model?.saveDesktopSettings(["ringCenter":choice.rawValue])
            })
        }
        center.submenu=centerMenu;menu.addItem(center)
        let layout=NSMenuItem(title:L("单击展开", "On click"),action:nil,keyEquivalent:"")
        let layoutMenu=NSMenu()
        for choice in SidebarLayout.allCases {
            layoutMenu.addItem(item(choice.title,"sidebar.layout."+choice.rawValue,selected:model.desktopPreferences.sidebarLayout==choice){[weak model] in
                model?.saveDesktopSettings([SidebarLayout.clickPreferenceKey:choice.rawValue])
            })
        }
        layout.submenu=layoutMenu;menu.addItem(layout)
        let precision = NSMenuItem(title: L("额度小数位", "Quota decimals"), action: nil, keyEquivalent: "")
        precision.identifier = NSUserInterfaceItemIdentifier("sidebar.precision")
        let digits = NSMenu()
        for choice in QuotaPrecision.allCases {
            digits.addItem(item(choice.title, "sidebar.precision." + choice.rawValue,
                                selected: model.desktopPreferences.sidebarPrecision == choice) { [weak model] in
                model?.saveDesktopSettings([QuotaSurface.sidebar.rawValue: choice.rawValue])
            })
        }
        precision.submenu = digits
        menu.addItem(precision)
        let autoHide=model.desktopPreferences.sidebarAutoHide
        menu.addItem(item(L("自动隐藏", "Auto-hide"),"sidebar.autoHide",selected:autoHide){[weak model] in model?.saveDesktopSettings(["sidebarAutoHide":!autoHide])})
        let side=NSMenuItem(title:L("停靠位置", "Dock side"),action:nil,keyEquivalent:"")
        let sideMenu=NSMenu()
        for choice in SidebarSide.allCases {
            sideMenu.addItem(item(choice.title,"sidebar.side."+choice.rawValue,selected:model.desktopPreferences.sidebarSide==choice){[weak model] in
                model?.saveDesktopSettings(["sidebarSide":choice.rawValue])
            })
        }
        side.submenu=sideMenu;menu.addItem(side)
        let displayItem=NSMenuItem(title:L("显示器", "Display"),action:nil,keyEquivalent:"")
        displayItem.identifier=NSUserInterfaceItemIdentifier("sidebar.displays")
        let displayMenu=NSMenu()
        let followsPrimary=menuScreenID == nil && model.desktopPreferences.sidebarFollowPrimary
        displayMenu.addItem(item(L("跟随系统主屏幕", "Follow the main display"),"sidebar.display.primary",selected:followsPrimary){[weak self] in
            self?.followPrimary()
        })
        for (index,display) in displays.enumerated() {
            displayMenu.addItem(item("\(index+1). \(display.name)","sidebar.display."+display.id,selected:!followsPrimary && selectedDisplayID==display.id){[weak self] in self?.selectDisplay(display.id)})
        }
        displayItem.submenu=displayMenu;menu.addItem(displayItem)
        menu.addItem(.separator())
        menu.addItem(item(L("便签与侧边栏设置…", "Sticky & Sidebar Settings…"),"sidebar.settings"){[weak self,weak model] in
            self?.dismiss();model?.desktopTab = .sidebar;model?.settingsCategory = .desktop;model?.statusBar?.openWindow?("settings")
        })
        menu.addItem(item(L("余额与重置券…", "Balance & Reset Vouchers…"),"sidebar.reset"){[weak self,weak model] in
            self?.dismiss();model?.openQuota(.windows,revealReset:true);model?.statusBar?.openWindow?("dashboard")
        })
        menu.addItem(item(L("打开工作台", "Open Workbench"),"sidebar.workbench"){[weak self,weak model] in
            self?.dismiss();model?.statusBar?.openWindow?("dashboard")
        })
        menu.addItem(.separator())
        menu.addItem(item(L("关闭侧边栏", "Turn Off Sidebar"),"sidebar.close"){[weak model] in model?.saveDesktopSettings(["sidebarEnabled":false])})
        return menu
    }
    func drag(by translation:CGFloat,ended:Bool) {
        guard let screen,let handle=handlePanel else{return}
        railTimer?.invalidate();railTimer=nil
        if dragOrigin==nil {dragOrigin=handle.frame.midY}
        dragPosition=SidebarGeometry.position(centerY:(dragOrigin ?? handle.frame.midY)-translation,in:screen.visibleFrame)
        positionPanels()
        if ended {
            let position=dragPosition ?? preferences.sidebarPosition
            dragOrigin=nil;dragPosition=nil
            if model?.saveDesktopSettings(["sidebarPosition":position,"sidebarScreenID":Self.screenID(screen),
                                            "sidebarFollowPrimary":preferences.sidebarFollowPrimary && Self.screenID(screen) == String(CGMainDisplayID())]) == true {
                menuScreenID = nil
            }
            positionPanels();refreshRail()
        }
    }
    private func installEventMonitors() {
        removeEventMonitors()
        // Mouse-only global observation does not need Input Monitoring permission.
        globalClick=NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]){[weak self] _ in
            MainActor.assumeIsolated {if self?.contextMenuTracking != true {self?.dismiss()}}
        }
        localEvents=NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.keyDown]){[weak self] event in
            let consumed=MainActor.assumeIsolated {
                guard let self,!self.contextMenuTracking else{return false}
                if event.type == .keyDown {
                    if event.keyCode==53,event.window === self.detailPanel {self.dismiss();return true}
                } else if event.window !== self.detailPanel && event.window !== self.handlePanel {self.dismiss()}
                return false
            }
            return consumed ? nil:event
        }
    }
    private func removeEventMonitors() {
        if let globalClick {NSEvent.removeMonitor(globalClick)};globalClick=nil
        if let localEvents {NSEvent.removeMonitor(localEvents)};localEvents=nil
    }
    deinit {
        railTimer?.invalidate()
        previewHideTimer?.invalidate()
        if let screenObserver {NotificationCenter.default.removeObserver(screenObserver)}
        if let accessibilityObserver {NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver)}
        if let keyObserver {NotificationCenter.default.removeObserver(keyObserver)}
        if let resizeObserver {NotificationCenter.default.removeObserver(resizeObserver)}
        if let globalClick {NSEvent.removeMonitor(globalClick)}
        if let localEvents {NSEvent.removeMonitor(localEvents)}
    }
}

private struct SidebarHandleRoot:View {
    @ObservedObject var model:PulseModel
    @ObservedObject var controller:SidebarController
    var body:some View {
        ZStack {
            if controller.railOpen {
                SidebarUsageRail(snapshot:model.snapshot,running:model.running,antigravity:model.desktopPreferences.antigravityEnabled,
                                 selected:controller.hoverSource,open:{controller.toggleDetails()},
                                 hover:{controller.hoverProvider($0,inside:$1)})
            } else {
                SidebarHandle(snapshot:model.snapshot,handleStyle:model.desktopPreferences.sidebarHandleStyle,
                              handleColor:model.desktopPreferences.sidebarHandleColor,running:model.running,
                              action:{controller.toggleDetails()})
            }
        }
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .modifier(SidebarDockGlass(outline:SidebarRailOutline(side:model.desktopPreferences.sidebarSide,expanded:controller.railOpen)))
            .onHover {controller.hover($0,surface:.handle)}
            .onChange(of: PulseL10n.english) { _, _ in controller.refreshPanelTitles() }
            .desktopAppearance(model.desktopPreferences, quota: .sidebar)
            .preferredColorScheme(model.desktopPreferences.prefersDarkGlass ? .dark:model.appearance.preferredScheme)
            .environment(\.locale,PulseL10n.locale)
    }
}

private struct SidebarProviderRoot:View {
    @ObservedObject var model:PulseModel
    @ObservedObject var controller:SidebarController
    var body:some View {
        let side=model.desktopPreferences.sidebarSide
        Group {
            if let source=controller.hoverSource {
                SidebarProviderPreview(source:source,snapshot:model.snapshot,running:model.running,
                                       preferences:model.desktopPreferences,
                                       contentHeightChanged:{controller.updatePreviewHeight($0,source:source)})
                    .id(source)
            }
        }
        .padding(side == .right ? .trailing:.leading,SidebarGeometry.calloutDepth)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .modifier(SidebarDockGlass(outline:SidebarCalloutOutline(side:side,tipOffset:controller.hoverTipOffset), interactive:false))
        .onHover {controller.hover($0,surface:.preview)}
        .desktopAppearance(model.desktopPreferences, quota: .sidebar)
        .preferredColorScheme(model.desktopPreferences.prefersDarkGlass ? .dark:model.appearance.preferredScheme)
        .environment(\.locale,PulseL10n.locale)
    }
}

private struct SidebarDetailRoot:View {
    @ObservedObject var model:PulseModel
    @ObservedObject var controller:SidebarController
    var body:some View {
        let preferences=model.desktopPreferences
        Group {
            if preferences.sidebarLayout == .detail {
                SidebarDetailContent(snapshot:model.snapshot,running:model.running,style:preferences.sidebarStyle,
                    content:preferences.sidebarContent,antigravityEnabled:preferences.antigravityEnabled,drawsSurface:false,
                    openTask:{task in controller.dismiss();model.openTask(task)},
                    openWorkbench:openQuotaWorkbench,openSettings:openSettings,close:{controller.dismiss()})
            } else {
                SidebarQuotaPanel(rows:SidebarQuotaReadout.quick(snapshot:model.snapshot,running:model.running,antigravity:preferences.antigravityEnabled),
                                  layout:preferences.sidebarLayout,showReset:preferences.sidebarContent.sections.contains(.reset),
                                  style:preferences.sidebarStyle,
                                  status:quotaStatus,openWorkbench:openQuotaWorkbench,openSettings:openSettings,close:{controller.dismiss()})
            }
        }
            .onHover {controller.hover($0,surface:.detail)}
            .desktopAppearance(preferences, quota: .sidebar)
            .preferredColorScheme(preferences.prefersDarkGlass ? .dark:model.appearance.preferredScheme)
            .environment(\.locale,PulseL10n.locale)
    }
    private var quotaStatus:String? {
        guard model.running else{return L("监控已暂停", "Monitoring paused")}
        if model.desktopPreferences.antigravityEnabled {
            if let error=model.snapshot.antigravity?.error {return PulseL10n.message(error)}
            if model.snapshot.antigravity?.isFresh != true {return L("等待 Antigravity 额度同步", "Waiting for Antigravity quota")}
        }
        return model.snapshot.stale ? L("等待 Codex 额度同步", "Waiting for Codex quota") : nil
    }
    private func openWorkbench() {
        controller.dismiss();model.statusBar?.openWindow?("dashboard")
    }
    private func openQuotaWorkbench() {
        model.openQuota(.windows)
        openWorkbench()
    }
    private func openSettings() {
        controller.dismiss();model.desktopTab = .sidebar;model.settingsCategory = .desktop;model.statusBar?.openWindow?("settings")
    }
}
