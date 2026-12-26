import AppKit
import SwiftUI
@main struct WindowPresentationTests {
 @MainActor static func drainMainQueue() {
  var completed=false
  DispatchQueue.main.async {completed=true}
  let deadline=Date().addingTimeInterval(2)
  while !completed && Date()<deadline {
   RunLoop.main.run(until:Date().addingTimeInterval(0.02))
  }
  precondition(completed,"main queue did not drain before the deadline")
 }
 @MainActor static func main() {
  _=NSApplication.shared
  let displays = [
    PulseMenuDisplay(id:"base", frame:CGRect(x:0,y:0,width:1440,height:900),visible:CGRect(x:0,y:0,width:1440,height:875)),
    PulseMenuDisplay(id:"left", frame:CGRect(x:-1080,y:-140,width:1080,height:1920),visible:CGRect(x:-1080,y:-140,width:1080,height:1890)),
    PulseMenuDisplay(id:"upper", frame:CGRect(x:0,y:900,width:2560,height:1440),visible:CGRect(x:0,y:900,width:2560,height:1416))
  ]
  for target in displays {
    let point = NSPoint(x:target.frame.midX,y:target.frame.maxY-2)
    precondition(!target.visible.contains(point) && PulseMenuDisplay.at(point, in:displays) == target,
                 "the menu bar belongs to the full display frame")
    for size in [NSSize(width:64,height:64),NSSize(width:344,height:400)] {
        let origin=target.origin(center:point,size:size)
        precondition(target.visible.contains(NSRect(origin:origin,size:size)))
    }
  }
  precondition(PulseMenuDisplay.at(NSPoint(x:-1350,y:4000),in:displays) == nil)
  let main=NSWindow(),sticky=NSWindow(),settings=NSWindow()
  var shown:[NSWindow]=[],hidden:[NSWindow]=[],opened:[String]=[]
  let coordinator=PulseWindowCoordinator(show:{shown.append($0)},hide:{hidden.append($0)})
  coordinator.register(.dashboard,window:main)
  coordinator.present(.sticky){opened.append($0)}
  precondition(opened==["sticky"] && hidden.last === main)
  coordinator.register(.sticky,window:sticky)
  drainMainQueue()
  precondition(shown.last === sticky && coordinator.selected == .sticky)
  coordinator.present(.dashboard){opened.append($0)}
  precondition(!hidden.contains { $0 === sticky } && shown.last === main, "opening the workbench must keep the sticky card")
  coordinator.present(.sticky){opened.append($0)}
  coordinator.present(.sticky){opened.append($0)}
  precondition(opened==["sticky"],"reuse known windows")
  precondition(!hidden.contains{$0 === settings},"settings is outside the mode pair")
  let focus=FocusView();sticky.contentView=focus;sticky.makeFirstResponder(focus)
  precondition(sticky.firstResponder === focus)
  coordinator.present(.sticky){_ in}
  drainMainQueue()
  precondition(sticky.firstResponder !== focus,"opening clears toolbar autofocus")
  sticky.makeFirstResponder(focus)
  coordinator.becameKey(.sticky,window:sticky)
  precondition(sticky.firstResponder === focus,"normal focus return preserves keyboard focus")
  coordinator.becameKey(.dashboard,window:main)
  precondition(!hidden.contains { $0 === sticky } && coordinator.selected == .dashboard)
  let mainFocus=FocusView();main.contentView=mainFocus;main.makeFirstResponder(mainFocus)
  coordinator.present(.dashboard){_ in}
  drainMainQueue()
  precondition(main.firstResponder !== mainFocus,"dashboard opening clears automatic button focus")
  main.makeFirstResponder(mainFocus)
  coordinator.becameKey(.dashboard,window:main)
  precondition(main.firstResponder === mainFocus,"dashboard focus return preserves deliberate keyboard focus")
  let lateMain=NSWindow(),lateSticky=KeyWindow()
  var lateHidden:[NSWindow]=[]
  let delayed=PulseWindowCoordinator(show:{_ in},hide:{lateHidden.append($0)})
  delayed.register(.dashboard,window:lateMain)
  delayed.present(.sticky){_ in}
  delayed.present(.dashboard){_ in}
  delayed.register(.sticky,window:lateSticky)
  delayed.becameKey(.sticky,window:lateSticky)
  precondition(delayed.selected == .dashboard,"late creation must not reverse newer request")
  precondition(lateHidden.last === lateSticky)
  delayed.present(.sticky){_ in}
  precondition(delayed.selected == .sticky && !lateSticky.isExcludedFromWindowsMenu)
  delayed.becameKey(.dashboard,window:lateMain)
  delayed.becameKey(.sticky,window:lateSticky)
  precondition(delayed.selected == .sticky,"native activation works after explicit reopening")
  let registeredMain=NSWindow(),registeredSticky=NSWindow()
  let registered=PulseWindowCoordinator(show:{_ in},hide:{_ in})
  registered.register(.dashboard,window:registeredMain)
  registered.present(.sticky){_ in}
  registered.register(.sticky,window:registeredSticky)
  registered.present(.dashboard){_ in}
  registered.becameKey(.sticky,window:registeredSticky)
  precondition(registered.selected == .dashboard,"late key event after registration must not reverse selection")
  registered.unregister(.sticky,window:registeredSticky)
  var reopened=false
  registered.present(.sticky){_ in reopened=true}
  precondition(reopened,"detached pending window can be reopened")
  precondition(coordinator.hasWindow(.sticky))
  coordinator.placeNextSticky(at:NSPoint(x:500,y:400))
  precondition(coordinator.presentExisting(.sticky))
  coordinator.hideStickyForDocking(sticky)
  precondition(hidden.last === sticky && coordinator.selected==nil,"docking hides only sticky and clears its automatic presentation")
  checkCompanionLifecycle()
  print("PASS: display geometry, sticky continuity, real close, target reuse, settings isolation and focus")
 }
 @MainActor static func checkCompanionLifecycle() {
  let coordinator=PulseWindowCoordinator()
  func host(_ mode: PulseWindowMode) -> NSWindow {
    let win=NSWindow(contentRect:CGRect(x:120,y:140,width:320,height:220),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    win.isReleasedWhenClosed=false
    win.animationBehavior = .none
    let control=WindowModeRegistration.RegistrationView()
    control.mode=mode
    control.coordinator=coordinator
    win.contentView=control
    drainMainQueue()
    return win
  }
  let card=host(.sticky)
  card.level = .floating
  coordinator.present(.sticky){_ in preconditionFailure("registered sticky should be reusable")}
  let oldFrame=card.frame
  precondition(card.collectionBehavior.contains([.fullScreenAuxiliary,.moveToActiveSpace,.canJoinAllApplications]))
  for _ in 0..<2 {
    let main=host(.dashboard)
    coordinator.present(.dashboard){_ in preconditionFailure()}
    drainMainQueue()
    precondition(card.isVisible && main.isVisible && card.level == .floating && card.frame == oldFrame)
    main.orderOut(nil)
    precondition(coordinator.selected == .dashboard, "hide is not a close")
    coordinator.present(.dashboard){_ in preconditionFailure()}
    main.performClose(nil)
    drainMainQueue()
    precondition(card.isVisible && card.frame == oldFrame && coordinator.selected == .sticky && !coordinator.hasWindow(.dashboard))
  }
  let main=host(.dashboard)
  coordinator.present(.dashboard){_ in preconditionFailure()}
  coordinator.hideStickyForDocking(card)
  main.performClose(nil)
  drainMainQueue()
  precondition(!card.isVisible && coordinator.selected == nil, "explicit docking wins over returning to the ring")
  let other=host(.dashboard)
  coordinator.present(.dashboard){_ in preconditionFailure()}
  other.performClose(nil)
  drainMainQueue()
  precondition(!card.isVisible && coordinator.selected == nil, "closing a standalone workbench must not revive hidden cards")
  card.close()
 }
 final class KeyWindow:NSWindow {override var isKeyWindow:Bool {true}}
 final class FocusView:NSView {override var acceptsFirstResponder:Bool {true}}
}
