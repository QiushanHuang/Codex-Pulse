import AppKit
import Combine
import SwiftUI

/// Render the actual workbench with synthetic sessions. No monitor, device or account is required.
@MainActor enum WorkbenchChecks {
    static func sample() -> PulseSnapshot {
        var snapshot = DesktopFixture.providerSnapshot
        let now = snapshot.generatedAt
        let titles = ["检查侧边栏在不同屏幕上的布局", "整理本周工作记录", "核对长时间运行任务的提醒", "汇总最近使用情况",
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

    static func render(to output: URL) throws {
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
