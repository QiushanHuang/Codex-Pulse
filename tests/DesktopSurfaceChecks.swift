import AppKit
import SwiftUI

@MainActor enum DesktopFixture {
    static var now:Double {Date().timeIntervalSince1970}
    static var demoUsage:AccountUsage {
        let formatter=DateFormatter();formatter.dateFormat="yyyy-MM-dd"
        return AccountUsage(days:(0..<56).map {index in
            UsageDay(date:formatter.string(from:Calendar.current.date(byAdding:.day,value:-index,to:Date())!),tokens:((index*17)%23+1)*125000)
        },lifetimeTokens:251_234_567)
    }
    static var snapshot:PulseSnapshot {
        PulseSnapshot(generatedAt:now,quotaAt:now,windows:[
            QuotaWindow(id:"short",bucket:"codex",name:"Codex",label:"5 小时",used:24,remaining:76,reset:now+8400,burnRate:6.2,hoursLeft:12.3,history:(0..<12).map{QuotaPoint(at:now-Double(11-$0)*300,remaining:88-Double($0))}),
            QuotaWindow(id:"weekly",bucket:"codex",name:"Codex",label:"每周",used:38,remaining:62,reset:now+264000,burnRate:2.1,hoursLeft:29.5,history:(0..<12).map{QuotaPoint(at:now-Double(11-$0)*300,remaining:68-Double($0)*0.55)})
        ],tasks:[
            PulseTask(id:"12345678-1234-1234-1234-123456789001",title:"完善桌面状态面板",status:"active",at:now-20,tokensUsed:1234567,inputTokens:1214567,outputTokens:20000,cachedInputTokens:1000000),
            PulseTask(id:"12345678-1234-1234-1234-123456789002",title:"检查新版本的界面与快捷操作",status:"active",at:now-60,tokensUsed:42800),
            PulseTask(id:"12345678-1234-1234-1234-123456789003",title:"整理本周工作记录",status:"completed",at:now-600,tokensUsed:9360)
        ],events:[],quotaError:nil,taskError:nil,resetCredits:2,credits:PulseCredits(balance:128.5,unlimited:false),accountKey:String(repeating:"a",count:64),resetVouchers:[ResetVoucher(id:"demo",expiresAt:now+86400*3,grantedAt:now-100)],usage:demoUsage,usageAt:now,keyboard:KeyboardState(status:"off",message:"演示数据"))
    }
    static var usageHistory:UsageHistoryReply {
        UsageHistoryReply(start:now-3600,end:now,generatedAt:now,
            creditPoints:(0..<13).map{UsageTimelinePoint(at:now-3600+Double($0)*300,value:250-Double($0)*7,segment:0)},
            creditChanges:(1..<13).map{UsageTimelinePoint(at:now-3600+Double($0)*300,value:7)},
            quotas:[UsageQuotaSeries(id:"short",label:"Codex · 5 小时",points:(0..<13).map{UsageTimelinePoint(at:now-3600+Double($0)*300,value:90-Double($0)*2)})],
            tokenPoints:(1..<13).map{UsageTimelinePoint(at:now-3600+Double($0)*300,value:Double($0)*1600+4500,perMinute:Double($0)*320+900)},
            tasks:[UsageTaskSummary(id:"demo",title:"完善桌面状态面板",tokens:124800,perMinute:2080,firstAt:now-3600,lastAt:now,samples:13,adjustments:0),
                   UsageTaskSummary(id:"demo2",title:"检查图表范围与任务速度",tokens:54000,perMinute:900,firstAt:now-3600,lastAt:now,samples:9,adjustments:0)],
            credit:UsageCreditSummary(decreased:84,increased:0,perHour:84,gaps:0),tokens:178800,tokenPerMinute:2980,
            tokenAdjustments:0,bucketSeconds:300,recordedFrom:now-3600,accountRecordedFrom:now-3600,taskRecordedFrom:now-3600)
    }
    static var providerSnapshot:PulseSnapshot {
        var result=snapshot
        result.quotaAccount=PulseQuotaAccount(maskedEmail:"s***7@example.test",plan:"Plus")
        result.antigravity=AntigravityQuotaSnapshot(at:now,groups:[
            AntigravityQuotaGroup(id:"gemini",name:"Gemini Models",windows:[
                AntigravityQuotaWindow(id:"weekly",remaining:99,reset:now+600000,burnRate:1,
                                       history:[QuotaPoint(at:now-3600,remaining:100),QuotaPoint(at:now,remaining:99)]),
                AntigravityQuotaWindow(id:"5h",remaining:96,reset:now+7800,burnRate:4,
                                       history:[QuotaPoint(at:now-3600,remaining:100),QuotaPoint(at:now-1800,remaining:99),
                                                QuotaPoint(at:now,remaining:96)])
            ]),
            AntigravityQuotaGroup(id:"claude-gpt",name:"Claude and GPT models",windows:[
                AntigravityQuotaWindow(id:"weekly",remaining:84,reset:nil)
            ])
        ],error:nil)
        return result
    }
    static func model()->PulseModel {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("pulse-desktop-preview-"+UUID().uuidString)
        if CommandLine.arguments.contains("--drag-repro") {
            _=try! PulseConfigurationStore(directory:directory).update {
                $0["appearance"]="dark"
                $0["windowSettings"]=["stickySize":"mini","miniDiameter":44,"stickyPinned":true]
            }
        }
        if CommandLine.arguments.contains("--startup-check") {
            _=try! PulseConfigurationStore(directory:directory).saveWindowSettings(["sidebarEnabled":true,"sidebarBadge":"remaining"])
        }
        if CommandLine.arguments.contains("--resize-repro") {
            _=try! PulseConfigurationStore(directory:directory).saveWindowSettings(["sidebarEnabled":true,"sidebarAutoHide":false,"sidebarShowTasks":false])
            FileHandle.standardError.write(Data("PREVIEW_CONFIG \(directory.path)\n".utf8))
        }
        let model=PulseModel(startMonitoring:false,configurationDirectory:directory)
        model.snapshot=snapshot;model.running=true;model.deviceInventory = .empty
        return model
    }
}

@main struct DesktopSurfaceChecks {
    @MainActor static func main() throws {
        if CommandLine.arguments.contains("--startup-check") {
            if #available(macOS 15.0,*) {
                // Give deterministic failures to CI, even when the scene never appears.
                DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
                    FileHandle.standardError.write(Data("FAIL: startup check timed out waiting for a visible sidebar\n".utf8))
                    NSApp.terminate(nil)
                }
                SidebarStartupCheckApp.main()
            }
            else {throw NSError(domain:"StartupCheckRequiresMacOS15",code:1)}
            return
        }
        if CommandLine.arguments.contains("--interactive") {DesktopPreviewApp.main();return}
        if CommandLine.arguments.count == 1 || CommandLine.arguments.contains("--showcase") ||
           CommandLine.arguments.contains("--showcase-check") || CommandLine.arguments.dropFirst().first?.hasPrefix("-psn_") == true {
            WorkbenchShowcase.main()
            return
        }
        _=NSApplication.shared
        if CommandLine.arguments.contains("--replay") {try WorkbenchReplay.run();return}
        if CommandLine.arguments.contains("--benchmark") {try PerformanceChecks.run();return}
        if CommandLine.arguments.contains("--language-check") {
            try LanguageChecks.run(in: URL(fileURLWithPath: CommandLine.arguments[1]))
            return
        }
        if CommandLine.arguments.contains("--display-check") {
            do { try WorkbenchChecks.checkMenuDisplays() }
            catch {
                FileHandle.standardError.write(Data("FAIL: \(error.localizedDescription)\n".utf8))
                exit(1)
            }
            return
        }
        if CommandLine.arguments.contains("--overview-preview") {
            do { try WorkbenchChecks.renderOverview(to: URL(fileURLWithPath: CommandLine.arguments[1])) }
            catch {
                FileHandle.standardError.write(Data("FAIL: \(error.localizedDescription)\n".utf8))
                exit(1)
            }
            return
        }
        if CommandLine.arguments.contains("--direct-preview") {
            try WorkbenchChecks.renderDirect(to: URL(fileURLWithPath: CommandLine.arguments[1]))
            return
        }
        try WorkbenchChecks.checkModel()
        try WorkbenchChecks.checkObserver()
        WorkbenchChecks.checkLighting()
        WorkbenchChecks.checkInteractions()
        if CommandLine.arguments.contains("--interactions-only") { return }
        if CommandLine.arguments.contains("--workbench-only") {
            try WorkbenchChecks.render(to: URL(fileURLWithPath: CommandLine.arguments[1]))
            return
        }
        let model=DesktopFixture.model()
        precondition(!LightPreferences().lowLight.enabled)
        let lowLightSample=LightPreferences(["lowLight":["enabled":true,"scope":"selected","zones":["letters","numbers"],
                                                       "pattern":"horizontal","color":"#FFD0A0","endColor":"#ABCFFF",
                                                       "brightness":0.18]])
        precondition(LightPreferences(lowLightSample.dictionary).lowLight==lowLightSample.lowLight)
        let sticky=NSWindow(contentRect:NSRect(x:100,y:200,width:344,height:344),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        sticky.contentView=NSHostingView(rootView:StickyDashboard(model:model))
        sticky.orderFront(nil)
        func settle(_ time:TimeInterval=0.15) {RunLoop.main.run(until:Date().addingTimeInterval(time))}
        settle()
        // An AppKit popup must respect the SwiftUI width proposal even when a
        // different display has a much longer name than the selected display.
        let selector=NSHostingView(rootView:SidebarDisplayPicker(displays:[
            DesktopDisplay(id:"short",name:"Mi Monitor (1)",frame:.zero),
            DesktopDisplay(id:"long",name:"External Ultrawide Studio Display With A Very Long Name",frame:.zero)
        ],selected:"short",select:{_ in},tracking:{_ in}).frame(width:140,height:24))
        let selectorWindow=NSWindow(contentRect:NSRect(x:100,y:100,width:140,height:24),styleMask:.borderless,backing:.buffered,defer:false)
        selectorWindow.contentView=selector;selectorWindow.orderFront(nil);settle()
        func findPopup(_ view:NSView)->NSPopUpButton? {
            if let popup=view as? NSPopUpButton {return popup}
            for child in view.subviews {if let popup=findPopup(child) {return popup}}
            return nil
        }
        guard let popup=findPopup(selector) else {preconditionFailure("missing display selector")}
        let popupRect=popup.convert(popup.bounds,to:selector)
        precondition(popupRect.minX>=(-0.5) && popupRect.maxX<=selector.bounds.maxX+0.5,"native display selector must stay inside the proposed width: \(popupRect), host \(selector.bounds)")
        selectorWindow.orderOut(nil)
        for size in [StickySize.mini,.strip,.compact,.standard,.mini] {
            model.setStickySize(size);settle()
            let actual=sticky.contentRect(forFrameRect:sticky.frame).size
            if size == .standard {
                precondition(actual.width>=320 && actual.width<=440 && actual.height>=320,"standard preserves its original flexible bounds")
            } else {
                precondition(abs(actual.width-size.contentSize.width)<1 && abs(actual.height-size.contentSize.height)<1,"new small presets must resize the real SwiftUI window: \(actual)")
            }
            if size == .mini {
                precondition(!sticky.styleMask.contains(.titled) && !sticky.isOpaque,"mini must have no title bar or opaque rectangular backing")
                precondition(sticky.frame.size == NSSize(width:96,height:96),"mini outer window must be only the ring size")
            } else {
                precondition(!sticky.styleMask.contains(.titled) && !sticky.isOpaque,"all sticky sizes must remain borderless glass cards")
                func dragHandle(in view:NSView)->NSView? {
                    if view.identifier?.rawValue=="sticky-drag-handle" {return view}
                    for child in view.subviews {if let handle=dragHandle(in:child) {return handle}}
                    return nil
                }
                guard let drag=dragHandle(in:sticky.contentView!) as? StickyDragHandle.DragView else {preconditionFailure("missing card drag surface")}
                precondition(drag.bounds.size==sticky.contentView!.bounds.size,"the whole card interior must be draggable")
                let center=NSPoint(x:drag.bounds.midX,y:drag.bounds.midY)
                precondition(drag.hitTest(drag.convert(center,to:drag.superview)) === drag,"body area must accept a drag")
                precondition(!drag.excludedRect.isEmpty,"controls must have an explicit protected area")
                let control=NSPoint(x:drag.excludedRect.midX,y:drag.excludedRect.midY)
                precondition(drag.hitTest(drag.convert(control,to:drag.superview))==nil,"buttons must receive clicks instead of starting a drag")
                precondition(sticky.styleMask.contains(.resizable)==(size == .standard),"standard resize behavior must remain available")
            }
        }
        for diameter in [40.0,57,80,160] {
            model.setMiniDiameter(diameter);settle()
            precondition(sticky.frame.size==NSSize(width:diameter,height:diameter),"custom diameter must change the whole borderless window")
        }
        model.setMiniDiameter(96);settle()
        func ringInput(in view:NSView)->MiniRingInteractionView? {
            if let input=view as? MiniRingInteractionView {return input}
            for child in view.subviews {if let input=ringInput(in:child) {return input}}
            return nil
        }
        for diameter in [40.0,64,96,160] {
            model.setMiniDiameter(diameter);settle()
            guard let input=ringInput(in:sticky.contentView!) else {preconditionFailure("missing ring input")}
            let root=sticky.contentView!
            precondition(input.bounds.size==NSSize(width:diameter,height:diameter),"the native hit surface must track custom ring sizes")
            let half=diameter/2
            for point in [NSPoint(x:half,y:2),NSPoint(x:2,y:half),NSPoint(x:diameter-2,y:half),NSPoint(x:half,y:diameter-2)] {
                precondition(root.hitTest(point) === input,"custom-size rim must remain draggable")
            }
        }
        model.setMiniDiameter(96);settle()
        for center in RingCenterContent.allCases {
            model.saveDesktopSettings(["ringCenter":center.rawValue,"outerRingColor":"#FF8822","innerRingColor":"#4488FF","glassTransparency":0.95]);settle()
            guard let input=ringInput(in:sticky.contentView!) else {preconditionFailure("missing styled native ring")}
            precondition(input.center==center && input.transparency==0.95,"appearance choices must reach the native mini ring")
            let outer=input.outerTint.usingColorSpace(.sRGB)!,inner=input.innerTint.usingColorSpace(.sRGB)!
            precondition(abs(outer.redComponent-1)<0.01 && abs(inner.blueComponent-1)<0.01,"custom colors must reach native drawing")
        }
        model.saveDesktopSettings(["ringCenter":"credit","outerRingColor":NSNull(),"innerRingColor":NSNull(),"glassTransparency":0.85]);settle()
        do {
            guard let input=ringInput(in:sticky.contentView!) else {preconditionFailure("missing live quota ring")}
            model.running=false;settle()
            precondition(input.remaining==nil && input.creditText=="—" && input.resetCreditText=="—")
            precondition(input.toolTip?.contains("暂停")==true && input.toolTip?.contains("62%")==false,
                         "a paused ring must not advertise the old percentage as current")
            var expired=DesktopFixture.snapshot
            expired.generatedAt-=90
            model.snapshot=expired;model.running=true;settle()
            precondition(input.remaining==nil && input.creditText=="—" && input.resetCreditText=="—")
            precondition((input.accessibilityValue() as? String)?.contains("额度待更新")==true,
                         "the accessible value must agree with the expired ring")
            var emptyBalance=DesktopFixture.snapshot
            emptyBalance.windows=[QuotaWindow(id:"weekly",bucket:"codex",name:"Codex",label:"每周",used:100,remaining:0,
                                              reset:nil,burnRate:nil,hoursLeft:nil,history:[])]
            model.snapshot=emptyBalance;settle()
            precondition(input.remaining==0 && input.toolTip?.contains("剩余 0%")==true && input.resetCreditText=="2",
                         "a real zero is distinct from an unknown value")
            model.snapshot=DesktopFixture.snapshot;settle()
            precondition(input.remaining==62 && input.creditText != "—","the ring must recover after a fresh sample")
            let invalidations = input.ringInvalidations, paints = input.ringPaints
            let previousTint=input.outerTint,previousCenter=input.center
            let previousCredits=input.creditText,previousResets=input.resetCreditText
            input.remaining=62;input.outerTint=previousTint;input.center=previousCenter
            input.creditText=previousCredits;input.resetCreditText=previousResets
            precondition(input.ringInvalidations == invalidations,"a repeated sample must not invalidate the native ring")
            input.remaining=61
            precondition(input.ringInvalidations == invalidations + 1, "a changed sample must invalidate the ink exactly once")
            sticky.displayIfNeeded()
            settle()
            precondition(input.ringPaints > paints, "a changed sample must reach draw(_:) on the actual ring")
            input.remaining=62
        }
        for action in [MiniRingClickAction.compact,.standard] {
            model.setMiniClickAction(action);model.setStickySize(.mini);settle()
            guard let input=ringInput(in:sticky.contentView!) else {preconditionFailure("the ring must expose its native input surface")}
            let root=sticky.contentView!
            precondition(input.bounds.size==root.bounds.size,"the native input surface must cover the whole ring")
            for point in [NSPoint(x:48,y:4),NSPoint(x:4,y:48),NSPoint(x:92,y:48),NSPoint(x:48,y:92)] {
                precondition(root.hitTest(point) === input,"every visible ring edge must target the native drag surface: \(point)")
            }
            let number=sticky.windowNumber
            let ringFrame=sticky.frame
            let savedPreferences=model.desktopPreferences
            let down=NSEvent.mouseEvent(with:.leftMouseDown,location:NSPoint(x:30,y:30),modifierFlags:[],timestamp:0,windowNumber:number,context:nil,eventNumber:0,clickCount:1,pressure:1)!
            let up=NSEvent.mouseEvent(with:.leftMouseUp,location:NSPoint(x:30,y:30),modifierFlags:[],timestamp:0,windowNumber:number,context:nil,eventNumber:1,clickCount:1,pressure:0)!
            input.mouseDown(with:down);input.mouseUp(with:up);settle()
            precondition(model.desktopPreferences.stickySize == .mini && sticky.frame.size==NSSize(width:96,height:96),"temporary expansion must leave the ring and saved mode unchanged")
            precondition(model.stickyExpansion?.panel?.isVisible==true && model.stickyExpansion?.mode==action.target)
            precondition(sticky.hasShadow==false && model.stickyExpansion?.panel?.hasShadow==false)
            if #available(macOS 26.0,*),!NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                let ringGlass=input.subviews.first?.subviews.first as? NSGlassEffectView
                let detailGlass=model.stickyExpansion?.panel?.contentView?.subviews.first as? NSGlassEffectView
                let tint=model.desktopPreferences.glassAppearance.tintStrength
                precondition(ringGlass?.style == .clear && detailGlass?.style == .regular
                             && abs((detailGlass?.tintColor?.alphaComponent ?? -1)-tint)<0.001
                             && ringGlass?.tintColor==detailGlass?.tintColor,"the detail blurs its backdrop while retaining the ring's tint")
            }
            precondition(model.stickyExpansion?.panel?.frame.size==action.target?.contentSize,"the chosen style must size the separate floating panel")
            precondition(model.desktopPreferences==savedPreferences && sticky.frame==ringFrame,"opening details must not persist a mode or move the ring")
            _=input.accessibilityPerformPress();settle()
            precondition(model.stickyExpansion?.panel==nil && sticky.isVisible,"a second ring click must only dismiss details")
            _=input.accessibilityPerformPress();settle()
            input.eventScreenLocation={_ in NSPoint(x:ringFrame.minX+50,y:ringFrame.minY+40)}
            input.mouseDown(with:down)
            input.mouseDragged(with:NSEvent.mouseEvent(with:.leftMouseDragged,location:NSPoint(x:50,y:40),modifierFlags:[],timestamp:0,windowNumber:number,context:nil,eventNumber:2,clickCount:1,pressure:1)!)
            input.mouseUp(with:up);settle()
            precondition(model.stickyExpansion?.panel==nil && model.desktopPreferences.stickySize==savedPreferences.stickySize && model.desktopPreferences.miniDiameter==savedPreferences.miniDiameter && model.desktopPreferences.miniClickAction==savedPreferences.miniClickAction,"dragging must preserve saved mode/size/action while recording its new position")
            sticky.setFrame(ringFrame,display:true)
        }
        model.setMiniClickAction(.none)
        model.setStickySize(.standard);settle()
        sticky.setContentSize(NSSize(width:410,height:470));settle()
        precondition(sticky.contentRect(forFrameRect:sticky.frame).width==410 && sticky.contentRect(forFrameRect:sticky.frame).height>=320,"standard must retain its original adjustable width and content-driven height")
        let selected=model.windows.selected
        model.saveDesktopSettings(["sidebarEnabled":true,"sidebarAutoHide":false])
        settle()
        let sidebar=model.sidebar!
        precondition(sidebar.handlePanel?.isVisible==true)
        precondition(sidebar.handlePanel?.level == .floating && sidebar.handlePanel?.isOpaque==false)
        sidebar.toggleDetails();settle()
        precondition(sidebar.detailPanel?.isVisible==true && sidebar.overviewOpen)
        precondition(sidebar.detailPanel?.hasShadow==false && sidebar.handlePanel?.hasShadow==false,
                     "the window server must not add a black contour around glass")
        precondition(model.windows.selected==selected,"sidebar must not switch dashboard/sticky mode")
        // Route real secondary mouse events at the NSPanel boundary, where
        // SwiftUI controls/material hit testing cannot swallow them.
        let handle=sidebar.handlePanel!,detail=sidebar.detailPanel!
        func mouse(_ type:NSEvent.EventType,_ panel:NSWindow,_ flags:NSEvent.ModifierFlags=[])->NSEvent {
            NSEvent.mouseEvent(with:type,location:NSPoint(x:8,y:8),modifierFlags:flags,timestamp:0,windowNumber:panel.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
        }
        do {
            let original=sidebar.eventScreenLocation
            defer {sidebar.eventScreenLocation=original}
            var lookups=0
            sidebar.eventScreenLocation={_ in lookups+=1;return nil}
            let move=mouse(.mouseMoved,handle)
            for _ in 0..<1000 {
                precondition(!sidebar.handlePointer(move) && !sidebar.handleResizePointer(move))
            }
            precondition(!sidebar.handlePointer(mouse(.leftMouseDragged,handle)) && lookups==0,
                         "pointer movement and stray drags must not resolve global coordinates")
        }
        var presentations=0
        for panel in [handle,detail] {
            let nativePresenter=panel.presentContextMenu
            panel.presentContextMenu={menu,_,_ in
                presentations+=1
                precondition(menu.items.contains{$0.identifier?.rawValue=="sidebar.settings"},"both panels need the same settings menu")
                precondition(!menu.items.contains{$0.identifier?.rawValue=="sidebar.size"},"avoid a duplicate settings entry")
                precondition(menu.items.first{$0.identifier?.rawValue=="sidebar.center"}?.title.contains("便签")==true,
                             "the menu must identify which ring changes")
                NotificationCenter.default.post(name:NSWindow.didResignKeyNotification,object:detail)
                precondition(sidebar.overviewOpen && detail.isVisible,"opening a context menu must not dismiss the details")
            }
            panel.sendEvent(mouse(.rightMouseDown,panel))
            panel.sendEvent(mouse(.leftMouseDown,panel,.control))
            precondition(panel.contextMenu(for:mouse(.leftMouseDown,panel))==nil,"ordinary click must keep its current behavior")
            panel.presentContextMenu=nativePresenter
        }
        precondition(presentations==4,"secondary clicks and Control-clicks must both reach the native presenter")
        let choices=sidebar.makeContextMenu().items.first{$0.identifier?.rawValue=="sidebar.center"}!.submenu!
        let percentage=choices.items.first{$0.identifier?.rawValue=="sidebar.center.percentage"}!
        precondition(NSApp.sendAction(percentage.action!,to:percentage.target,from:percentage))
        settle()
        precondition(model.desktopPreferences.ringCenter == .percentage,"context-menu choice must save the actual preference")
        model.saveDesktopSettings(["ringCenter":"credit","sidebarAutoHide":true]);settle()
        sidebar.dismiss();sidebar.hover(false,surface:.handle)
        let nativePresenter=handle.presentContextMenu
        handle.presentContextMenu={_,_,_ in
            settle(1.4)
            precondition(sidebar.railOpen,"auto-hide must remain suspended during menu tracking")
        }
        handle.sendEvent(mouse(.rightMouseDown,handle))
        handle.presentContextMenu=nativePresenter
        model.saveDesktopSettings(["sidebarAutoHide":false]);settle()
        sidebar.toggleDetails();settle()
        precondition(sidebar.detailPanel!.styleMask.contains(.resizable),"expanded sidebar must support native resizing")
        sidebar.detailPanel!.setContentSize(NSSize(width:520,height:460))
        NotificationCenter.default.post(name:NSWindow.didEndLiveResizeNotification,object:sidebar.detailPanel!)
        settle()
        precondition(model.desktopPreferences.sidebarDetailWidth==520 && model.desktopPreferences.sidebarDetailHeight==460,"user-resized width and height must persist")
        sidebar.dismiss();sidebar.toggleDetails();settle()
        precondition(sidebar.detailPanel!.frame.size==NSSize(width:520,height:460),"reopening must restore both dimensions")
        let resizeFrame=detail.frame
        let screenLocation=sidebar.eventScreenLocation
        // Feed window events at an inside edge; the captured screen point must
        // work even when live cursor polling is unavailable or has advanced.
        let resizeDown=NSEvent.mouseEvent(with:.leftMouseDown,location:NSPoint(x:4,y:4),modifierFlags:[],timestamp:0,windowNumber:detail.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
        precondition(sidebar.handleResizePointer(resizeDown))
        sidebar.eventScreenLocation={_ in NSPoint(x:resizeFrame.minX+54,y:resizeFrame.minY+44)}
        precondition(sidebar.handleResizePointer(mouse(.leftMouseDragged,detail)))
        sidebar.hover(false,surface:.detail)
        precondition(detail.frame.size==NSSize(width:470,height:420),"corner drag must independently resize width and height without hover repositioning")
        precondition(detail.frame.maxX==resizeFrame.maxX && detail.frame.maxY==resizeFrame.maxY,"resize must preserve the opposite corner")
        precondition(sidebar.handleResizePointer(mouse(.leftMouseUp,detail)));settle()
        sidebar.eventScreenLocation=screenLocation
        precondition(model.desktopPreferences.sidebarDetailWidth==470 && model.desktopPreferences.sidebarDetailHeight==420,"direct edge resize must persist both dimensions")
        model.saveDesktopSettings(["sidebarDetailWidth":NSNull(),"sidebarDetailHeight":NSNull()]);settle()
        precondition(sidebar.detailPanel!.frame.width==376,"adaptive sizing must be recoverable")
        let fullHeight=sidebar.detailPanel!.frame.height
        model.saveDesktopSettings(["sidebarBadge":"remaining","sidebarShowQuota":false,"sidebarTaskLimit":1]);settle()
        precondition(sidebar.detailPanel!.frame.height<fullHeight,"one-task-only content must shrink the real panel")
        precondition(!model.desktopPreferences.sidebarContent.shows(.quota),"quota can be omitted from the overview")
        model.saveDesktopSettings(["sidebarShowTasks":false]);settle()
        precondition(sidebar.detailPanel!.isVisible && sidebar.detailPanel!.frame.height>=200,"empty selection must keep a reachable settings action")
        model.saveDesktopSettings(["sidebarShowQuota":true,"sidebarShowTasks":true,"sidebarTaskLimit":3]);settle()
        sidebar.dismiss();settle()
        precondition(sidebar.detailPanel?.isVisible==false && sidebar.handlePanel?.isVisible==true)
        model.saveDesktopSettings(["sidebarAutoHide":true]);sidebar.hover(false,surface:.handle);settle(1.4)
        precondition(!sidebar.railOpen && sidebar.handlePanel!.frame.width==12)
        sidebar.hover(true,surface:.handle)
        precondition(sidebar.railOpen && sidebar.handlePanel!.frame.width==SidebarGeometry.railWidth,
                     "hover opens the three-row rail immediately, without the circle")
        settle()
        sidebar.toggleDetails();sidebar.hover(false,surface:.handle);settle(1.4)
        precondition(sidebar.overviewOpen && sidebar.railOpen)
        model.saveDesktopSettings(["sidebarSide":"left"]);settle()
        precondition(sidebar.handlePanel!.frame.minX < sidebar.detailPanel!.frame.minX)
        sidebar.drag(by:-100,ended:true);settle()
        precondition(model.desktopPreferences.sidebarPosition>0.5,"dragging up must persist a higher anchor")
        // Multi-display selector and native free drag must use actual screen coordinates.
        let display=sidebar.displays.last!
        sidebar.selectDisplay(display.id);settle()
        precondition(model.desktopPreferences.sidebarScreenID==display.id && display.frame.contains(sidebar.handlePanel!.frame))
        precondition(sidebar.makeContextMenu().items.first{$0.identifier?.rawValue=="sidebar.displays"}!.submenu!.items.count==sidebar.displays.count+1)
        let rows=SidebarQuotaReadout.quick(snapshot:DesktopFixture.providerSnapshot,running:true,antigravity:true)
        precondition(rows.map(\.id)==["codex","gemini","claude-gpt"] && rows[1].fiveHour?.remaining==96 && rows[2].fiveHour==nil)
        precondition(rows.map(\.centerNumber)==["62","99","84"])
        precondition(rows[0].summary(showReset:false).contains("百分之76"))
        precondition(!rows[0].summary(showReset:false).contains("%"))
        precondition(SidebarQuotaReadout.quick(snapshot:DesktopFixture.providerSnapshot,running:false,antigravity:true).allSatisfy{$0.weekly==nil && $0.fiveHour==nil})
        precondition(SidebarQuotaReadout.quick(snapshot:DesktopFixture.providerSnapshot,running:true,antigravity:false).count==1)
        model.saveDesktopSettings(["sidebarFollowPrimary":true,SidebarLayout.clickPreferenceKey:"vertical","antigravityEnabled":true]);settle()
        precondition(sidebar.selectedDisplayID==String(CGMainDisplayID()))
        precondition(sidebar.detailPanel?.frame.size==SidebarLayout.vertical.quotaSize(count:3))
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            precondition(sidebar.detailPanel?.hasShadow==false,"glass dials should sit directly over the desktop")
        }
        model.saveDesktopSettings([SidebarLayout.clickPreferenceKey:"horizontal"]);settle()
        precondition(sidebar.detailPanel?.frame.width==339)
        model.saveDesktopSettings([SidebarLayout.clickPreferenceKey:"bars"]);settle()
        precondition(sidebar.detailPanel?.frame.width==286)
        sidebar.selectDisplay(display.id)
        model.saveDesktopSettings([SidebarLayout.clickPreferenceKey:"detail","antigravityEnabled":false]);settle()
        precondition(!model.desktopPreferences.sidebarFollowPrimary && sidebar.detailPanel?.frame.width==376)
        model.saveDesktopSettings(["sidebarAutoHide":true]);settle()
        sidebar.dismiss();sidebar.hover(false,surface:.handle);settle(0.36)
        model.snapshot=DesktopFixture.providerSnapshot
        model.saveDesktopSettings(["antigravityEnabled":true]);settle()
        let compactEntryFrame=sidebar.handlePanel!.frame
        sidebar.hover(true,surface:.handle);settle(0.34)
        precondition(sidebar.railOpen && sidebar.handlePanel!.frame.contains(compactEntryFrame),
                     "rollover should expand the narrow entry without moving it away from the pointer")
        let railFrame=sidebar.handlePanel!.frame
        let visible=sidebar.displays.first{$0.id==sidebar.selectedDisplayID}!.frame
        precondition(railFrame.minX==visible.minX,"the left rail must be flush with the selected screen")
        precondition(sidebar.detailPanel?.isVisible==false,"hover leaves the click overview closed")
        model.saveDesktopSettings(["sidebarShowTasks":false]);settle()
        sidebar.hoverProvider(.codex,inside:true);settle(0.30)
        precondition(sidebar.hoverSource == .codex && sidebar.hoverDetailPanel?.isVisible==true)
        precondition(sidebar.hoverDetailPanel?.hasShadow==false)
        precondition(sidebar.hoverDetailPanel?.canBecomeKey==false,"provider hover never steals keyboard focus")
        let measured=sidebar.measuredPreviewHeight
        let available=sidebar.displays.first{$0.id==sidebar.selectedDisplayID}!.frame.height-16
        precondition(measured != nil && sidebar.hoverDetailPanel!.frame.height==min(available,max(126,measured!)),
                     "Codex details and Token tiles must fit their measured height, up to the visible screen")
        model.saveDesktopSettings(["sidebarShowTasks":true]);settle()
        sidebar.hoverProvider(.codex,inside:false)
        sidebar.hoverProvider(.gemini,inside:true);settle(0.30)
        precondition(sidebar.hoverSource == .gemini && sidebar.hoverDetailPanel?.isVisible==true)
        precondition(!sidebar.hoverDetailPanel!.frame.intersects(sidebar.handlePanel!.frame))
        let hoverFrame=sidebar.hoverDetailPanel!.frame
        precondition(hoverFrame.minX==railFrame.maxX,"the preview touches the source rail")
        let geminiY=SidebarGeometry.hoverRowCenter(in:railFrame,index:1,count:3)
        precondition(abs(hoverFrame.maxY-sidebar.hoverTipOffset-geminiY)<1,"the arrow addresses the source row")
        let railPath=SidebarRailOutline(side:.right).path(in:CGRect(x:0,y:0,width:86,height:320))
        precondition(railPath.contains(CGPoint(x:85,y:10)) && !railPath.contains(CGPoint(x:1,y:10)))
        let calloutPath=SidebarCalloutOutline(side:.right,tipOffset:80).path(in:CGRect(x:0,y:0,width:368,height:170))
        precondition(calloutPath.contains(CGPoint(x:367,y:80)) && !calloutPath.contains(CGPoint(x:367,y:52)))
        sidebar.hoverProvider(.gemini,inside:false)
        sidebar.hover(false,surface:.handle)
        sidebar.hover(true,surface:.preview);settle(0.34)
        precondition(sidebar.railOpen && sidebar.hoverSource == .gemini,"crossing to the preview should keep the source visible")
        sidebar.hover(false,surface:.preview);settle(0.34)
        precondition(!sidebar.railOpen && sidebar.hoverSource==nil && sidebar.hoverDetailPanel?.isVisible==false)
        sidebar.hover(true,surface:.handle);settle(0.34)
        sidebar.hoverProvider(.claudeGPT,inside:true);settle()
        precondition(sidebar.hoverSource == .claudeGPT)
        sidebar.handlePanel!.sendEvent(mouse(.leftMouseDown,sidebar.handlePanel!))
        sidebar.handlePanel!.sendEvent(mouse(.leftMouseUp,sidebar.handlePanel!));settle()
        precondition(sidebar.overviewOpen && sidebar.railOpen && sidebar.hoverDetailPanel?.isVisible==false,
                     "clicking the rail should close the preview and open the overview")
        sidebar.dismiss();sidebar.hover(false,surface:.handle);settle(0.36)
        model.saveDesktopSettings(["antigravityEnabled":false]);settle()
        model.setStickySize(.compact);settle()
        var pointer=NSPoint.zero
        sidebar.eventScreenLocation={_ in pointer}
        func dragHandle(to destination:NSPoint,fromRail:Bool=false) {
            let panel=sidebar.handlePanel!,frame=sidebar.handlePanel!.frame
            pointer=NSPoint(x:frame.midX,y:frame.midY)
            let start=pointer
            panel.sendEvent(mouse(.leftMouseDown,panel))
            pointer=destination
            panel.sendEvent(mouse(.leftMouseDragged,panel))
            if fromRail {
                precondition(!sidebar.railOpen && abs(panel.frame.midX-pointer.x)<1,"the rail must collapse to a draggable handle under the mouse")
            } else {
                precondition(abs(panel.frame.minX-(frame.minX+pointer.x-start.x))<1,"horizontal drag must move the native panel freely")
            }
            panel.sendEvent(mouse(.leftMouseUp,panel));settle()
        }
        dragHandle(to:NSPoint(x:display.frame.minX+8,y:display.frame.midY))
        precondition(model.desktopPreferences.sidebarSide == .left && model.desktopPreferences.sidebarScreenID==display.id)
        let interior=NSPoint(x:display.frame.midX,y:display.frame.midY)
        sidebar.hover(true,surface:.handle);settle(0.34)
        precondition(sidebar.railOpen)
        dragHandle(to:interior,fromRail:true)
        precondition(!model.desktopPreferences.sidebarEnabled && sidebar.handlePanel==nil && sticky.isVisible,"interior drop must leave only the sticky surface")
        precondition(model.desktopPreferences.stickySize == .mini &&
                     hypot(sticky.frame.midX-interior.x,sticky.frame.midY-interior.y)<2,
                     "detach opens the mini ring at the drop position: frame \(sticky.frame), drop \(interior)")
        model.setStickySize(.compact);settle()
        func findCardDrag(_ view:NSView)->StickyDragHandle.DragView? {
            if let drag=view as? StickyDragHandle.DragView {return drag}
            for child in view.subviews {if let drag=findCardDrag(child) {return drag}}
            return nil
        }
        guard let bodyDrag=findCardDrag(sticky.contentView!) else {preconditionFailure("missing native card drag surface")}
        sticky.setFrameOrigin(NSPoint(x:display.frame.maxX-sticky.frame.width-4,y:display.frame.midY));settle()
        precondition(!model.desktopPreferences.sidebarEnabled,"programmatic placement must not dock")
        sticky.setFrameOrigin(NSPoint(x:interior.x-sticky.frame.width/2,y:interior.y-sticky.frame.height/2));settle()
        bodyDrag.eventScreenLocation={_ in pointer}
        bodyDrag.mouseDown(with:mouse(.leftMouseDown,sticky))
        pointer=NSPoint(x:display.frame.maxX-sticky.frame.width+20,y:display.frame.midY)
        bodyDrag.mouseDragged(with:mouse(.leftMouseDragged,sticky))
        bodyDrag.mouseUp(with:mouse(.leftMouseUp,sticky));settle()
        precondition(model.desktopPreferences.sidebarEnabled && sidebar.handlePanel?.isVisible==true && !sticky.isVisible,"native compact drag release must convert back to sidebar")
        precondition(model.desktopPreferences.sidebarSide == .right)
        model.setStickySize(.mini);settle();sidebar.finishDrag(at:interior);settle()
        guard let ring=ringInput(in:sticky.contentView!) else {preconditionFailure("missing mini after detach")}
        ring.eventScreenLocation={_ in pointer}
        ring.mouseDown(with:mouse(.leftMouseDown,sticky))
        pointer=NSPoint(x:display.frame.minX+8,y:display.frame.midY)
        ring.mouseDragged(with:mouse(.leftMouseDragged,sticky))
        ring.mouseUp(with:mouse(.leftMouseUp,sticky));settle()
        precondition(model.desktopPreferences.sidebarEnabled && !sticky.isVisible && model.desktopPreferences.sidebarSide == .left,"mini drag release must also dock")
        sidebar.place(.leftTop,on:display.id);settle()
        precondition(model.desktopPreferences.positionPreset == .leftTop && model.desktopPreferences.sidebarSide == .left)
        sidebar.placeCustomSticky(on:display.id,x:0.4,y:0.6);settle()
        precondition(!model.desktopPreferences.sidebarEnabled && sticky.isVisible && model.desktopPreferences.positionPreset == .custom)
        precondition(abs(model.desktopPreferences.stickyPositionX-0.4)<0.001 && abs(model.desktopPreferences.stickyPositionY-0.6)<0.001)
        for preset in [GlassPreset.crystal,.soft,.contrast,.mintRing] {
            model.saveDesktopSettings(preset.configuration);settle()
            guard let ring=ringInput(in:sticky.contentView!) else {preconditionFailure("missing ring in preset test")}
            precondition(ring.material==model.desktopPreferences.glassMaterial && ring.transparency==model.desktopPreferences.glassTransparency,"native mini must receive both material and opacity presets")
            if preset == .mintRing {
                precondition(ring.style == .glass && ring.center == .percentage && !ring.warnsInRed,
                             "the mint preset must reach the existing native ring")
            }
        }
        model.saveDesktopSettings(["sidebarEnabled":false]);settle()
        precondition(sidebar.handlePanel==nil && sidebar.detailPanel==nil && !sidebar.overviewOpen)
        sticky.orderOut(nil)
        try checkStickyPersistence(on:display)
        let startupReminders=TaskNotificationController(enabled:true,openTask:{_ in})
        startupReminders.configure(NotificationPreferences(["systemEnabled":false]))
        var waiting=DesktopFixture.snapshot
        let waitingTask=PulseTask(id:"12345678-1234-1234-1234-123456789005",title:"启动提醒检查",status:"waiting_input",at:DesktopFixture.now,isRunning:true)
        waiting.tasks=[waitingTask]
        waiting.events=[PulseEvent(kind:"waiting_input",at:DesktopFixture.now,message:waitingTask.title,id:"startup-one",taskId:waitingTask.id)]
        let countBefore=NSApp.windows.compactMap{$0 as? TaskAlertPanel}.filter(\.isVisible).count
        startupReminders.consume(waiting,running:true)
        precondition(NSApp.windows.compactMap{$0 as? TaskAlertPanel}.filter(\.isVisible).count==countBefore,"startup cards must wait for the SwiftUI graph update to finish")
        var answered=waiting;answered.tasks=[];answered.events=[]
        startupReminders.consume(answered,running:true);settle(0.3)
        precondition(NSApp.windows.compactMap{$0 as? TaskAlertPanel}.filter(\.isVisible).count==countBefore,"a request resolved before presentation must not show a stale card")
        waiting.events=[PulseEvent(kind:"waiting_input",at:DesktopFixture.now,message:waitingTask.title,id:"startup-two",taskId:waitingTask.id)]
        startupReminders.consume(waiting,running:true);settle(0.3)
        precondition(NSApp.windows.compactMap{$0 as? TaskAlertPanel}.filter(\.isVisible).count==countBefore+1,"an unresolved startup request must show a card")
        startupReminders.dismissAll()
        if let reminders=model.reminders {
            for index in 0..<4 {
                reminders.present(TaskAlert(id:"preview-\(index)",taskID:"preview-\(index)",kind:index==0 ? "completed":index==1 ? "waiting_approval":"waiting_input",at:DesktopFixture.now,title:"测试任务 \(index)"))
            }
            settle(0.3)
            let panels=NSApp.windows.compactMap{$0 as? TaskAlertPanel}.filter(\.isVisible)
            precondition(panels.count==3,"reminder cards must cap the visible stack")
            precondition(panels.allSatisfy{!$0.canBecomeKey && !$0.canBecomeMain},"reminders must preserve the user's keyboard focus")
            reminders.dismissAll()
            precondition(panels.allSatisfy{!$0.isVisible},"dismissal must close every reminder panel")
        }
        let destination=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:destination,withIntermediateDirectories:true)
        if AmbientCatalog.shared.keys.count>0 && AmbientPreviewRenderer().available {
            let lightModel=DesktopFixture.model()
            lightModel.preferences=lowLightSample
            let lightPanel=VStack(alignment:.leading,spacing:16) {
                Text("灯效工作室").font(.title2.weight(.semibold))
                AmbientDesignPreview(model:lightModel,previewWidth:526)
                Divider()
                AmbientLowLightSettings(model:lightModel)
            }
            .padding(20).frame(width:566).background(PulseWindowBackground())
            try render(lightPanel,scheme:.dark,to:destination.appendingPathComponent("keyboard-low-light.png"))
        }
        for height in [CGFloat(320),StickySize.standard.contentSize.height] {
            let path=FileManager.default.temporaryDirectory.appendingPathComponent("sticky-footer-"+UUID().uuidString+".png")
            defer {try? FileManager.default.removeItem(at:path)}
            let card=StickyCardContent(snapshot:DesktopFixture.snapshot,size:.standard,drawsSurface:false)
                .frame(width:344,height:height).background(.black)
            let bitmap=try render(card,scheme:.dark,to:path)
            let scale=CGFloat(bitmap.pixelsHigh)/height
            let lastTextRow=(0..<bitmap.pixelsHigh).reversed().first { y in
                stride(from:0,to:bitmap.pixelsWide,by:2).contains { x in
                    guard let pixel=bitmap.colorAt(x:x,y:y)?.usingColorSpace(.deviceRGB) else{return false}
                    return max(pixel.redComponent,pixel.greenComponent,pixel.blueComponent)>0.5
                }
            }
            let gap=lastTextRow.map{CGFloat(bitmap.pixelsHigh-1-$0)/scale} ?? height
            precondition(gap>=20 && gap<38,"footer must remain visible and clear of the bottom edge at height \(height); got \(gap) pt")
        }
        for scheme in [ColorScheme.light,.dark] {
            let name=scheme == .dark ? "dark":"light"
            for kind in ["completed","waiting_approval","waiting_input"] {
                let alert=TaskAlert(id:kind,taskID:"preview",kind:kind,at:DesktopFixture.now,title:kind=="completed" ? "界面与快捷操作验证完成":"检查新版侧边栏与任务提醒，需要你的处理")
                try render(TaskAlertCard(alert:alert,open:{},dismiss:{}),scheme:scheme,to:destination.appendingPathComponent("reminder-\(kind)-\(name).png"))
            }
            try render(UsageTimelineView(snapshot:DesktopFixture.snapshot,fixture:DesktopFixture.usageHistory).frame(width:760).background(scheme == .dark ? Color.black:Color.white),scheme:scheme,to:destination.appendingPathComponent("usage-timeline-\(name).png"))
            for metric in [UsageTimelineMetric.tokens,.tokenRate,.quota] {
                try render(UsageTimelineView(snapshot:DesktopFixture.snapshot,fixture:DesktopFixture.usageHistory,metric:metric).frame(width:760).background(scheme == .dark ? Color.black:Color.white),scheme:scheme,to:destination.appendingPathComponent("usage-timeline-\(metric.rawValue)-\(name).png"))
            }
            try render(UsageTimelineView(snapshot:.empty).frame(width:660).background(scheme == .dark ? Color.black:Color.white),scheme:scheme,to:destination.appendingPathComponent("usage-timeline-empty-\(name).png"))
            try render(AccountUsageHistory(snapshot:DesktopFixture.snapshot).frame(width:680),scheme:scheme,to:destination.appendingPathComponent("daily-usage-\(name).png"))
            for center in RingCenterContent.allCases {
                try render(QuotaRing(remaining:62,stale:false,size:96,credits:PulseCredits(balance:128.5,unlimited:false),resetCredits:2).environment(\.ringCenterContent,center),scheme:scheme,to:destination.appendingPathComponent("ring-center-\(center.rawValue)-\(name).png"))
            }
            for size in StickySize.allCases {
                try render(StickyCardContent(snapshot:DesktopFixture.snapshot,size:size,controls:AnyView(HStack(spacing:7){Image(systemName:"rectangle.compress.vertical");Image(systemName:"pin.fill");Image(systemName:"arrow.up.left.and.arrow.down.right")}.font(.system(size:10)))).frame(width:size.contentSize.width,height:size.contentSize.height),scheme:scheme,to:destination.appendingPathComponent("sticky-\(size.rawValue)-\(name).png"))
            }
            let content=SidebarContent()
            let providerRows=SidebarQuotaReadout.quick(snapshot:DesktopFixture.providerSnapshot,running:true,antigravity:true)
            for layout in [SidebarLayout.vertical,.horizontal,.bars] {
                let size=layout.quotaSize(count:providerRows.count)
                let panel=SidebarQuotaPanel(rows:providerRows,layout:layout,showReset:true)
                    .frame(width:size.width,height:size.height)
                let url=destination.appendingPathComponent("sidebar-\(layout.rawValue)-\(name).png")
                if layout.showsDials {
                    try render(panel.desktopAppearance(DesktopPreferences(GlassPreset.soft.configuration))
                        .padding(16).background {dialPreviewBackdrop(scheme:scheme)},scheme:scheme,to:url)
                } else {
                    try render(panel,scheme:scheme,to:url,nativeGlassRadius:18)
                }
            }
            try render(SidebarDetailContent(snapshot:DesktopFixture.providerSnapshot,style:.glass,content:content,antigravityEnabled:true,drawsSurface:false)
                .frame(width:376,height:content.preferredHeight(quotaCount:2,taskCount:3,antigravityGroups:2)),scheme:scheme,
                to:destination.appendingPathComponent("sidebar-\(name).png"),nativeGlassRadius:22)
            let appearance=DesktopPreferences(GlassPreset.soft.configuration)
            let overviewHeight=content.preferredHeight(quotaCount:2,taskCount:3,antigravityGroups:2)
            let overview=SidebarDetailContent(snapshot:DesktopFixture.providerSnapshot,content:content,antigravityEnabled:true)
                .frame(width:376,height:overviewHeight).desktopAppearance(appearance).padding(16)
                .background {dialPreviewBackdrop(scheme:scheme)}
            try render(overview,scheme:scheme,to:destination.appendingPathComponent("sidebar-overview-\(name).png"))
            let railHeight=SidebarGeometry.railHeight(count:3)
            for source in [SidebarQuotaSource.codex,.gemini,.claudeGPT] {
                let height=SidebarGeometry.hoverPreviewSize(source:source,showsTasks:true).height
                let railFrame=CGRect(x:0,y:0,width:SidebarGeometry.railWidth,height:railHeight)
                let index=SidebarQuotaSource.allCases.firstIndex(of:source)!
                let sourceCenter=SidebarGeometry.hoverRowCenter(in:railFrame,index:index,count:3)
                let top=railHeight-sourceCenter
                let tip=min(height-40,max(40,height/2))
                let heightTotal=max(railHeight,top-tip+height)
                let preview=HStack(alignment:.top,spacing:0) {
                    SidebarProviderPreview(source:source,snapshot:DesktopFixture.providerSnapshot,running:true,preferences:appearance)
                        .frame(width:356,height:height)
                        .padding(.trailing,SidebarGeometry.calloutDepth)
                        .modifier(SidebarDockGlass(outline:SidebarCalloutOutline(side:.right,tipOffset:tip)))
                        .padding(.top,max(0,top-tip))
                    SidebarUsageRail(snapshot:DesktopFixture.providerSnapshot,running:true,antigravity:true,selected:source)
                        .frame(width:SidebarGeometry.railWidth,height:railHeight)
                        .modifier(SidebarDockGlass(outline:SidebarRailOutline(side:.right)))
                        .padding(.top,max(0,tip-top))
                }.frame(height:max(height,heightTotal+max(0,tip-top)),alignment:.top)
                    .desktopAppearance(appearance).padding(.leading,14).padding(.vertical,12)
                    .background {dialPreviewBackdrop(scheme:scheme)}
                try render(preview,scheme:scheme,to:destination.appendingPathComponent("sidebar-hover-\(source.id)-\(name).png"))
            }
            let detached=MiniRingInteraction(summary:"剩余 20",remaining:20,credits:DesktopFixture.snapshot.credits,center:.percentage,makeMenu:{NSMenu()})
                .frame(width:51,height:51).desktopAppearance(appearance)
                .padding(26).background {dialPreviewBackdrop(scheme:scheme)}
            try render(detached,scheme:scheme,to:destination.appendingPathComponent("sidebar-detached-ring-\(name).png"))
            let taskOnly=SidebarContent(["sidebarShowQuota":false,"sidebarTaskLimit":1])
            try render(SidebarDetailContent(snapshot:DesktopFixture.snapshot,style:.solid,content:taskOnly).frame(width:376,height:taskOnly.preferredHeight(quotaCount:2,taskCount:3)),scheme:scheme,to:destination.appendingPathComponent("sidebar-task-only-\(name).png"))
            try render(SidebarHandle(snapshot:DesktopFixture.snapshot,action:{}).frame(width:12,height:48).modifier(SidebarDockGlass(outline:SidebarRailOutline(side:.right,expanded:false))),scheme:scheme,to:destination.appendingPathComponent("sidebar-number-\(name).png"))
            try render(StickyCardContent(snapshot:.empty,size:.mini,running:false),scheme:scheme,to:destination.appendingPathComponent("empty-mini-\(name).png"))
            for diameter in [40.0,64] {
                try render(StickyCardContent(snapshot:DesktopFixture.snapshot,size:.mini,miniDiameter:diameter),scheme:scheme,to:destination.appendingPathComponent("ring-\(Int(diameter))-\(name).png"))
            }
        }
        print("PASS: real hosted sticky resizing, independent native panels, timed auto-hide/reveal, held-open state, drag persistence, cleanup; synthetic light/dark previews rendered")
    }
    @MainActor private static func checkStickyPersistence(on display:DesktopDisplay) throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("pulse-sticky-test-"+UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:directory)}
        let store=PulseConfigurationStore(directory:directory)
        let model=PulseModel(startMonitoring:false,configurationDirectory:directory)
        model.setStickySize(.mini)
        let window=NSWindow(contentRect:NSRect(x:display.frame.minX+4,y:display.frame.midY,width:96,height:96),
                            styleMask:.borderless,backing:.buffered,defer:false)
        defer {window.orderOut(nil)}
        model.windows.register(.sticky,window:window)
        _=model.windows.presentExisting(.sticky)
        let menuView=StickyDashboard(model:model).miniMenu().items.compactMap{$0.view as? MiniRingSizeMenuView}.first!
        let slider=menuView.subviews.compactMap{$0 as? NSSlider}.first!
        window.contentView=menuView
        let initial=try Data(contentsOf:store.file)
        for diameter in 97...132 {
            slider.doubleValue=Double(diameter)
            precondition(NSApp.sendAction(slider.action!,to:slider.target,from:slider))
            precondition(model.desktopPreferences.miniDiameter==Double(diameter),"preview the diameter immediately")
        }
        let during=try Data(contentsOf:store.file)
        precondition(initial==during,"continuous slider events must not persist every intermediate diameter")
        window.contentView=nil
        let saved=try store.read()["windowSettings"] as? [String:Any]
        precondition(saved?["miniDiameter"] as? Double==132,"dismissing the menu flushes the last slider value")

        // Simulate a newer app taking ownership between drag start and drop.
        let incompatible=Data(#"{"schemaVersion":999}"#.utf8)
        try incompatible.write(to:store.file,options:.atomic)
        guard let sidebar=model.sidebar else {preconditionFailure("missing sidebar controller")}
        let frame=window.frame
        precondition(DesktopDocking.target(for:frame,displays:[display]) != nil)
        precondition(!sidebar.dockSticky(window) && window.isVisible && model.configurationNotice != nil,
                     "failed drag docking must retain a visible sticky and report the save failure")
        sidebar.place(.leftTop,on:display.id)
        precondition(window.isVisible && !model.desktopPreferences.sidebarEnabled,
                     "failed preset docking must also keep the original sticky")
        sidebar.placeCustomSticky(on:display.id,x:0.5,y:0.5)
        let after=try Data(contentsOf:store.file)
        precondition(after==incompatible && window.frame==frame && sidebar.handlePanel==nil,
                     "failed placement must not overwrite the file or move the existing sticky")
    }
    private static func dialPreviewBackdrop(scheme:ColorScheme)->some View {
        let dark=scheme == .dark
        return ZStack {
            LinearGradient(colors:dark ? [Color(red:0.02,green:0.05,blue:0.13),Color(red:0.05,green:0.31,blue:0.34)] :
                            [Color(red:0.83,green:0.91,blue:0.98),Color(red:0.52,green:0.77,blue:0.78)],
                           startPoint:.topLeading,endPoint:.bottomTrailing)
            RadialGradient(colors:[.teal.opacity(dark ? 0.52 : 0.32), .clear],
                           center:UnitPoint(x:0.85,y:0.67),startRadius:9,endRadius:126)
        }.clipped()
    }
    @discardableResult @MainActor static func render<V:View>(_ view:V,scheme:ColorScheme,to url:URL,nativeGlassRadius:CGFloat?=nil) throws -> NSBitmapImageRep {
        let hosted=NSHostingView(rootView:view.environment(\.colorScheme,scheme).environment(\.locale,PulseL10n.locale))
        let window=NSWindow(contentRect:NSRect(origin:.zero,size:hosted.fittingSize),styleMask:.borderless,backing:.buffered,defer:false)
        window.appearance=NSAppearance(named:scheme == .dark ? .darkAqua:.aqua)
        if let radius=nativeGlassRadius {
            window.isOpaque=false;window.backgroundColor = .clear
            window.hasShadow=false
            let chrome=DesktopGlassView(content:hosted)
            window.contentView=chrome
            chrome.configure(DesktopPreferences(GlassPreset.soft.configuration).glassAppearance,radius:radius)
            if #available(macOS 26.0,*),!NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                precondition((chrome.subviews.first as? NSGlassEffectView)?.contentView===hosted)
            }
        } else {
            window.contentView=hosted
        }
        window.orderFront(nil)
        RunLoop.main.run(until:Date().addingTimeInterval(0.1))
        if CommandLine.arguments.contains("--composited") {
            // cacheDisplay omits WindowServer-composited Liquid Glass layers.
            // Restrict capture to this synthetic preview's own window ID.
            guard window.windowNumber > 0, window.isVisible else { throw NSError(domain: "PreviewWindow", code: 1) }
            window.displayIfNeeded()
            CATransaction.flush()
            RunLoop.main.run(until: Date().addingTimeInterval(0.18))
            let capture = Process()
            capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), url.path]
            try capture.run()
            capture.waitUntilExit()
            window.orderOut(nil)
            guard capture.terminationStatus == 0, let data = try? Data(contentsOf: url),
                  let bitmap = NSBitmapImageRep(data: data) else { throw NSError(domain: "PreviewWindow", code: 2) }
            return bitmap
        }
        let rendered=window.contentView!
        rendered.layoutSubtreeIfNeeded()
        guard let bitmap=rendered.bitmapImageRepForCachingDisplay(in:rendered.bounds) else {throw NSError(domain:"DesktopPreview",code:1)}
        rendered.cacheDisplay(in:rendered.bounds,to:bitmap)
        guard let data=bitmap.representation(using:.png,properties:[:]) else {throw NSError(domain:"DesktopPreview",code:2)}
        try data.write(to:url)
        window.orderOut(nil)
        return bitmap
    }
}

@available(macOS 15.0,*) private struct SidebarStartupCheckApp:App {
    @StateObject private var model=DesktopFixture.model()
    @StateObject private var initialWindow = InitialWindowGate()
    @Environment(\.scenePhase) private var phase
    @Environment(\.openWindow) private var openWindow
    var body:some Scene {
        startupWindow.defaultLaunchBehavior(.presented)
            .onChange(of: phase, initial: true) { _, _ in
                initialWindow.schedule { openWindow(id: "sidebar-startup-check") }
            }
    }
    private var startupWindow:some Scene {
        // A distinct scene avoids restoring a hidden interactive preview window.
        Window("Sidebar Startup Check",id:"sidebar-startup-check") {
            Text("Checking saved sidebar startup").padding(24)
                .onAppear {
                    initialWindow.didPresent()
                    model.sidebar?.start()
                    DispatchQueue.main.async {
                        precondition(model.desktopPreferences.sidebarEnabled && model.sidebar?.handlePanel?.isVisible==true,"a saved enabled sidebar must be restored after SwiftUI initialization")
                        if let flag=CommandLine.arguments.firstIndex(of:"--startup-report"),CommandLine.arguments.indices.contains(flag+1) {
                            let data=try! JSONSerialization.data(withJSONObject:["sidebarEnabled":model.desktopPreferences.sidebarEnabled,"handleVisible":model.sidebar?.handlePanel?.isVisible==true])
                            try! data.write(to:URL(fileURLWithPath:CommandLine.arguments[flag+1]),options:.atomic)
                        }
                        print("PASS: cold SwiftUI launch with sidebar already enabled")
                        fflush(stdout)
                        NSApp.terminate(nil)
                    }
                }
        }
    }
}

private struct DesktopPreviewApp:App {
    @StateObject private var model=DesktopFixture.model()
    var body:some Scene {
        Window("Codex Pulse · Desktop Preview",id:"preview") {
            DesktopPreviewHome(model:model)
        }.defaultSize(width:680,height:720)
        Window("Codex Pulse 便签预览",id:"sticky") {
            StickyDashboard(model:model).background(PreviewFrameRecorder().allowsHitTesting(false))
        }.defaultSize(width:344,height:344).windowResizability(.contentSize)
        Window("Codex Pulse 用量预览",id:"usage-preview") {
            ScrollView {VStack(spacing:20) {QuotaResetCard(model:model);UsageTimelineView(snapshot:DesktopFixture.snapshot,fixture:DesktopFixture.usageHistory);AccountUsageHistory(snapshot:DesktopFixture.snapshot)}.padding(20)}
                .preferredColorScheme(model.appearance.preferredScheme)
                .frame(minWidth:600,minHeight:700)
        }
        Window("Codex Pulse 设置预览",id:"settings") {
            PulseSettings(model:model).preferredColorScheme(model.appearance.preferredScheme)
        }.windowResizability(.contentSize)
    }
}

private struct PreviewFrameRecorder:NSViewRepresentable {
    func makeNSView(context:Context)->Recorder {Recorder()}
    func updateNSView(_ view:Recorder,context:Context) {}
    final class Recorder:NSView {
        private var observers:[NSObjectProtocol]=[]
        private var mouseMonitor:Any?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach{NotificationCenter.default.removeObserver($0)};observers=[]
            if let mouseMonitor {NSEvent.removeMonitor(mouseMonitor)};mouseMonitor=nil
            guard let window else{return}
            if CommandLine.arguments.contains("--drag-repro") {
                mouseMonitor=NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.leftMouseDragged,.leftMouseUp]){[weak window] event in
                    MainActor.assumeIsolated {
                        if let window,event.window === window {
                            let hit=window.contentView?.hitTest(event.locationInWindow)
                            let text="INPUT \(event.type.rawValue) local=\(event.locationInWindow) cg=\(String(describing:event.cgEvent?.location)) hit=\(String(describing:hit.map{type(of:$0)})) active=\(NSApp.isActive) key=\(window.canBecomeKey) ignores=\(window.ignoresMouseEvents)\n"
                            FileHandle.standardError.write(Data(text.utf8))
                        }
                    }
                    return event
                }
            }
            for event in [NSWindow.didMoveNotification,NSWindow.didResizeNotification] {
                observers.append(NotificationCenter.default.addObserver(forName:event,object:window,queue:.main){[weak self] _ in
                    MainActor.assumeIsolated {self?.record()}
                })
            }
            record()
        }
        private func record() {
            guard let window else{return}
            let frame=window.frame
            let message="PREVIEW_STICKY_FRAME \(frame.minX) \(frame.minY) \(frame.width) \(frame.height)\n"
            FileHandle.standardError.write(Data(message.utf8))
        }
        deinit {observers.forEach{NotificationCenter.default.removeObserver($0)};if let mouseMonitor {NSEvent.removeMonitor(mouseMonitor)}}
    }
}

private struct DesktopPreviewHome:View {
    @ObservedObject var model:PulseModel
    @Environment(\.openWindow) private var openWindow
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:24) {
                Text("桌面模式预览").font(.title.bold())
                Text("演示数据 · 独立临时设置 · 不启动后台监控或键盘联动").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("打开真实便签窗口"){model.presentWindow("sticky",using:{openWindow(id:$0)})}
                    Button("查看每日／每周用量"){openWindow(id:"usage-preview")}
                    Button("切换深浅色"){model.setAppearance(model.appearance == .dark ? .light:.dark)}
                }
                DesktopSurfaceSettings(model:model)
            }.padding(28)
        }.preferredColorScheme(model.appearance.preferredScheme)
            .background(WindowModeRegistration(mode:.dashboard,coordinator:model.windows).allowsHitTesting(false).accessibilityHidden(true))
            .onAppear {
                model.statusBar?.openWindow={id in model.presentWindow(id,using:{openWindow(id:$0)})}
                model.sidebar?.start()
                if CommandLine.arguments.contains("--resize-repro") {
                    // Keep this isolated test panel visible while the UI driver
                    // switches focus between observations. Production still dismisses.
                    DispatchQueue.main.async {model.sidebar?.trackMenu(true);model.sidebar?.toggleDetails()}
                }
                if CommandLine.arguments.contains("--drag-repro") {
                    NSApp.setActivationPolicy(.accessory)
                    DispatchQueue.main.async {model.presentWindow("sticky",using:{openWindow(id:$0)})}
                }
            }
            .task {
                while !Task.isCancelled {
                    model.snapshot=DesktopFixture.snapshot
                    do {try await Task.sleep(for:.seconds(10))}catch{return}
                }
            }
    }
}
