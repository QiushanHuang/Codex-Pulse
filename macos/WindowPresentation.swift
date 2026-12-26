import AppKit
import SwiftUI

enum PulseWindowMode:String {case dashboard,sticky}

/// Capture the display before NSMenu begins tracking. A menu bar is outside visibleFrame.
struct PulseMenuDisplay: Equatable {
    let id: String
    let frame: NSRect
    let visible: NSRect

    static func at(_ point: NSPoint, in displays: [Self]) -> Self? {
        displays.first { $0.frame.contains(point) }
    }

    @MainActor static var connected: [Self] {
        NSScreen.screens.map { screen in
            Self(id: displayID(screen), frame: screen.frame, visible: screen.visibleFrame)
        }
    }
    @MainActor static func displayID(_ screen: NSScreen) -> String {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.stringValue ?? ""
    }
    @MainActor static func current(_ id: String?) -> Self? {
        connected.first { $0.id == id }
    }
    func origin(center: NSPoint, size: NSSize) -> NSPoint {
        func offset(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat, _ length: CGFloat) -> CGFloat {
            let gap = min(8, max(0, (high - low - length) / 2))
            return max(low + gap, min(value - length / 2, high - length - gap))
        }
        return NSPoint(x: offset(center.x, visible.minX, visible.maxX, size.width),
                       y: offset(center.y, visible.minY, visible.maxY, size.height))
    }
}

@MainActor final class PulseWindowCoordinator {
    private weak var dashboard:NSWindow?
    private weak var sticky:NSWindow?
    private(set) var selected:PulseWindowMode?
    private var stickyPlacement:(center:NSPoint,contentSize:NSSize?,displayID:String?)?
    private var placementRevision = 0
    private weak var companion: NSWindow?
    private var keepingDashboard = false
    private var stickyDocked = false
    private var inspectingFullScreen = false
    private var presenting=false
    private var waitingForWindow=false
    private var pendingCreations:Set<PulseWindowMode>=[]
    private var cancelledCreations:[PulseWindowMode:Bool]=[:]
    private var initialFocus:Set<PulseWindowMode>=[.dashboard,.sticky]
    private let show:@MainActor (NSWindow)->Void
    private let hide:@MainActor (NSWindow)->Void
    init(show:@escaping @MainActor (NSWindow)->Void = {$0.deminiaturize(nil);$0.makeKeyAndOrderFront(nil)},hide:@escaping @MainActor (NSWindow)->Void = {$0.orderOut(nil)}) {
        self.show=show;self.hide=hide
    }
    private func window(_ mode:PulseWindowMode)->NSWindow? {mode == .dashboard ? dashboard:sticky}
    func hasWindow(_ mode:PulseWindowMode)->Bool {window(mode) != nil}
    var hasMenuPlacement: Bool { stickyPlacement?.displayID != nil }
    func placeNextSticky(at center:NSPoint,whenSize contentSize:NSSize?=nil) {
        placementRevision += 1
        stickyPlacement=(center,contentSize,nil)
    }
    func placeFromMenu(on display: PulseMenuDisplay, preferredCenter: NSPoint, size: NSSize) {
        // Reopening on the same display keeps the user's exact dragged position.
        let center: NSPoint
        if let sticky, display.visible.contains(sticky.frame) {
            center = NSPoint(x: sticky.frame.midX, y: sticky.frame.midY)
        } else { center = preferredCenter }
        placementRevision += 1
        stickyPlacement = (center, sticky == nil ? size : nil, display.id)
    }
    @discardableResult func presentExisting(_ mode:PulseWindowMode)->Bool {
        guard window(mode) != nil else{return false}
        present(mode){_ in};return true
    }
    func hideSticky() {if let sticky {hideStickyForDocking(sticky)}}
    func hideStickyForDocking(_ window:NSWindow) {
        guard sticky === window else{return}
        hide(window);stickyPlacement=nil;placementRevision += 1
        stickyDocked = true
        companion = nil
        if selected == .sticky {selected=dashboard?.isVisible == true ? .dashboard : nil}
    }
    private func positionSticky(_ window:NSWindow,center:NSPoint,displayID:String?) {
        let displays = PulseMenuDisplay.connected
        guard let target = displays.first(where: { $0.id == displayID })
            ?? PulseMenuDisplay.at(center, in: displays) ?? displays.first else {return}
        let origin = target.origin(center: center, size: window.frame.size)
        if window.frame.origin != origin {window.setFrameOrigin(origin)}
        if !window.frameAutosaveName.isEmpty {window.saveFrame(usingName:window.frameAutosaveName)}
    }
    private func prepareSticky(_ window: NSWindow) {
        var behavior = window.collectionBehavior
        behavior.subtract([.canJoinAllSpaces, .moveToActiveSpace, .fullScreenPrimary, .fullScreenNone, .primary, .auxiliary])
        behavior.formUnion([.fullScreenAuxiliary, .canJoinAllApplications])
        behavior.insert(inspectingFullScreen ? .canJoinAllSpaces : .moveToActiveSpace)
        if window.collectionBehavior != behavior { window.collectionBehavior = behavior }
    }
    func fullScreen(_ entering: Bool, window: NSWindow) {
        guard window === dashboard else {return}
        inspectingFullScreen = entering
        if let sticky, !stickyDocked {
            if entering, sticky.isVisible, !sticky.isMiniaturized { companion = sticky }
            prepareSticky(sticky)
        }
    }
    private func updateCompanions(_ mode: PulseWindowMode) {
        if mode == .dashboard {
            if let sticky, !stickyDocked, sticky.isVisible, !sticky.isMiniaturized, cancelledCreations[.sticky] == nil {
                companion = sticky
            }
        } else if !keepingDashboard, let dashboard, !dashboard.styleMask.contains(.fullScreen) {
            hide(dashboard)
        }
    }
    func register(_ mode:PulseWindowMode,window:NSWindow) {
        guard self.window(mode) !== window else{return}
        if mode == .dashboard {dashboard=window} else {sticky=window;prepareSticky(window)}
        initialFocus.insert(mode)
        if pendingCreations.contains(mode),let selected,selected != mode {
            cancelledCreations[mode]=window.isExcludedFromWindowsMenu
            window.isExcludedFromWindowsMenu=true
            hide(window)
        } else if window.isKeyWindow {becameKey(mode,window:window)}
        DispatchQueue.main.async {[weak self,weak window] in
            guard let self,let window,self.window(mode) === window else{return}
            if self.cancelledCreations[mode] != nil {self.hide(window)}
            else if self.selected == mode && self.waitingForWindow {self.finish(mode,window:window)}
            else if self.selected == .sticky,mode == .dashboard,!self.keepingDashboard,!window.isKeyWindow,
                    !window.styleMask.contains(.fullScreen) {self.hide(window)}
        }
    }
    func unregister(_ mode:PulseWindowMode,window:NSWindow) {
        guard self.window(mode) === window else{return}
        pendingCreations.remove(mode)
        if let original=cancelledCreations.removeValue(forKey:mode){window.isExcludedFromWindowsMenu=original}
        if mode == .dashboard {dashboard=nil} else {sticky=nil}
    }
    // Only a real close changes the user's intent. SwiftUI also detaches and
    // reattaches its NSViews while changing chrome, display or full-screen state.
    func willClose(_ mode: PulseWindowMode, window: NSWindow) {
        guard self.window(mode) === window else { return }
        let previous = companion
        companion = nil
        unregister(mode,window:window)
        if mode == .sticky {
            stickyPlacement = nil
            placementRevision += 1
            if selected == .sticky { selected = dashboard?.isVisible == true ? .dashboard : nil }
            return
        }
        if selected == .dashboard { selected = nil }
        inspectingFullScreen = false
        if let sticky { prepareSticky(sticky) }
        guard let previous, previous === sticky, !stickyDocked, !previous.isMiniaturized else { return }
        selected = .sticky
        // Finish AppKit's close transaction first. Don't reopen a card that the
        // user closed or docked in the meantime, and don't activate a hidden app.
        DispatchQueue.main.async { [weak self, weak previous] in
            guard let self, let previous, self.sticky === previous, self.selected == .sticky,
                  !previous.isMiniaturized, !NSApp.isHidden, !previous.isVisible else {return}
            previous.orderFront(nil)
        }
    }
    func present(_ mode:PulseWindowMode,open:(String)->Void) {
        if mode == .sticky {
            stickyDocked = false
            keepingDashboard = stickyPlacement?.displayID != nil
        } else if pendingCreations.contains(.sticky) {
            stickyPlacement = nil
            placementRevision += 1
        }
        selected=mode
        let otherMode:PulseWindowMode = mode == .sticky ? .dashboard:.sticky
        if pendingCreations.contains(otherMode),let other=window(otherMode),cancelledCreations[otherMode] == nil {
            cancelledCreations[otherMode]=other.isExcludedFromWindowsMenu
            other.isExcludedFromWindowsMenu=true
        }
        updateCompanions(mode)
        if let target=window(mode){finish(mode,window:target)}
        else {waitingForWindow=true;if pendingCreations.insert(mode).inserted {open(mode.rawValue)}}
    }
    private func finish(_ mode:PulseWindowMode,window:NSWindow) {
        if let original=cancelledCreations.removeValue(forKey:mode){window.isExcludedFromWindowsMenu=original}
        pendingCreations.remove(mode)
        waitingForWindow=false;presenting=true
        if mode == .sticky {
            prepareSticky(window)
            if stickyPlacement?.displayID != nil { placeStickyIfReady(window) }
        }
        show(window);presenting=false
        if mode == .sticky && keepingDashboard && !NSApp.isActive {window.orderFrontRegardless()}
        if mode == .sticky {placeStickyIfReady(window)}
        initialFocus.remove(mode);clearInitialFocus(mode,window:window)
    }
    func placeStickyIfReady(_ window:NSWindow) {
        guard sticky === window,selected == .sticky,let placement=stickyPlacement else{return}
        if let expected=placement.contentSize {
            let actual=window.contentRect(forFrameRect:window.frame).size
            guard abs(actual.width-expected.width)<1,abs(actual.height-expected.height)<1 else{return}
        }
        stickyPlacement=nil
        let revision = placementRevision
        positionSticky(window,center:placement.center,displayID:placement.displayID)
        DispatchQueue.main.async {[weak self,weak window] in
            guard let self,let window,self.sticky === window,self.selected == .sticky,
                  self.placementRevision == revision,self.stickyPlacement==nil else{return}
            self.positionSticky(window,center:placement.center,displayID:placement.displayID)
        }
    }
    func becameKey(_ mode:PulseWindowMode,window:NSWindow) {
        guard !presenting,self.window(mode) === window else{return}
        guard cancelledCreations[mode] == nil else {hide(window);return}
        pendingCreations.remove(mode)
        let changing=selected != mode
        selected=mode;waitingForWindow=false
        if mode == .dashboard { updateCompanions(.dashboard) }
        else { placeStickyIfReady(window) }
        if changing || initialFocus.contains(mode) {initialFocus.remove(mode);clearInitialFocus(mode,window:window)}
    }
    private func clearInitialFocus(_ mode:PulseWindowMode,window:NSWindow) {
        // Opening either view should not auto-focus its first button.
        // Subsequent Tab navigation keeps the native visible focus indication.
        window.makeFirstResponder(nil)
        DispatchQueue.main.async {[weak self,weak window] in
            guard let self,let window,self.selected == mode,self.window(mode) === window else{return}
            window.makeFirstResponder(nil)
        }
    }
}

struct WindowModeRegistration:NSViewRepresentable {
    let mode:PulseWindowMode
    let coordinator:PulseWindowCoordinator
    func makeNSView(context:Context)->RegistrationView {let view=RegistrationView();view.mode=mode;view.coordinator=coordinator;return view}
    func updateNSView(_ view:RegistrationView,context:Context){view.mode=mode;view.coordinator=coordinator;view.attach()}
    static func dismantleNSView(_ view:RegistrationView,coordinator:()){view.detach()}
    final class RegistrationView:NSView {
        var mode:PulseWindowMode = .dashboard
        weak var coordinator:PulseWindowCoordinator?
        private weak var observed:NSWindow?
        private var observers: [NSObjectProtocol] = []
        override func viewDidMoveToWindow(){super.viewDidMoveToWindow();attach()}
        func attach(){
            guard observed !== window else{return}
            detach();guard let window else{return};observed=window
            coordinator?.register(mode,window:window)
            func observe(_ name: Notification.Name, _ action: @escaping @MainActor (RegistrationView, NSWindow) -> Void) {
                observers.append(NotificationCenter.default.addObserver(forName:name,object:window,queue:.main){[weak self,weak window] _ in
                    MainActor.assumeIsolated {
                        guard let self,let window, self.observed === window else{return}
                        action(self, window)
                    }
                })
            }
            observe(NSWindow.willCloseNotification) { view, window in
                view.coordinator?.willClose(view.mode,window:window)
            }
            if mode == .dashboard {
                observe(NSWindow.willEnterFullScreenNotification) { $0.coordinator?.fullScreen(true, window: $1) }
                observe(NSWindow.didExitFullScreenNotification) { $0.coordinator?.fullScreen(false, window: $1) }
            }
            DispatchQueue.main.async {[weak self,weak window] in
                guard let self,let window,self.observed === window else{return}
                self.configureTitleBar(window)
            }
            observe(NSWindow.didBecomeKeyNotification) { view, window in
                view.configureTitleBar(window)
                view.coordinator?.becameKey(view.mode,window:window)
            }
        }
        private func configureTitleBar(_ window:NSWindow) {
            guard mode == .dashboard else{return}
            // Keep the workbench columns below the AppKit title bar.
            window.titlebarAppearsTransparent=false
            window.styleMask.remove(.fullSizeContentView)
        }
        func detach(){
            observers.forEach {NotificationCenter.default.removeObserver($0)}
            observers.removeAll()
            if let observed{coordinator?.unregister(mode,window:observed)};observed=nil
        }
        deinit{ observers.forEach {NotificationCenter.default.removeObserver($0)} }
    }
}
