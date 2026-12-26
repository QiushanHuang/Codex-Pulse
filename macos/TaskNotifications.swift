import AppKit
import SwiftUI
import UserNotifications
import QuartzCore

struct TaskReminderSettings:View {
    @ObservedObject var model:PulseModel
    @ObservedObject var reminders:TaskNotificationController
    private var authorizationLabel: some View {
        Text(L("macOS 通知：\(reminders.authorization)", "macOS notifications · \(reminders.authorization)")).font(.caption).foregroundStyle(.secondary)
    }
    @ViewBuilder private var authorizationActions: some View {
        Button(L("允许系统通知", "Allow notifications")){reminders.requestAuthorization()}.disabled(model.isPreview)
        Button(L("macOS 通知设置", "Notification settings")) {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
        }.disabled(model.isPreview)
    }

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(L("任务提醒", "Task reminders")).font(.headline)
                PulseInfo(title:L("任务提醒", "Task reminders"),message:L("点击卡片或系统通知可打开对应任务。卡片从屏幕侧边滑入，不抢走输入焦点；完成提醒无需连接 Codex Hooks。", "Click a card or notification to open its task. Cards slide in from the screen edge without taking focus. Completion alerts work without Codex hooks."))
            }
            Picker(L("通知方式", "Notification style"),selection:Binding(get:{model.notificationPreferences.delivery},set:{mode in
                var preferences=model.notificationPreferences;preferences.delivery=mode
                model.saveNotificationPreferences(["systemEnabled":preferences.systemEnabled,"cardsEnabled":preferences.cardsEnabled])
            })) {
                ForEach(NotificationDelivery.allCases){mode in Text(mode.label).tag(mode)}
            }.pickerStyle(.segmented).labelsHidden().accessibilityLabel(L("通知方式", "Notification style"))
            Toggle(L("提醒提示音", "Play alert sounds"),isOn:Binding(get:{model.notificationPreferences.soundEnabled},set:{model.saveNotificationPreferences(["soundEnabled":$0])}))
                .disabled(model.notificationPreferences.delivery == .off)
            DisclosureGroup(L("各类提示音", "Sounds by event")) {
                VStack(alignment:.leading,spacing:10) {
                    ForEach(ReminderEvent.allCases) {event in
                        HStack {
                            Text(event.label).frame(width: PulseL10n.english ? 128 : 85, alignment: .leading)
                            Picker(event.label,selection:Binding(get:{model.notificationPreferences.sound(for:event)},set:{sound in
                                var selections=model.notificationPreferences.soundSelections
                                selections[event.rawValue]=sound.rawValue
                                model.saveNotificationPreferences(["soundSelections":selections])
                            })) {
                                ForEach(ReminderSound.allCases) {sound in Text(sound.label).tag(sound)}
                            }.labelsHidden().accessibilityLabel(L("\(event.label)提示音", "Sound for \(event.label)"))
                            Button(L("试听", "Preview")) {reminders.previewSound(model.notificationPreferences.sound(for:event))}
                                .disabled(model.notificationPreferences.sound(for:event) == .silent)
                                .accessibilityLabel(L("试听\(event.label)提示音", "Preview sound for \(event.label)"))
                        }
                    }
                    Text(L("试听不受提示音总开关限制。", "Preview works even when alert sounds are off.")).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top,8)
            }.help(L("每类事件可独立选音或静音；同时到来的提醒优先播放失败、审批、问答提示音。", "Choose a sound or mute each event. If alerts arrive together, task failures, approval requests, and questions have priority."))
            if let notice=reminders.soundNotice {Text(notice).font(.caption).foregroundStyle(.orange)}
            if model.notificationPreferences.systemEnabled {
                ViewThatFits(in: .horizontal) {
                    HStack { authorizationLabel; Spacer(minLength: 8); authorizationActions }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 8) {
                        authorizationLabel
                        HStack { authorizationActions }
                    }
                }
            }
            Text(L("连接会备份并修改 ~/.codex/hooks.json；还需在 Codex 中审阅并信任。不会代你授权或回答。", "Connecting backs up and edits ~/.codex/hooks.json. Review and trust the hooks in Codex. You still handle all approvals and replies."))
                .font(.caption).foregroundStyle(.secondary)
            Button(model.hookConnectionBusy ? L("正在连接…", "Connecting…"):L("连接 Codex 权限与问题提醒", "Connect Codex approval and question alerts")) {model.connectTaskSignals()}
                .disabled(model.hookConnectionBusy || model.isPreview)
                .help(L("只传递任务 ID 和状态；完成提醒不需要此连接。", "Only the task ID and status are shared. Completion alerts work without this connection."))
            if let notice=model.hookNotice {Text(PulseL10n.message(notice)).font(.caption).foregroundStyle(.orange)}
            if model.notificationPreferences.cardsEnabled {
                Button(L("预览 Pulse 卡片", "Preview a Pulse card")) {
                    let alert=TaskAlert(id:UUID().uuidString,taskID:"",kind:"waiting_input",at:Date().timeIntervalSince1970,title:"")
                    reminders.present(alert)
                }
            }
        }.background(PreviewVisibility { visible in
            if visible { reminders.refreshAuthorization() }
        })
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if model.settingsCategory == .reminders { reminders.refreshAuthorization() }
        }
    }
}

private extension TaskAlert {
    var displayTitle: String {
        if kind == "reset" { return PulseL10n.message(title) }
        if taskID.isEmpty && kind == "waiting_input" { return L("提示预览 · 需要你回答", "Preview · Input needed") }
        return title
    }
}

struct TaskAlertCard:View {
    let alert:TaskAlert
    var open:()->Void
    var dismiss:()->Void
    private var tint:Color {(alert.kind=="completed" || alert.kind=="reset") ? pulseMint:alert.kind=="waiting_input" ? .cyan:alert.kind=="failed" ? .red:.orange}
    var body:some View {
        HStack(alignment:.top,spacing:13) {
            Image(systemName:alert.symbol).font(.system(size:23,weight:.medium))
                .foregroundStyle(tint).frame(width:42,height:42)
                .background(tint.opacity(0.12),in:RoundedRectangle(cornerRadius:13))
            Button(action:open) {
                VStack(alignment:.leading,spacing:5) {
                    HStack {
                        Text(alert.heading).font(.system(size:11,weight:.semibold)).foregroundStyle(tint)
                        Spacer()
                        Text("CODEX PULSE").font(.system(size:8,weight:.medium,design:.monospaced)).tracking(1).foregroundStyle(.secondary)
                    }
                    Text(alert.displayTitle).font(.system(size:14,weight:.semibold)).foregroundStyle(.primary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text(alert.detail).font(.system(size:10)).foregroundStyle(.secondary).lineLimit(2)
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button(action:dismiss) {Image(systemName:"xmark").font(.system(size:9,weight:.bold)).frame(width:20,height:20)}
                .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(L("关闭提示", "Dismiss alert"))
        }.padding(17)
            .background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:22,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:22).strokeBorder(LinearGradient(colors:[tint.opacity(0.5),.white.opacity(0.15)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1))
            .shadow(color:tint.opacity(0.12),radius:18,y:5)
            .padding(12).frame(width:392)
            .accessibilityElement(children:.contain)
    }
}

final class TaskAlertPanel:NSPanel {
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
}

@MainActor final class TaskAlertAudio {
    private var tone:NSSound?
    @discardableResult func play(_ sound:ReminderSound)->Bool {
        tone?.stop()
        guard let path=sound.path else {tone=nil;return true}
        guard let next=NSSound(contentsOfFile:path,byReference:true) else {return false}
        tone=next;next.volume=0.4
        return next.play()
    }
}

@MainActor final class TaskNotificationController:NSObject,ObservableObject,UNUserNotificationCenterDelegate {
    @Published private var permission: UNAuthorizationStatus = .notDetermined
    @Published private var soundFailed = false
    var authorization: String {
        switch permission {
        case .authorized: return L("已允许", "Allowed")
        case .denied: return L("系统已关闭", "Off in macOS")
        case .provisional: return L("临时允许", "Provisional")
        default: return L("尚未授权", "Not yet allowed")
        }
    }
    var soundNotice: String? {
        soundFailed ? L("提示音未能播放，请检查声音输出设备。", "Couldn’t play the sound. Check the audio output device.") : nil
    }
    private var preferences=NotificationPreferences()
    private var policy=TaskAlertPolicy()
    private let enabled:Bool
    private var panels:[String:NSPanel]=[:]
    private var expirations:[String:DispatchWorkItem]=[:]
    private var alerts:[TaskAlert]=[]
    private var canPresent=false
    private var latestStatuses:[String:String]=[:]
    private var soundPolicy=TaskSoundPolicy()
    private let audio=TaskAlertAudio()
    private var openTask:(String)->Void
    var sidebarPreferences=DesktopPreferences()
    init(enabled:Bool,openTask:@escaping (String)->Void) {
        self.enabled=enabled;self.openTask=openTask;super.init()
        if enabled {UNUserNotificationCenter.current().delegate=self;refreshAuthorization()}
    }
    func configure(_ next:NotificationPreferences) {
        if preferences.cardsEnabled && !next.cardsEnabled {dismissAll()}
        if enabled && preferences.systemEnabled && !next.systemEnabled {
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        }
        preferences=next
    }
    func refreshAuthorization() {
        guard enabled else{return}
        UNUserNotificationCenter.current().getNotificationSettings{[weak self] settings in
            let status = settings.authorizationStatus
            Task { @MainActor in if self?.permission != status { self?.permission = status } }
        }
    }
    func requestAuthorization() {
        guard enabled else{return}
        UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound]){[weak self] _,_ in
            Task{@MainActor in self?.refreshAuthorization()}
        }
    }
    func previewSound(_ sound:ReminderSound) {
        soundFailed = !audio.play(sound)
    }
    func consume(_ snapshot:PulseSnapshot,running:Bool) {
        let events=snapshot.events.compactMap{event -> TaskAlert? in
            if event.kind == "reset",snapshot.quotaError == nil {
                return TaskAlert(id:"reset:\(event.at):\(event.message)",taskID:"",kind:"reset",at:event.at,title:event.message)
            }
            guard let id=event.id,let taskID=event.taskId,UUID(uuidString:taskID) != nil,
                  ["completed","waiting_approval","waiting_input","failed","interrupted"].contains(event.kind) else{return nil}
            if event.kind.hasPrefix("waiting_") && !snapshot.tasks.contains(where:{$0.id==taskID && $0.status==event.kind}) {return nil}
            return TaskAlert(id:id,taskID:taskID,kind:event.kind,at:event.at,title:event.message)
        }
        let next=policy.consume(events,now:Date().timeIntervalSince1970)
        latestStatuses=Dictionary(snapshot.tasks.map{($0.id,$0.status)},uniquingKeysWith:{_,new in new})
        canPresent=enabled && running && snapshot.taskError==nil && Date().timeIntervalSince1970-snapshot.generatedAt<30
        guard canPresent else{dismissAll();return}
        for alert in alerts {
            let status=snapshot.tasks.first{$0.id==alert.taskID}?.status
            if alert.resolved(taskStatus:status) {dismiss(alert.id)}
        }
        if let sound=preferences.soundCandidate(in:next),
           soundPolicy.consume(enabled:true,at:ProcessInfo.processInfo.systemUptime) {previewSound(sound)}
        for alert in next {
            if preferences.cardsEnabled {
                // PulseModel can consume its first snapshot while SwiftUI constructs
                // the StateObject. Create floating NSHostingViews after that graph update.
                DispatchQueue.main.async {[weak self] in
                    guard let self,self.canPresent,self.preferences.cardsEnabled,
                          !alert.resolved(taskStatus:self.latestStatuses[alert.taskID]) else{return}
                    self.present(alert)
                }
            }
            // macOS enforces permission; do not drop startup alerts before the async settings read completes.
            if preferences.systemEnabled {send(alert)}
        }
    }
    private func send(_ alert:TaskAlert) {
        let content=UNMutableNotificationContent()
        content.title=alert.heading;content.body=alert.displayTitle
        content.subtitle=alert.kind=="reset" ? L("服务端已确认额度重置", "The service confirmed the quota reset."):alert.kind=="completed" ? L("轮次结束，点击查看结果", "Turn complete. Click to review the result."):L("点击前往 Codex 处理", "Click to open in Codex.")
        content.threadIdentifier=alert.taskID;content.userInfo=["taskId":alert.taskID]
        // Pulse owns the short cue so cards can sound even when system banners
        // are suppressed. Keep this content silent to avoid a second playback.
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:alert.id,content:content,trigger:nil))
    }
    func present(_ alert:TaskAlert) {
        for previous in alerts where previous.taskID==alert.taskID {dismiss(previous.id)}
        while alerts.count>=3 {dismiss(alerts[0].id)}
        let panel=TaskAlertPanel(contentRect:NSRect(x:0,y:0,width:392,height:140),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false;panel.isOpaque=false;panel.backgroundColor = .clear
        panel.level = .floating;panel.hasShadow=false;panel.hidesOnDeactivate=false
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.isMovableByWindowBackground=false
        let view=NSHostingView(rootView:TaskAlertCard(alert:alert,open:{[weak self] in
            if UUID(uuidString:alert.taskID) != nil {self?.openTask(alert.taskID)}
            self?.dismiss(alert.id)
        },dismiss:{[weak self] in self?.dismiss(alert.id)}))
        let size=view.fittingSize
        panel.setContentSize(NSSize(width:392,height:max(128,size.height)));panel.contentView=view
        panels[alert.id]=panel;alerts.append(alert);positionPanels()
        let target=panel.frame
        let reduceMotion=NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !reduceMotion {
            panel.setFrame(target.offsetBy(dx:sidebarPreferences.sidebarSide == .left ? -28:28,dy:0),display:false);panel.alphaValue=0
        }
        panel.orderFrontRegardless()
        if !reduceMotion {
            NSAnimationContext.runAnimationGroup{context in
                context.duration=0.24;context.timingFunction=CAMediaTimingFunction(name:.easeOut)
                panel.animator().setFrame(target,display:true);panel.animator().alphaValue=1
            }
        }
        let expiry=DispatchWorkItem{[weak self] in MainActor.assumeIsolated{self?.dismiss(alert.id)}}
        expirations[alert.id]=expiry
        DispatchQueue.main.asyncAfter(deadline:.now()+(alert.kind.hasPrefix("waiting_") ? 18:9),execute:expiry)
    }
    private func positionPanels() {
        let screen=NSScreen.screens.first{SidebarController.screenID($0)==sidebarPreferences.sidebarScreenID} ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else{return}
        var top=screen.visibleFrame.maxY-18
        for alert in alerts.reversed() {
            guard let panel=panels[alert.id] else{continue}
            let x=sidebarPreferences.sidebarSide == .left ? screen.visibleFrame.minX+12:screen.visibleFrame.maxX-panel.frame.width-12
            panel.setFrameOrigin(NSPoint(x:x,y:top-panel.frame.height));top-=panel.frame.height+2
        }
    }
    func dismiss(_ id:String) {
        expirations.removeValue(forKey:id)?.cancel();panels.removeValue(forKey:id)?.close()
        alerts.removeAll{$0.id==id};positionPanels()
    }
    func dismissAll() {for id in Array(panels.keys) {dismiss(id)}}
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,withCompletionHandler completionHandler:@escaping ()->Void) {
        if let tid=response.notification.request.content.userInfo["taskId"] as? String,UUID(uuidString:tid) != nil {
            Task{@MainActor [weak self] in self?.openTask(tid)}
        }
        completionHandler()
    }
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler completionHandler:@escaping (UNNotificationPresentationOptions)->Void) {
        Task{@MainActor [weak self] in completionHandler(self?.preferences.systemEnabled == true ? [.banner,.list]:[])}
    }
}
