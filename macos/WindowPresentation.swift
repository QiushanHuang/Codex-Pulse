import AppKit
import SwiftUI

enum PulseWindowMode:String {case dashboard,sticky}

@MainActor final class PulseWindowCoordinator {
    private weak var dashboard:NSWindow?
    private weak var sticky:NSWindow?
    private(set) var selected:PulseWindowMode?
    private var stickyPlacement:(center:NSPoint,contentSize:NSSize?)?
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
    func placeNextSticky(at center:NSPoint,whenSize contentSize:NSSize?=nil) {
        stickyPlacement=(center,contentSize)
    }
    @discardableResult func presentExisting(_ mode:PulseWindowMode)->Bool {
        guard window(mode) != nil else{return false}
        present(mode){_ in};return true
    }
    func hideSticky() {if let sticky {hideStickyForDocking(sticky)}}
    func hideStickyForDocking(_ window:NSWindow) {
        guard sticky === window else{return}
        hide(window);stickyPlacement=nil
        if selected == .sticky {selected=nil}
    }
    private func positionSticky(_ window:NSWindow,center:NSPoint) {
        guard let screen=NSScreen.screens.first(where:{$0.visibleFrame.contains(center)}) ?? NSScreen.main else{return}
        let bounds=screen.visibleFrame
        window.setFrameOrigin(NSPoint(x:max(bounds.minX+8,min(center.x-window.frame.width/2,bounds.maxX-window.frame.width-8)),
                                      y:max(bounds.minY+8,min(center.y-window.frame.height/2,bounds.maxY-window.frame.height-8))))
        if !window.frameAutosaveName.isEmpty {window.saveFrame(usingName:window.frameAutosaveName)}
    }
    private func opposite(_ mode:PulseWindowMode)->NSWindow? {mode == .dashboard ? sticky:dashboard}
    func register(_ mode:PulseWindowMode,window:NSWindow) {
        guard self.window(mode) !== window else{return}
        if mode == .dashboard {dashboard=window} else {sticky=window}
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
            else if let selected=self.selected,selected != mode,!window.isKeyWindow {self.hide(window)}
        }
    }
    func unregister(_ mode:PulseWindowMode,window:NSWindow) {
        guard self.window(mode) === window else{return}
        pendingCreations.remove(mode)
        if let original=cancelledCreations.removeValue(forKey:mode){window.isExcludedFromWindowsMenu=original}
        if mode == .dashboard {dashboard=nil} else {sticky=nil}
    }
    func present(_ mode:PulseWindowMode,open:(String)->Void) {
        selected=mode
        let otherMode:PulseWindowMode = mode == .sticky ? .dashboard:.sticky
        if pendingCreations.contains(otherMode),let other=window(otherMode),cancelledCreations[otherMode] == nil {
            cancelledCreations[otherMode]=other.isExcludedFromWindowsMenu
            other.isExcludedFromWindowsMenu=true
        }
        if let other=opposite(mode){hide(other)}
        if let target=window(mode){finish(mode,window:target)}
        else {waitingForWindow=true;if pendingCreations.insert(mode).inserted {open(mode.rawValue)}}
    }
    private func finish(_ mode:PulseWindowMode,window:NSWindow) {
        if let original=cancelledCreations.removeValue(forKey:mode){window.isExcludedFromWindowsMenu=original}
        pendingCreations.remove(mode)
        waitingForWindow=false;presenting=true
        if let other=opposite(mode){hide(other)}
        show(window);presenting=false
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
        positionSticky(window,center:placement.center)
        DispatchQueue.main.async {[weak self,weak window] in
            guard let self,let window,self.sticky === window,self.selected == .sticky,self.stickyPlacement==nil else{return}
            self.positionSticky(window,center:placement.center)
        }
    }
    func becameKey(_ mode:PulseWindowMode,window:NSWindow) {
        guard !presenting,self.window(mode) === window else{return}
        guard cancelledCreations[mode] == nil else {hide(window);return}
        pendingCreations.remove(mode)
        let changing=selected != mode
        selected=mode;waitingForWindow=false
        if let other=opposite(mode){hide(other)}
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
        private var token:NSObjectProtocol?
        override func viewDidMoveToWindow(){super.viewDidMoveToWindow();attach()}
        func attach(){
            guard observed !== window else{return}
            detach();guard let window else{return};observed=window
            coordinator?.register(mode,window:window)
            DispatchQueue.main.async {[weak self,weak window] in
                guard let self,let window,self.observed === window else{return}
                self.configureTitleBar(window)
            }
            token=NotificationCenter.default.addObserver(forName:NSWindow.didBecomeKeyNotification,object:window,queue:.main){[weak self,weak window] _ in
                MainActor.assumeIsolated {
                    guard let self,let window else{return}
                    self.configureTitleBar(window)
                    self.coordinator?.becameKey(self.mode,window:window)
                }
            }
        }
        private func configureTitleBar(_ window:NSWindow) {
            guard mode == .dashboard else{return}
            // Keep the workbench columns below the AppKit title bar.
            window.titlebarAppearsTransparent=false
            window.styleMask.remove(.fullSizeContentView)
        }
        func detach(){if let token{NotificationCenter.default.removeObserver(token)};token=nil;if let observed{coordinator?.unregister(mode,window:observed)};observed=nil}
        deinit{if let token{NotificationCenter.default.removeObserver(token)}}
    }
}
