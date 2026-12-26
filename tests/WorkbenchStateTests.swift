import Foundation

@main
struct WorkbenchStateTests {
    static func main() throws {
        let active = PulseTask(id: "01a0ba58-2270-79f1-ad38-c0d641f6533f", title: "Fix Window Layout", status: "active", at: 10)
        let ended = PulseTask(id: "b", title: "Review fonts", status: "completed", at: 50)
        let failed = PulseTask(id: "c", title: "Fix keyboard", status: "failed", at: 30)
        let interrupted = PulseTask(id: "d", title: "Run checks", status: "interrupted", at: 20)
        let unknown = PulseTask(id: "e", title: "Archived? No", status: "unknown", at: 15)
        let tasks = [ended, unknown, interrupted, active, failed]
        let asyncQuestion=try JSONDecoder().decode(PulseTask.self,from:Data(#"{"id":"q","title":"Question","status":"waiting_input","at":20,"isRunning":true}"#.utf8))
        precondition(WorkbenchTasks.filtered([asyncQuestion],filter:.active).count==1,"asynchronous questions do not stop the turn")
        precondition(WorkbenchTasks.filtered([asyncQuestion],filter:.attention).count==1,"the same turn can also need an answer")
        precondition(WorkbenchTasks.filtered(tasks, query: "  fix  ").map(\.id) == [active.id, failed.id], "Search must trim whitespace and ignore case")
        precondition(WorkbenchTasks.filtered(tasks, query: "01A0").map(\.id) == [active.id], "Search includes stable task ID")
        precondition(WorkbenchTasks.filtered(tasks, filter: .attention).map(\.id) == [failed.id, interrupted.id, unknown.id], "Attention includes failure, interruption and unknown")
        precondition(WorkbenchTasks.filtered(tasks, filter: .completed).map(\.id) == [ended.id], "Completed means turn ended")
        precondition(WorkbenchTasks.filtered(tasks, query: "font", filter: .active).isEmpty, "Query and filter intersect")
        precondition(WorkbenchTasks.filtered(tasks).map(\.id) == [active.id, failed.id, interrupted.id, unknown.id, ended.id], "Sort by state group then actual recent activity")
        precondition(WorkbenchTasks.taskURL(for: active)?.absoluteString == "codex://threads/01a0ba58-2270-79f1-ad38-c0d641f6533f")
        for invalid in ["", "not-an-id", "../settings", "codex://threads/abc", "01a0ba58-2270-79f1-ad38-c0d641f6533f?x=1"] {
            let task = PulseTask(id: invalid, title: "Invalid", status: "active", at: 0)
            precondition(WorkbenchTasks.taskURL(for: task) == nil, "Reject malformed or injected task links")
        }
        let heavy=PulseTask(id:"heavy",title:"Large run",status:"completed",at:1,tokensUsed:9_000_000)
        let light=PulseTask(id:"light",title:"Small run",status:"active",at:99,tokensUsed:10)
        let zero=PulseTask(id:"zero",title:"Zero run",status:"completed",at:2,tokensUsed:0)
        let missing=PulseTask(id:"missing",title:"Missing run",status:"active",at:200)
        let invalid=PulseTask(id:"invalid",title:"Bad value",status:"failed",at:100,tokensUsed:-1)
        let usageTasks=[missing,light,heavy,zero,invalid]
        precondition(WorkbenchTasks.filtered(usageTasks,sort:.tokensDescending).map(\.id)==["heavy","light","zero","missing","invalid"],"token order must override active-state priority; missing stays last")
        precondition(WorkbenchTasks.filtered(usageTasks,sort:.tokensAscending).map(\.id)==["zero","light","heavy","missing","invalid"],"a confirmed zero is not unknown")
        precondition(WorkbenchTasks.filtered(usageTasks,query:"run",filter:.completed,sort:.tokensDescending).map(\.id)==["heavy","zero"],"sorting preserves query and status intersection")
        let tie=PulseTask(id:"tie",title:"Tie",status:"failed",at:150,tokensUsed:10)
        precondition(WorkbenchTasks.filtered([light,tie],sort:.tokensDescending).map(\.id)==["tie","light"],"equal totals use recency, independent of status")
        let chart=TaskTokenComparison(tasks:usageTasks)
        precondition(chart.knownCount==3 && chart.missingCount==2 && chart.maximum==9_000_000)
        precondition(chart.fraction(for:heavy)==1 && chart.fraction(for:zero)==0 && chart.fraction(for:missing)==nil)
        precondition(abs(chart.fraction(for:light)! - 10.0/9_000_000)<1e-12,"bar lengths share a zero baseline and one maximum")
        precondition(TaskTokenComparison(tasks:[zero]).fraction(for:zero)==0,"all-zero charts must not divide by zero")
        precondition(TaskTokenComparison(tasks:[]).maximum==nil)
        let queue = WorkbenchTasks.overview([active, ended, failed, asyncQuestion])
        precondition(queue.map(\.id) == [asyncQuestion.id, failed.id, active.id, ended.id],
                     "A waiting question is actionable even while its turn continues running")
        let many = (0..<30).map { n in
            PulseTask(id: String(n), title: "示例 \(n)", status: n < 11 ? "active" : "completed",
                      at: Double(n), tokensUsed: n > 0 ? n : nil)
        }
        for h in [238.0, 370, 659, 735, 813] {
            let normal = OverviewViewport(height: h, compact: false, count: 30)
            let compact = OverviewViewport(height: h, compact: true, count: 30)
            precondition(normal.rowHeight >= 52 && compact.capacity >= normal.capacity)
            precondition(abs(Double(normal.capacity) * normal.rowHeight - h) < 0.01)
            precondition(normal.start(99) + normal.capacity == 30 && normal.start(-50) == 0)
        }
        precondition(OverviewViewport(height: 659, compact: false, count: 30).capacity == 12)
        precondition(OverviewViewport(height: 659, compact: false, count: 2).capacity == 2)
        let auto = PulseStyle()
        var overview = OverviewSelection()
        precondition(auto.automaticQueue && overview.rows(in: many, style: auto).count == 30)
        precondition(overview.rows(in: many, style: auto).first?.id == "10")
        precondition(WorkbenchTasks.overview([unknown, active]).first?.id == active.id)
        let fixed = PulseStyle(["queueLimit": 4])
        precondition(!fixed.automaticQueue && overview.rows(in: many, style: fixed).count == 4)
        overview.firstVisibleID = "11"
        overview.toggle(.active)
        precondition(overview.firstVisibleID == nil && overview.rows(in: many, style: auto).count == 11)
        precondition(overview.rows(in: [asyncQuestion], style: auto).count == 1)
        overview.toggle(.attention)
        precondition(overview.rows(in: many, style: auto).isEmpty)
        precondition(overview.rows(in: [asyncQuestion], style: auto).count == 1)
        overview.toggle(.attention)
        precondition(overview.filter == .all)
        overview.firstVisibleID = "12"
        overview.order = .recent
        precondition(overview.firstVisibleID == nil, "A new ordering must start at the top before the scroll view mounts")
        precondition(overview.rows(in: many, style: auto).first?.id == "29")
        overview.order = .tokens
        precondition(overview.rows(in: [missing,zero,heavy], style: auto).map(\.id) == ["heavy","zero","missing"])
        precondition(PulseUsageFormat.compact(8_935_330_000) == "8.94B")
        var browser = WorkbenchTaskBrowser()
        browser.query = " Fix "
        let counts = browser.counts(in: tasks + [asyncQuestion])
        precondition(counts[.all] == 2 && counts[.active] == 1 && counts[.attention] == 1 && counts[.completed] == 0)
        browser.filter = .attention
        browser.clearSearch()
        precondition(browser.query.isEmpty && browser.filter == .attention)
        precondition(WorkbenchTasks.filtered([active, asyncQuestion]).first?.id == asyncQuestion.id)
        precondition(WorkbenchRoute.allCases.map(\.shortcut) == ["1", "2", "3", "4", "5", "6"])
        browser.query = "old search"
        browser.open(.attention, selecting: asyncQuestion.id)
        let visible = browser.results(in: tasks + [asyncQuestion])
        browser.reconcile(with: visible)
        precondition(browser.query.isEmpty && browser.filter == .attention && browser.selectedID == asyncQuestion.id)
        browser.comparing = true
        precondition(browser.order == .tokensDescending, "Comparison starts with the largest known totals")
        browser.order = .tokensAscending
        browser.comparing = false
        precondition(browser.order == .activity, "Returning to the list restores its sort")
        browser.comparing = true
        precondition(browser.order == .tokensAscending)
        browser.open(.active, selecting: ended.id)
        browser.reconcile(with: browser.results(in: tasks))
        precondition(!browser.comparing && browser.selectedID == active.id)
        browser.reconcile(with: [])
        precondition(browser.selectedID == nil)
        let windows = [
            QuotaWindow(id:"a",bucket:"other",name:"Other",label:"每日",used:99,remaining:1,reset:nil,burnRate:nil,hoursLeft:nil,history:[]),
            QuotaWindow(id:"b",bucket:"codex",name:"Codex",label:"5 小时",used:10,remaining:90,reset:nil,burnRate:nil,hoursLeft:nil,history:[]),
            QuotaWindow(id:"c",bucket:"codex",name:"Codex",label:"每周",used:20,remaining:80,reset:nil,burnRate:nil,hoursLeft:nil,history:[])
        ]
        var snapshot = PulseSnapshot.empty
        precondition(!snapshot.hasWorkbenchTaskSample, "No first sample is distinct from an observed empty queue")
        snapshot.generatedAt = 1
        precondition(snapshot.hasWorkbenchTaskSample)
        snapshot.taskError = "offline"
        precondition(!snapshot.hasWorkbenchTaskSample)
        snapshot.tasks = [active]
        precondition(snapshot.hasWorkbenchTaskSample, "Retain previous task counts with a stale-data notice")
        precondition(snapshot.workbenchWindow(selectedID: "missing") == nil)
        snapshot.windows = windows
        precondition(snapshot.workbenchWindow(selectedID: nil)?.id == "c", "Prefer the limiting Codex window")
        precondition(snapshot.workbenchWindow(selectedID: "a")?.id == "a", "Respect an explicit secondary window selection")
        precondition(snapshot.workbenchWindow(selectedID: "missing")?.id == "c")
        snapshot.windows = [windows[0]]
        precondition(snapshot.workbenchWindow(selectedID: nil)?.id == "a")
        let json = #"{"at":100,"status":"ready","message":"Ready","devices":[{"id":"runtime-1","key":"ghub:serial-1","name":"Logitech G913","model":"G913","provider":"ghub","connection":"LIGHTSPEED","state":"ACTIVE","support":"verified","reason":"Verified mapping","selectable":true,"layoutId":"g913-full","capabilities":["quota","keypad"]}],"selectedKey":"ghub:serial-1","activeKey":null}"#
        let inventory = try JSONDecoder().decode(DeviceInventory.self, from: Data(json.utf8))
        precondition(inventory.devices[0].isVerified && inventory.devices[0].selectable)
        precondition(inventory.selectedKey == "ghub:serial-1" && inventory.activeKey == nil, "Selection must not imply hardware activation")
        precondition(!inventory.isStale(now: 120) && inventory.isStale(now: 131))
        precondition(DeviceInventory.empty.isStale(now: 5), "Missing discovery is never fresh")
        precondition(inventory.isStale(now: 90), "Future discovery timestamps must not appear fresh")
        precondition(inventory.matches(provider: "ghub", since: 0), "legacy lists are G HUB only")
        precondition(!inventory.matches(provider: "hidpp", since: 0))
        let legacyStatus = try JSONDecoder().decode(KeyboardState.self, from: Data(#"{"status":"connected","message":"OK"}"#.utf8))
        let directStatus = try JSONDecoder().decode(KeyboardState.self, from: Data(#"{"provider":"hidpp","status":"connected","message":"OK"}"#.utf8))
        precondition(legacyStatus.connectionProvider == "ghub" && directStatus.connectionProvider == "hidpp")
        precondition(!inventory.matches(provider: "ghub", since: 101), "ignore pre-switch inventory after rapidly toggling back")
        precondition(inventory.canSelect(inventory.devices[0], provider: "ghub", now: 120))
        precondition(!inventory.canSelect(inventory.devices[0], provider: "hidpp", now: 120))
        let directJSON = json.replacingOccurrences(of: "ghub", with: "hidpp")
            .replacingOccurrences(of: "serial-1", with: "0123456789abcdef0123456789abcdef")
            .replacingOccurrences(of: #""at":100"#, with: #""at":100,"provider":"hidpp""#)
        var direct = try JSONDecoder().decode(DeviceInventory.self, from: Data(directJSON.utf8))
        let row = direct.devices[0]
        precondition(direct.canSelect(row, provider: "hidpp", now: 105))
        precondition(!direct.canSelect(row, provider: "hidpp", now: 132))
        precondition(!direct.canSelect(row, provider: "ghub", now: 105))
        precondition(!direct.canSelect(inventory.devices[0], provider: "hidpp", now: 105))
        precondition(!row.supportLabel.contains("验证"), "a recognized layout does not prove physical lighting")
        precondition(direct.canSample(row, selected: row.key, lighting: false, preview: false, now: 105))
        precondition(!direct.canSample(row, selected: nil, lighting: false, preview: false, now: 105))
        precondition(!direct.canSample(row, selected: row.key, lighting: true, preview: false, now: 105))
        precondition(!direct.canSample(row, selected: row.key, lighting: false, preview: true, now: 105))
        precondition(!direct.canSample(row, selected: row.key, lighting: false, preview: false, now: 132))
        direct.activeKey = row.key
        precondition(!direct.canSample(row, selected: row.key, lighting: false, preview: false, now: 105))
        precondition(KeyboardSampleOutcome(status: 0, output: "RELEASED OK\n") == .released)
        precondition(KeyboardSampleOutcome(status: 1, output: "RELEASED OK\n") != .released)
        precondition(KeyboardSampleOutcome(status: 0, output: "UNCONFIRMED ERROR\n") == .unconfirmed)
        precondition(KeyboardSampleOutcome(status: 1, output: "REFUSED busy\n") == .refused)
        precondition(KeyboardSampleOutcome(status: 0, output: "") == .unconfirmed)
        precondition(KeyboardSampleOutcome(status: 0, output: "UNCONFIRMED ERROR\nRELEASED OK") == .unconfirmed)
        direct.activeKey = "ghub:stale"
        precondition(!direct.canSelect(row, provider: "hidpp", now: 105), "a previous controller's key cannot authorize a direct connection")
        direct.activeKey = nil
        direct.devices.append(row)
        precondition(!direct.canSelect(row, provider: "hidpp", now: 105), "duplicate identities are ambiguous")
        for (from, to) in [("G913", "G915"), ("LIGHTSPEED", "USB"), ("g913-full", "other"), (row.key, "ghub:serial-1"), ("ACTIVE", "INACTIVE")] {
            let bad = try JSONDecoder().decode(DeviceInventory.self, from: Data(directJSON.replacingOccurrences(of: from, with: to).utf8))
            precondition(!bad.canSelect(bad.devices[0], provider: "hidpp", now: 105))
        }
        precondition(PulseAppearance.system.preferredScheme == nil)
        precondition(PulseAppearance.light.preferredScheme == .light && PulseAppearance.dark.preferredScheme == .dark)
        print("PASS: workbench filtering, ordering, link validation, inventory freshness and appearance")
    }
}
