import AppKit
import Combine
import SwiftUI

/// Render the actual workbench with synthetic sessions. No monitor, device or account is required.
@MainActor enum WorkbenchChecks {
    /// Exercise real NSMenuItem actions on all attached displays. Only fixture windows
    /// and a temporary configuration are involved, with no global input events.
    static func checkMenuDisplays() throws {
        let fullScreen = CommandLine.arguments.contains("--native-fullscreen")
        if fullScreen {
            NSApp.setActivationPolicy(.regular)
            NSApp.finishLaunching()
        }
        let model = DesktopFixture.model()
        let displays = PulseMenuDisplay.connected
        func require(_ condition: Bool, _ message: String) throws {
            guard condition else { throw NSError(domain: "DisplayCheck", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message]) }
        }
        func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
        guard let status = model.statusBar, let sidebar = model.sidebar, let primary = displays.first else {
            throw NSError(domain: "DisplayFixture", code: 1)
        }
        model.saveDesktopSettings(["sidebarEnabled":false,"sidebarScreenID":primary.id,"sidebarFollowPrimary":true,
            "stickyPinned":true,"stickySize":"mini","miniDiameter":64.0,"miniClickAction":"standard",
            "stickyPositionX":0.74,"stickyPositionY":0.38])
        sidebar.start()
        let card = NSWindow(contentRect: NSRect(x:100,y:110,width:344,height:400), styleMask:[.titled,.closable],
                            backing:.buffered,defer:false)
        card.isReleasedWhenClosed = false
        card.animationBehavior = .none
        var main: NSWindow?
        defer {
            model.stickyExpansion?.dismiss()
            model.saveDesktopSettings(["sidebarEnabled":false])
            settle()
            status.openWindow = nil
            main?.orderOut(nil)
            card.close()
        }
        func open(_ id: String) {
            model.presentWindow(id) { requested in
                if requested == "sticky" {
                    card.contentView = NSHostingView(rootView: StickyDashboard(model:model))
                    card.orderFront(nil)
                } else if requested == "dashboard" {
                    let window = NSWindow(contentRect:NSRect(x:50,y:55,width:1024,height:700),
                        styleMask:[.titled,.resizable,.closable,.miniaturizable], backing:.buffered,defer:false)
                    window.collectionBehavior = [.fullScreenPrimary]
                    main = window
                    window.animationBehavior = .none
                    window.isReleasedWhenClosed = false
                    window.contentView = NSHostingView(rootView: PulseDashboardWindow(model:model))
                    window.makeKeyAndOrderFront(nil)
                }
            }
        }
        func click(_ menu: NSMenu, _ title: String) throws {
            let item = menu.items.first { $0.title == title }
            guard let item, let action = item.action else {try require(false,"Missing \(title) in \(menu.items.map(\.title))");return}
            status.openWindow = open
            try require(NSApp.sendAction(action,to:item.target,from:item),"Menu action failed: \(title)")
            settle()
        }
        func ring(in view:NSView) -> MiniRingInteractionView? {
            if let input=view as? MiniRingInteractionView {return input}
            for child in view.subviews {if let input=ring(in:child) {return input}}
            return nil
        }
        settle()
        let targets = fullScreen ? [primary] : Array(displays.reversed())
        for (index, target) in targets.enumerated() {
            let menuPoint = NSPoint(x: target.frame.midX, y: target.frame.maxY - 2)
            let menu = status.makeMenu(on: PulseMenuDisplay.at(menuPoint, in: displays))
            try click(menu, "在此屏打开便签")
            try require(card.isVisible && target.visible.contains(card.frame) && card.frame.width == 64,
                        "Wrong mini ring location: \(card.frame) expected in \(target.visible)")
            let frame = card.frame
            try click(menu, "在此屏打开便签")
            try require(card.frame == frame && card.level == .floating,"Repeated reveal must preserve placement and pin")
            try click(menu, index == 0 ? "在此屏开启侧边栏" : "将侧边栏移至此屏")
            guard let handle=sidebar.handlePanel, let detail=sidebar.detailPanel else {throw NSError(domain:"MissingPanel",code:1)}
            try require(sidebar.isPresented(on: target.id) && detail.isVisible && target.visible.contains(handle.frame)
                        && target.visible.contains(detail.frame), "Wrong sidebar location: \(handle.frame), \(detail.frame) vs \(target.visible)")
            try require(model.desktopPreferences.sidebarFollowPrimary && model.desktopPreferences.sidebarScreenID == primary.id,
                        "A menu action must not overwrite the saved display rule")
            sidebar.dismiss()
            guard let input=ring(in:card.contentView!) else {throw NSError(domain:"MissingRing",code:2)}
            _ = input.accessibilityPerformPress()
            settle()
            try require(model.stickyExpansion?.panel?.isVisible == true, "The mini ring must open temporary details")
            status.openWindow = open
            status.openWindow?("dashboard")
            settle()
            guard let main else {throw NSError(domain:"MissingDashboard",code:3)}
            try require(main.isVisible && card.isVisible && handle.isVisible && model.stickyExpansion?.panel == nil,
                        "Inspecting a session must preserve both desktop entries")
            var remainedVisible = true
            if fullScreen {
                var entered = false
                let observer = NotificationCenter.default.addObserver(forName:NSWindow.didEnterFullScreenNotification,
                    object:main, queue:.main) { _ in MainActor.assumeIsolated { entered = true } }
                defer { NotificationCenter.default.removeObserver(observer) }
                main.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps:true)
                settle()
                main.toggleFullScreen(nil)
                let deadline = Date().addingTimeInterval(6)
                while !entered && Date() < deadline {settle()}
                try require(entered && main.styleMask.contains(.fullScreen),"macOS did not enter native full screen")
                settle()
                remainedVisible = card.isOnActiveSpace && card.isVisible && handle.isOnActiveSpace && handle.isVisible
                print("Native full screen entered. Ring and sidebar on active Space: \(remainedVisible)")
            }
            main.performClose(nil)
            settle()
            if fullScreen {
                let deadline = Date().addingTimeInterval(5)
                while (main.isVisible || !card.isOnActiveSpace) && Date() < deadline {settle()}
                settle()
                try require(remainedVisible && card.isOnActiveSpace && handle.isOnActiveSpace,
                            "An entry left the active Space during or after full-screen inspection")
            }
            try require(!main.isVisible && card.isVisible && card.frame == frame && handle.isVisible
                        && model.windows.selected == .sticky, "Closing workbench lost an entry point on \(target.visible)")
            print("PASS: menu, ring, sidebar, workbench and native close on \(target.frame)")
        }
        try click(status.makeMenu(on: primary),"关闭屏幕侧边栏")
        try require(!model.desktopPreferences.sidebarEnabled && sidebar.handlePanel == nil && card.isVisible,
                    "Closing the local sidebar must not close its neighboring sticky")
    }

    static func sample() -> PulseSnapshot {
        var snapshot = DesktopFixture.providerSnapshot
        let now = snapshot.generatedAt
        let titles = PulseL10n.english
            ? ["Review sidebar placement across displays", "Prepare the weekly report", "Check alerts for long-running tasks",
               "Summarize recent usage", "Update the desktop widget", "Parse dates in imported files",
               "Archive the latest notes", "Verify keyboard navigation in Settings"]
            : ["检查侧边栏在不同屏幕上的布局", "整理本周工作记录", "核对长时间运行任务的提醒", "汇总最近使用情况",
                      "更新桌面小组件", "处理导入文件的日期格式", "归档上一轮笔记", "验证设置窗口的键盘操作"]
        let statuses = ["waiting_input", "waiting_approval", "active", "active", "active", "failed", "completed", "completed"]
        snapshot.tasks = titles.indices.map { index in
            PulseTask(id: String(format: "12345678-1234-1234-1234-%012d", index + 1), title: titles[index],
                      status: statuses[index], at: now - Double(100 + index * 321),
                      tokensUsed: index == 5 ? nil : 135_714 * (index + 1),
                      inputTokens: 122_000 * (index + 1), outputTokens: 13_714 * (index + 1),
                      cachedInputTokens: 95_000 * (index + 1), isRunning: index == 0)
        }
        return snapshot
    }

    static func checkModel() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pulse-state-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PulseConfigurationStore(directory: dir)
        _ = try store.migrate(legacySignature: nil)
        let model = PulseModel(startMonitoring: false, configurationDirectory: dir)
        precondition(model.snapshot == .empty && !model.running && model.deviceInventory == .empty)
        let file = dir.appendingPathComponent("snapshot.json")
        var value = sample()
        func publish() throws {
            try JSONEncoder().encode(value).write(to: file, options: .atomic)
            model.refresh()
        }
        try publish()
        var changes = 0
        let subscriber = model.objectWillChange.sink { changes += 1 }
        defer { subscriber.cancel() }
        model.refresh()
        precondition(changes == 0, "an identical file must not invalidate the workbench")
        value.generatedAt = floor(value.generatedAt / 60) * 60 + 45
        try publish()
        changes = 0
        value.generatedAt += 0.5
        try publish()
        precondition(model.snapshot.generatedAt == value.generatedAt && changes == 0, "consume the latest heartbeat without repainting")
        value.tasks[0].tokensUsed = 1
        try publish()
        precondition(changes > 0 && model.snapshot.tasks[0].tokensUsed == 1)
        let clock = PulseDisplayTime(value, inventory: .empty, now: Date(timeIntervalSince1970: value.generatedAt + 29))
        let expired = PulseDisplayTime(value, inventory: .empty, now: Date(timeIntervalSince1970: value.generatedAt + 31))
        precondition(clock != expired && !clock.tasksStale && expired.tasksStale)
        value.generatedAt = Date().timeIntervalSince1970
        try publish()
        model.running = true
        let titles = model.statusBar!.makeMenu().items.map(\.title)
        precondition(titles.contains { $0.contains("3 个会话需要关注") } && titles.contains { $0.contains("62%") })
        precondition(!titles.contains { $0.contains(value.tasks[0].title) }, "the menu bar must not leak task titles")
        model.running = false
        let paused = model.statusBar!.makeMenu().items.map(\.title)
        precondition(paused.first?.contains("暂停") == true && !paused.contains { $0.contains("62%") })
        model.openQuota(.history)
        model.openQuota(.windows, selectedID: "weekly", revealReset: true)
        precondition(model.route == .quota && model.quotaSection == .windows && model.selectedQuotaID == "weekly" && model.resetRevealID != nil)
        model.openTasks(.attention, selecting: value.tasks[0].id)
        precondition(model.route == .tasks && model.taskRequest?.filter == .attention && model.taskRequest?.selectedID == value.tasks[0].id)

        model.previewDesktopSettings(["miniDiameter": 84.0, "accentHex": "#FE9A21"])
        _ = try store.saveWindowSettings(["sidebarSide": "left", "ringCenter": "percentage"])
        model.refresh()
        precondition(model.desktopPreferences.miniDiameter == 84 && model.desktopPreferences.sidebarSide == .left)
        precondition(model.flushDesktopSettings())
        let reloaded = try DesktopPreferences(store.read()["windowSettings"] as! [String:Any])
        precondition(reloaded == model.desktopPreferences && reloaded.ringCenter == .percentage)
        let original = model.desktopPreferences
        model.applyLook(PulseRecipe.tide.settings)
        precondition(model.desktopPreferences.style.layout == .quotaFirst && model.desktopPreferences.stickySize == .strip)
        precondition(model.saveLook(named: "测试组合"))
        model.undoLook()
        precondition(model.desktopPreferences == original && model.savedLooks.first?.name == "测试组合")
        let future = Data(#"{"schemaVersion":99}"#.utf8)
        try future.write(to: store.file, options: .atomic)
        model.previewDesktopSettings(["miniDiameter": 121.0])
        precondition(!model.flushDesktopSettings() && model.desktopPreferences == original && model.configurationNotice != nil)
        let preserved = try Data(contentsOf: store.file)
        precondition(preserved == future)
        print("PASS: heartbeat, data changes, stale clock, menu privacy, navigation, merged preview and write failure")
    }

    static func checkObserver() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pulse-observer-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        var callbacks = 0
        var observer: SnapshotObserver? = SnapshotObserver(directory: dir) { callbacks += 1 }
        let snapshot = dir.appendingPathComponent("snapshot.json")
        let inventory = dir.appendingPathComponent("devices.json")
        func waitFor(_ expected: Int) {
            let deadline = Date().addingTimeInterval(2)
            while callbacks < expected && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
        }
        try Data("noise".utf8).write(to: dir.appendingPathComponent("irrelevant.json"), options: .atomic)
        RunLoop.main.run(until: Date().addingTimeInterval(0.20))
        precondition(callbacks == 0, "unrelated files must not cause reads")
        for i in 0..<15 { try Data("\(i)".utf8).write(to: snapshot, options: .atomic) }
        waitFor(1)
        precondition(callbacks == 1 && observer != nil)
        try Data("a".utf8).write(to: inventory, options: .atomic)
        waitFor(2)
        precondition(callbacks == 2, "fresh devices do not have to wait for a quota sample")
        try Data("b".utf8).write(to: inventory, options: .atomic)
        waitFor(3)
        precondition(callbacks == 3, "same-size atomic replacement")
        observer = nil
        try Data("end".utf8).write(to: snapshot, options: .atomic)
        RunLoop.main.run(until: Date().addingTimeInterval(0.20))
        precondition(callbacks == 3, "observer cancellation")
        print("PASS: native file event coalescing, unrelated writes, same-size replacements and cancellation")
    }

    static func checkLighting() {
        let renderer = AmbientPreviewRenderer()
        let catalog = AmbientCatalog.shared
        precondition(renderer.available && catalog.presets.count == 48)
        let expected = Set(catalog.keys.filter { !$0.protected }.map(\.id))
        for preset in catalog.presets {
            var prefs = LightPreferences()
            prefs.ambientEnabled = true
            prefs.ambientPreset = preset.id
            prefs.ambientPalette = preset.palette
            prefs.ambientProfile = preset.profile
            prefs.ambientPeriod = preset.period
            let events: [AmbientPreviewRenderer.Input] = [.init(id: "4", at: 0), .init(id: "G3", at: 0.15)]
            let original = renderer.frame(time: 0.3, preferences: prefs, events: [])
            let pressed = renderer.frame(time: 0.3, preferences: prefs, events: events)
            precondition(Set(pressed.keys) == expected)
            precondition(pressed.values.allSatisfy { [ $0.0, $0.1, $0.2 ].allSatisfy { $0.isFinite && (0...1).contains($0) } })
            if preset.category == "reactive" {
                precondition(expected.contains { original[$0]! != pressed[$0]! })
                let settled = renderer.frame(time: 9, preferences: prefs, events: events)
                precondition(expected.allSatisfy { original[$0]! == settled[$0]! })
            }
            prefs.globalBrightness = 0
            let dim = renderer.frame(time: 0.3, preferences: prefs, events: events)
            precondition(dim.values.allSatisfy { $0 == (0, 0, 0) })
        }
        print("PASS: 48 JavaScriptCore design previews, protected keys, brightness changes and input expiry")
    }

    static func checkInteractions() {
        // Route local events only to the fixture's windows. No global input is posted.
        func settle(_ duration: Double = 0.14) { RunLoop.main.run(until: Date().addingTimeInterval(duration)) }
        func waitForUI(_ condition: () -> Bool) {
            let deadline = Date().addingTimeInterval(2)
            while !condition() && Date() < deadline { settle(0.025) }
        }
        func find<T: NSView>(_ type: T.Type, _ root: NSView) -> T? {
            if let item = root as? T { return item }
            for child in root.subviews { if let found = find(type, child) { return found } }
            return nil
        }
        let model = DesktopFixture.model()
        let rect = NSRect(x: 30, y: 60, width: 640, height: 180)
        let window = NSWindow(contentRect: rect, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        defer { window.orderOut(nil) }
        func send(_ type: NSEvent.EventType, at point: NSPoint, clicks: Int = 1) {
            let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                          context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
            window.sendEvent(event)
        }
        let preview = NSHostingView(rootView: LookPreview(preferences: model.desktopPreferences).frame(width: 640, height: 180))
        window.contentView = preview
        window.makeKeyAndOrderFront(nil)
        settle()
        guard let ring = find(MiniRingInteractionView.self, preview) else { preconditionFailure("missing appearance preview") }
        let original = ring.convert(ring.bounds, to: nil)
        let first = CGPoint(x: original.midX, y: original.midY)
        let last = CGPoint(x: original.midX - 150, y: original.midY)
        let location = window.frame.origin
        send(.leftMouseDown, at: first)
        send(.leftMouseDragged, at: CGPoint(x: original.midX - 25, y: original.midY))
        send(.leftMouseDragged, at: last)
        send(.leftMouseUp, at: last)
        settle()
        let moved = ring.convert(ring.bounds, to: nil)
        precondition(moved.midX < original.midX - 80 && window.frame.origin == location,
                     "Move the example lens, not its host window: \(original) to \(moved), host \(location) to \(window.frame.origin)")
        precondition(model.desktopPreferences == DesktopPreferences(), "dragging the example must not write placement settings")

        let controls = NSHostingView(rootView: PulseLayoutControl(layout: .balanced) { next in
            model.saveDesktopSettings(["overviewLayout": next.rawValue])
        }.frame(width: 640, height: 180))
        window.contentView = controls
        settle()
        let button = CGPoint(x: 320 + 42, y: 90)
        send(.leftMouseDown, at: button)
        send(.leftMouseUp, at: button)
        settle()
        precondition(model.desktopPreferences.style.layout == .focus, "a glass selector must deliver its action")

        let root = NSHostingView(rootView: Dashboard(model: model).frame(width: 1024, height: 700))
        window.setContentSize(NSSize(width: 1024, height: 700))
        window.contentView = root
        settle()
        model.openTasks(.attention, selecting: sample().tasks[1].id)
        waitForUI { model.taskRequest == nil }
        precondition(model.route == .tasks && model.taskRequest == nil)
        model.openQuota(.windows, revealReset: true)
        // The first Swift Charts layout can take longer than a fixed run-loop
        // slice. Wait for the actual scroll request to be consumed.
        waitForUI { model.resetRevealID == nil }
        precondition(model.route == .quota && model.quotaSection == .windows && model.resetRevealID == nil,
                     "quota page must handle the reset-card destination")
        model.openTasks(search: true)
        waitForUI { model.taskRequest == nil && window.firstResponder is NSTextView }
        precondition(model.taskRequest == nil && window.firstResponder is NSTextView,
                     "overview search should focus the task field in the same window")
        print("PASS: local drag on glass lens, layout selection, task and quota routing, task search focus")
    }

    static func tallSample() -> PulseSnapshot {
        var value = sample()
        value.usage = nil
        value.usageError = nil
        value.usageAt = nil
        value.windows = [QuotaWindow(id:"weekly",bucket:"codex",name:"Codex",label:"每周",used:22,remaining:78,
            reset:value.generatedAt + 500000,burnRate:3.6,hoursLeft:21.7,
            history:(0...60).map { n in QuotaPoint(at:value.generatedAt-Double(60-n)*60,remaining:91-floor(Double(n)*13/60)) })]
        let titles = ["检查多窗口交互与快捷操作", "整理周报中的阶段进度", "校验附件预览的显示比例和窗口在多屏幕上的默认位置",
                      "汇总本地运行记录", "更新使用说明和截图", "对比长任务的累计用量", "调整深色模式图标对比度", "复核设置迁移与恢复"]
        value.tasks = (0..<30).map { n in
            let status = n == 29 ? "unknown" : (n < 11 ? "active" : "completed")
            let tokens = n == 2 ? 8_935_330_000 : (n+4) * 4_143_901
            let title = titles[n % titles.count] + (n >= 8 ? " · 第 \(n / 8 + 1) 批" : "")
            return PulseTask(id:String(format:"12345678-1234-1234-1234-%012d", n+1), title:title, status:status,
                             at:value.generatedAt - (n == 29 ? 5_000_000 : Double(n*61)), tokensUsed:tokens)
        }
        return value
    }

    static func renderOverview(to output: URL) throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let model = DesktopFixture.model()
        for (layout, width, height, scheme) in [(OverviewLayout.balanced,1024.0,968.0,ColorScheme.dark),
            (.balanced,1024,740,.dark),
            (.balanced,1024,640,.light),(.quotaFirst,1024,640,.dark),(.focus,1280,880,.light),
            (.balanced,1280,820,.dark),(.quotaFirst,1024,968,.light)] {
            model.setAppearance(scheme == .dark ? .dark : .light)
            model.saveDesktopSettings(["overviewLayout":layout.rawValue])
            model.snapshot = height == 968 || layout == .focus ? tallSample() : sample()
            try DesktopSurfaceChecks.render(Dashboard(model:model).frame(width:width,height:height),
                scheme:scheme,to:output.appendingPathComponent("\(layout.rawValue)-\(Int(height)).png"))
        }
        print("PASS: overview at short, default and tall sizes across three layouts")
        try checkOverviewInteractions()
        try checkPrecision(to: output)
    }

    private static func checkPrecision(to output: URL) throws {
        let model = DesktopFixture.model()
        model.setAppearance(.dark)
        guard let sidebar = model.sidebar else { throw NSError(domain: "SidebarFixture", code: 1) }
        func option(_ menu: NSMenu, _ id: String) throws -> NSMenuItem {
            let items = menu.items.compactMap(\.submenu).flatMap(\.items)
            guard let item = items.first(where: { $0.identifier?.rawValue == id }) else {
                throw NSError(domain: "Missing precision action " + id, code: 2)
            }
            return item
        }
        let sticky = StickyDashboard(model: model)
        for item in [try option(sidebar.makeContextMenu(), "sidebar.precision.two"),
                     try option(sticky.miniMenu(), "sticky.precision.one")] {
            guard let action = item.action, NSApp.sendAction(action, to: item.target, from: item) else {
                throw NSError(domain: "PrecisionMenu", code: 3)
            }
        }
        guard try option(sidebar.makeContextMenu(), "sidebar.precision.two").state == .on,
              try option(sticky.miniMenu(), "sticky.precision.one").state == .on,
              model.desktopPreferences.workbenchPrecision == .automatic else {
            throw NSError(domain: "Independent precision menus", code: 4)
        }
        model.precisionBinding(for: .workbench).wrappedValue = .whole
        let preferences = model.desktopPreferences
        guard preferences.stickyPrecision == .one, preferences.sidebarPrecision == .two,
              preferences.workbenchPrecision == .whole else { throw NSError(domain: "Independent precision settings", code: 5) }
        try DesktopSurfaceChecks.render(QuotaPrecisionPanel(model: model, close: {}).background(Color(nsColor: .windowBackgroundColor)),
            scheme: .dark, to: output.appendingPathComponent("precision.png"))
        model.precisionBinding(for: .workbench).wrappedValue = .two
        model.precisionBinding(for: .sticky).wrappedValue = .two
        var value = tallSample()
        let now = value.generatedAt
        let points = (0...60).map { n in QuotaPoint(at: now - Double(60-n)*60, remaining: 86.26 - Double(n)*0.2) }
        value.windows = [
            QuotaWindow(id:"weekly",bucket:"codex",name:"Codex",label:"每周",used:25.74,remaining:74.26,
                        reset:now+86400,burnRate:12,hoursLeft:6.2,history:points),
            QuotaWindow(id:"short",bucket:"codex",name:"Codex",label:"5 小时",used:0,remaining:100,
                        reset:now+7200,burnRate:0,hoursLeft:nil,history:[])
        ]
        model.snapshot = value
        let rows = SidebarQuotaReadout.quick(snapshot: value, running: true, antigravity: false)
        guard rows.first?.summary(showReset: false, precision: .two).contains("百分之74.26") == true,
              rows.first?.centerNumber(precision: .one) == "74.3",
              SidebarQuotaReadout.quick(snapshot: value, running: false, antigravity: false).first?.centerNumber(precision: .two) == "—"
        else { throw NSError(domain: "Sidebar precision and freshness", code: 6) }
        try DesktopSurfaceChecks.render(SidebarDetailContent(snapshot: value, running: true, style: .solid,
            content: model.desktopPreferences.sidebarContent).frame(width: 376, height: 570)
            .desktopAppearance(model.desktopPreferences, quota: .sidebar), scheme: .dark,
            to: output.appendingPathComponent("sidebar-precision.png"))
        model.openQuota(.windows)
        try DesktopSurfaceChecks.render(Dashboard(model: model).frame(width: 1024, height: 840),
            scheme: .dark, to: output.appendingPathComponent("quota-precision.png"))
        let probes = [100.0, 74.26, 0.04, nil] as [Double?]
        let dials = VStack(spacing: 18) {
            ForEach(probes.indices, id: \.self) { index in
                let remaining = probes[index]
                let row = SidebarQuotaReadout(id: "codex", name: "Codex",
                    weekly: remaining.map { AntigravityQuotaWindow(id: "weekly", remaining: $0, reset: nil) }, fiveHour: nil)
                HStack(spacing: 22) {
                    SidebarQuotaDial(row: row, outer: .mint, inner: .purple, diameter: 44, showsStaticDots: true)
                    SidebarQuotaDial(row: row, outer: .mint, inner: .purple, diameter: 64, showsStaticDots: true)
                    MiniRingInteraction(summary: "示例", remaining: remaining, center: .percentage, makeMenu: { NSMenu() })
                        .frame(width: 48, height: 48)
                    MiniRingInteraction(summary: "示例", remaining: remaining, center: .percentage, makeMenu: { NSMenu() })
                        .frame(width: 96, height: 96)
                    SummaryDial(remaining: remaining ?? 0, fresh: true, tint: .mint)
                        .frame(width: 76, height: 76).opacity(remaining == nil ? 0 : 1)
                }
            }
            StickyCardContent(snapshot: value, size: .strip)
        }.padding(24).background(Color(nsColor: .windowBackgroundColor))
            .desktopAppearance(model.desktopPreferences, quota: .sticky)
        try DesktopSurfaceChecks.render(dials, scheme: .dark, to: output.appendingPathComponent("precision-rings.png"))
        print("PASS: native precision menus for sidebar and sticky, independent workbench selection and fractional renders")
    }

    private final class OverviewState: ObservableObject {
        @Published var selection = OverviewSelection()
    }

    private struct OverviewHost: View {
        let model: PulseModel
        @ObservedObject var state: OverviewState
        var body: some View {
            WorkbenchOverview(model: model, selection: $state.selection)
                .desktopAppearance(model.desktopPreferences)
                .environment(\.locale, Locale(identifier: "zh_CN"))
        }
    }

    /// All clicks stay inside this isolated fixture, including after resizing the host.
    private static func checkOverviewInteractions() throws {
        let model = DesktopFixture.model()
        model.snapshot = tallSample()
        let state = OverviewState()
        let size = NSSize(width: 812, height: 968)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: OverviewHost(model: model, state: state))
        host.sizingOptions = []
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.24)) }
        func click(_ x: CGFloat, _ y: CGFloat) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: host.bounds.height - y),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                window.sendEvent(event)
            }
            settle()
        }
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else {
                throw NSError(domain: "OverviewInteraction", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "\(message) at \(host.bounds.size) with \(state.selection), selected \(model.taskRequest?.selectedID ?? "none")"])
            }
        }
        settle()
        let tasks = model.snapshot.tasks
        click(466, 928)
        try check(state.selection.firstVisibleID == tasks[12].id, "Expected second page")
        click(105, 275)
        try check(model.taskRequest?.selectedID == tasks[12].id, "Expected the visible session to open")
        click(466, 928)
        try check(state.selection.firstVisibleID == tasks[18].id, "Expected full final page")
        click(432, 928)
        try check(state.selection.firstVisibleID == tasks[6].id, "Expected to page back")
        click(239, 157)
        try check(state.selection.filter == .active, "Expected inline filtering")
        click(239, 157)
        try check(state.selection.filter == .all, "Expected toggling filter off")
        window.setContentSize(NSSize(width: size.width, height: 640))
        settle()
        click(466, 607)
        try check(state.selection.firstVisibleID != nil && state.selection.firstVisibleID != tasks[0].id,
                  "Expected next page after resize")
        state.selection.order = .tokens
        settle()
        window.setContentSize(size)
        settle()
        click(105, 275)
        try check(model.taskRequest?.selectedID == tasks[2].id, "Sort must scroll to the new first row")
        click(615, 640)
        try check(model.taskRequest?.compare == true && model.taskRequest?.selectedID == tasks[2].id,
                  "Expected Token comparison for the largest session")
        print("PASS: native overview paging, detail, filtering, resizing, sort reset and comparison")
    }

    static func renderDirect(to output: URL) throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let model = DesktopFixture.model()
        model.route = .devices
        model.setKeyboardProvider(.hidpp)
        let key = "hidpp:" + String(repeating: "1", count: 32)
        let keyboard = KeyboardDevice(id: key, key: key, name: "Logitech G913", model: "g913", provider: "hidpp",
            connection: "LIGHTSPEED", state: "ACTIVE", support: "verified",
            reason: "已核对 G913 全尺寸键位。只临时控制灯光，保留板载模式、宏键及硬件省电设置。",
            selectable: true, layoutId: "g913-full",
            capabilities: ["per-key-rgb","quota-keys","numpad","logo","g-keys","ambient","reactive","temporary-hid"])
        model.deviceInventory = DeviceInventory(at: DesktopFixture.now, status: "ready", message: "已找到 G913",
             devices: [keyboard], selectedKey: nil, activeKey: nil, provider: "hidpp")
        model.selectDevice(keyboard)
        model.deviceInventory.selectedKey = key
        precondition(model.deviceReady && model.selectedDeviceKey == key && !model.lighting && !model.canSampleDirect,
                     "previews must not launch the hardware helper")
        for (name, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            model.setAppearance(scheme == .light ? .light : .dark)
            try DesktopSurfaceChecks.render(Dashboard(model: model).frame(width: 1024, height: 700), scheme: scheme,
                to: output.appendingPathComponent("direct-" + name + ".png"))
        }
        model.setKeyboardProvider(.ghub)
        precondition(!model.lighting && !model.deviceReady && model.selectedDeviceKey == nil)
        print("PASS: direct keyboard device and preview isolation")
    }

    static func render(to output: URL) throws {
        try renderDirect(to: output)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let model = DesktopFixture.model()
        model.snapshot = sample()
        for (name, theme, width, height) in [("light", ColorScheme.light, 1024.0, 700.0), ("dark", .dark, 1280.0, 820.0)] {
            model.setAppearance(theme == .light ? .light : .dark)
            model.appearanceTab = .looks
            model.desktopTab = .sticky
            for page in WorkbenchRoute.allCases {
                model.snapshot = sample()
                model.route = page
                let image = try DesktopSurfaceChecks.render(
                    Dashboard(model: model).frame(width: width, height: height), scheme: theme,
                    to: output.appendingPathComponent("workbench-\(page.rawValue)-\(name).png"))
                precondition(image.pixelsWide >= Int(width) && image.pixelsHigh >= Int(height), "Unexpected size for \(page)")
            }
            for category in SettingsCategory.allCases {
                model.settingsCategory = category
                try DesktopSurfaceChecks.render(PulseSettings(model: model).frame(width: 920, height: 700), scheme: theme,
                                               to: output.appendingPathComponent("settings-\(category.icon)-\(name).png"))
            }
            model.route = .overview
            let original = model.desktopPreferences
            for recipe in PulseRecipe.allCases {
                model.snapshot = sample()
                model.applyLook(recipe.settings)
                try DesktopSurfaceChecks.render(Dashboard(model: model).frame(width: width, height: height), scheme: theme,
                                               to: output.appendingPathComponent("look-\(recipe.rawValue)-\(name).png"))
                model.undoLook()
                precondition(model.desktopPreferences == original)
            }
            model.settingsCategory = .appearance
            for tab in [AppearanceSettings.AppearanceTab.colors, .layout] {
                model.appearanceTab = tab
                try DesktopSurfaceChecks.render(PulseSettings(model: model).frame(width: 920, height: 700), scheme: theme,
                                               to: output.appendingPathComponent("settings-\(tab == .colors ? "colors" : "layout")-\(name).png"))
            }
            model.settingsCategory = .desktop
            model.desktopTab = .material
            try DesktopSurfaceChecks.render(PulseSettings(model: model).frame(width: 920, height: 700), scheme: theme,
                                           to: output.appendingPathComponent("settings-material-\(name).png"))
        }
        model.route = .overview
        model.setAppearance(.light)
        model.appearanceTab = .colors
        model.settingsCategory = .appearance
        try DesktopSurfaceChecks.render(PulseSettings(model: model).frame(width: 830, height: 550), scheme: .light,
                                       to: output.appendingPathComponent("settings-narrow.png"))
        model.settingsCategory = .desktop
        for tab in [DesktopSettingsTab.sidebar, .position] {
            model.desktopTab = tab
            try DesktopSurfaceChecks.render(PulseSettings(model: model).frame(width: 830, height: 600), scheme: .light,
                                           to: output.appendingPathComponent("settings-\(tab == .sidebar ? "sidebar" : "position")-small.png"))
        }
        model.desktopTab = .sticky
        for size in [StickySize.strip, .compact, .mini] {
            model.setStickySize(size)
            try DesktopSurfaceChecks.render(PulseSettings(model: model).frame(width: 920, height: 700), scheme: .light,
                                           to: output.appendingPathComponent("settings-\(size.rawValue)-light.png"))
        }
        model.snapshot = sample()
        model.saveDesktopSettings(["iconNavigation": true, "compactRows": true, "palette": "indigo", "motion":"still", "workbenchMaterial": "solid"])
        for page in WorkbenchRoute.allCases {
            model.snapshot = sample()
            model.route = page
            try DesktopSurfaceChecks.render(Dashboard(model: model).frame(width: 896, height: 640),
                scheme: .light, to: output.appendingPathComponent("workbench-compact-\(page.rawValue).png"))
        }
        model.route = .overview
        model.saveDesktopSettings(DesktopPreferences().appearanceValues)
        model.snapshot = .empty
        try DesktopSurfaceChecks.render(Dashboard(model: model).frame(width: 1024, height: 700), scheme: .light,
                                       to: output.appendingPathComponent("workbench-empty.png"))
        model.snapshot = sample()
        model.snapshot.generatedAt -= 180
        model.snapshot.taskError = "连接暂时中断"
        model.running = false
        try DesktopSurfaceChecks.render(Dashboard(model: model).frame(width: 1024, height: 700), scheme: .light,
                                       to: output.appendingPathComponent("workbench-stale.png"))
        print("PASS: all workbench routes and settings panes in both appearances, waiting and stale states")
    }
}

/// Normal Finder launches of the preview bundle give a usable, isolated
/// workbench. There is no Python/Node runtime configuration or account store.
struct WorkbenchShowcase: App {
    @StateObject private var model = DesktopFixture.model()
    @StateObject private var initialWindow = InitialWindowGate()
    @Environment(\.scenePhase) private var phase
    @Environment(\.openWindow) private var openWindow
    @State private var checking = false
    @State private var loaded = false
    private var automated: Bool { CommandLine.arguments.contains("--showcase-check") }

    var body: some Scene {
        Window("Codex Pulse 预览 · 示例数据", id: "dashboard") {
            PulseDashboardWindow(model: model)
                .onAppear {
                    initialWindow.didPresent()
                    if !loaded {
                        loaded = true
                        model.snapshot = WorkbenchChecks.sample()
                    }
                    if automated && !checking {
                        checking = true
                        DispatchQueue.main.async {
                            model.settingsCategory = .appearance
                            model.statusBar?.openWindow?("settings")
                        }
                    }
                }
                .task {
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(15), tolerance: .seconds(1)) } catch { return }
                        if model.running {
                            var next = model.snapshot
                            next.generatedAt = Date().timeIntervalSince1970
                            next.quotaAt = next.generatedAt
                            next.usageAt = next.generatedAt
                            model.snapshot = next
                        }
                    }
                }
        }.defaultSize(width: 1160, height: 770)
            .onChange(of: phase, initial: true) { _, _ in
                initialWindow.schedule { openWindow(id: "dashboard") }
            }

        Window("Codex Pulse 便签预览", id: "sticky") {
            StickyDashboard(model: model).onAppear { initialWindow.didPresent() }
        }.defaultSize(width: 344, height: 400).windowResizability(.contentSize)

        Window("Codex Pulse 设置预览 · 仅本次有效", id: "settings") {
            PulseSettings(model: model)
                .onAppear {
                    initialWindow.didPresent()
                    if automated { verifyWindows() }
                }
        }.defaultSize(width: 920, height: 700).windowResizability(.contentMinSize)
            .commands {
                CommandGroup(after: .appSettings) {
                    Button("设置…") { model.statusBar?.openWindow?("settings") }.keyboardShortcut(",", modifiers: .command)
                }
                CommandGroup(after: .windowArrangement) {
                    Button("打开工作台") { model.statusBar?.openWindow?("dashboard") }
                    Button("打开便签") { model.statusBar?.openWindow?("sticky") }.keyboardShortcut("m", modifiers: [.command, .shift])
                    Button("切换屏幕侧边栏") { model.toggleSidebar() }.keyboardShortcut("b", modifiers: [.command, .shift])
                }
            }
    }

    private func verifyWindows() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard let flag = CommandLine.arguments.firstIndex(of: "--startup-report"),
                  CommandLine.arguments.indices.contains(flag + 1) else { NSApp.terminate(nil); return }
            let visible = NSApp.windows.filter { $0.isVisible && $0.canBecomeMain }
            let state = ["dashboard": visible.contains { $0.title.contains("示例数据") },
                         "settings": visible.contains { $0.title.contains("仅本次有效") },
                         "isolated": model.isPreview && Bundle.main.infoDictionary?["PulsePython"] == nil
                            && Bundle.main.infoDictionary?["PulseNode"] == nil]
            try! JSONEncoder().encode(state).write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]), options: .atomic)
            NSApp.terminate(nil)
        }
    }
}
