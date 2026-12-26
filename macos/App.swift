import SwiftUI
import AppKit
import WidgetKit

struct LowLightPreferences:Codable,Equatable {
    enum Scope:String,CaseIterable,Codable,Identifiable {
        case typing,all,selected
        var id:String {rawValue}
        var title:String {
            switch self {case .typing:return "打字区";case .all:return "全部可配置键";case .selected:return "所选分区"}
        }
    }
    enum Pattern:String,CaseIterable,Codable,Identifiable {
        case solid,horizontal,vertical
        var id:String {rawValue}
        var title:String {
            switch self {case .solid:return "单色";case .horizontal:return "横向渐变";case .vertical:return "纵向渐变"}
        }
    }
    var enabled=false
    var scope:Scope = .typing
    var zones=["letters","numbers","modifiers","space"]
    var pattern:Pattern = .solid
    var color="#FFD0A0",endColor="#ABCFFF"
    var brightness=0.12

    init(_ values:[String:Any]=[:]) {
        enabled=values["enabled"] as? Bool ?? false
        scope=Scope(rawValue:values["scope"] as? String ?? "") ?? .typing
        zones=values["zones"] as? [String] ?? zones
        pattern=Pattern(rawValue:values["pattern"] as? String ?? "") ?? .solid
        color=DesktopPalette.normalized(values["color"]) ?? color
        endColor=DesktopPalette.normalized(values["endColor"]) ?? endColor
        if let value=values["brightness"] as? Double,value.isFinite {brightness=max(0,min(1,value))}
    }

    var renderOptions:[String:Any] {
        ["enabled":enabled,"scope":scope.rawValue,"zones":zones,"pattern":pattern.rawValue,
         "color":color,"endColor":endColor,"brightness":brightness]
    }
}

struct LightPreferences: Codable, Equatable {
    var globalBrightness=1.0, quotaBrightness=1.0, logoBrightness=1.0, keypadBrightness=1.0, otherBrightness=1.0
    var ambientEnabled=false, ambientInputEnabled=false
    var ambientPreset="g-ladder", ambientPalette="glacier", ambientProfile="balanced"
    var ambientPeriod=12.0
    var ambientZones:[String:Double]=[:]
    var lowLight=LowLightPreferences()
    var cycleSeconds=12.0
    var otherColorEnabled=false
    var otherColor="#FFC284"
    var lowAlertEnabled=true
    var idleAfterSeconds=60.0, idleBrightness=0.5, sleepAfterSeconds=300.0
    var mode1="comet", mode2="wave", mode3="wave", mode4="ripple"
    init(_ values: [String:Any] = [:]) {
        func number(_ key:String,_ fallback:Double,_ minimum:Double=0,_ maximum:Double=1)->Double {
            guard let value=values[key] as? Double,value.isFinite else { return fallback }
            return max(minimum,min(maximum,value))
        }
        globalBrightness=number("globalBrightness",1);quotaBrightness=number("quotaBrightness",1)
        logoBrightness=number("logoBrightness",1);keypadBrightness=number("keypadBrightness",1);otherBrightness=number("otherBrightness",1)
        ambientEnabled=values["ambientEnabled"] as? Bool ?? false
        ambientInputEnabled=values["ambientInputEnabled"] as? Bool ?? false
        ambientPreset=values["ambientPreset"] as? String ?? "g-ladder"
        ambientPalette=values["ambientPalette"] as? String ?? "glacier"
        ambientProfile=values["ambientProfile"] as? String ?? "balanced"
        ambientPeriod=number("ambientPeriod",12,1,24)
        ambientZones=(values["ambientZones"] as? [String:Double] ?? [:]).filter{$0.value.isFinite}.mapValues{max(0,min(1,$0))}
        lowLight=LowLightPreferences(values["lowLight"] as? [String:Any] ?? [:])
        cycleSeconds=number("cycleSeconds",12,2,30)
        otherColorEnabled=values["otherColorEnabled"] as? Bool ?? false
        if let value=values["otherColor"] as? String,value.range(of:"^#[0-9A-Fa-f]{6}$",options:.regularExpression) != nil { otherColor=value.uppercased() }
        lowAlertEnabled=values["lowAlertEnabled"] as? Bool ?? true
        idleAfterSeconds=number("idleAfterSeconds",60,30,1800).rounded()
        idleBrightness=number("idleBrightness",0.5)
        sleepAfterSeconds=max(idleAfterSeconds+30,number("sleepAfterSeconds",300,60,7200).rounded())
        mode1=validStyle(values["mode1"],fallback:.comet);mode2=validStyle(values["mode2"],fallback:.wave)
        mode3=validStyle(values["mode3"],fallback:.wave);mode4=validStyle(values["mode4"],fallback:.ripple)
    }
    private func validStyle(_ value:Any?,fallback:RunningStyle)->String { RunningStyle(rawValue:value as? String ?? "")?.rawValue ?? fallback.rawValue }
    func style(_ count:Int)->RunningStyle { RunningStyle(rawValue:[mode1,mode2,mode3,mode4][max(0,min(3,count-1))]) ?? .wave }
    var dictionary: [String:Any] { (try? JSONSerialization.jsonObject(with:JSONEncoder().encode(self))) as? [String:Any] ?? [:] }
    var ambientColor: Color {
        let hex=UInt32(otherColor.dropFirst(),radix:16) ?? 0xFFC284
        return Color(.sRGB,red:Double((hex>>16)&255)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255,opacity:1)
    }
}

@MainActor
final class PulseModel: ObservableObject {
    private var currentSnapshot = PulseSnapshot.empty
    private var displayTime: PulseDisplayTime?
    var snapshot: PulseSnapshot {
        get { currentSnapshot }
        set {
            let clock = PulseDisplayTime(newValue, inventory: deviceInventory)
            var comparable = currentSnapshot
            comparable.generatedAt = newValue.generatedAt
            if displayTime != clock || comparable != newValue { objectWillChange.send() }
            currentSnapshot = newValue
            displayTime = clock
        }
    }
    @Published var running=false {
        didSet {
            guard running != oldValue else { return }
            statusBar?.update()
            if !running && deviceScanAt != nil { finishScan(nil) }
        }
    }
    @Published var resetBusy=false
    @Published var resetResult:QuotaResetResult?
    @Published var quotaRefreshRequestedAt:Double=0
    private var resetChild:Process?
    @Published var lighting=false
    @Published var previewScene:String?
    @Published var preferences=LightPreferences()
    @Published var menuBarPreferences=MenuBarPreferences()
    @Published var notificationPreferences=NotificationPreferences()
    @Published var quotaNotificationPreferences=QuotaNotificationPreferences()
    @Published var hookConnectionBusy=false
    @Published var hookNotice:String?
    private var hookChild:Process?
    @Published var error:String?
    @Published var configurationNotice:String?
    @Published var settingsCategory:SettingsCategory = .general
    @Published var desktopTab: DesktopSettingsTab = .sticky
    @Published var appearanceTab: AppearanceSettings.AppearanceTab = .looks
    @Published var route:WorkbenchRoute = .overview
    @Published var quotaSection: WorkbenchQuotaSection = .windows
    @Published var selectedQuotaID: String?
    @Published var resetRevealID: UUID?
    @Published var taskRequest: TaskNavigationRequest?
    @Published private(set) var savedLooks: [SavedLook] = []
    @Published private(set) var previousLook: DesktopPreferences?
    @Published var appearance:PulseAppearance = .system
    @Published var stickyPinned=false
    @Published var desktopPreferences=DesktopPreferences()
    @Published private(set) var keyboardProvider: KeyboardProvider = .ghub
    private var keyboardSelection: KeyboardSelection { KeyboardSelection(provider: keyboardProvider, key: selectedDeviceKey) }
    private var inventoryAfter: Double = 0
    private var storedInventory = DeviceInventory.empty
    var deviceInventory: DeviceInventory {
        get { storedInventory }
        set {
            guard newValue.matches(provider: keyboardProvider.rawValue, since: inventoryAfter) else { return }
            var comparable = storedInventory
            comparable.at = newValue.at
            if comparable != newValue || storedInventory.isStale() != newValue.isStale() { objectWillChange.send() }
            storedInventory = newValue
            if let requested = deviceScanAt, newValue.at >= requested, !newValue.isStale() {
                finishScan(newValue.status == "ready" ? (newValue.devices.isEmpty ? "未发现键盘" : "列表已更新") : nil)
            }
        }
    }
    @Published private(set) var deviceScanAt: Double?
    @Published private(set) var deviceScanNotice: String?
    @Published private(set) var directSampleBusy = false
    @Published private(set) var directSampleResult: KeyboardSampleOutcome?
    private var sampleProcess: Process?
    private var scanTimeout: Task<Void, Never>?
    @Published var selectedDeviceKey:String?
    let windows=PulseWindowCoordinator()
    private(set) var statusBar:PulseStatusBar?
    private(set) var sidebar:SidebarController?
    private(set) var stickyExpansion:StickyExpansionController?
    private(set) var reminders:TaskNotificationController?
    private var snapshotObserver:SnapshotObserver?
    private var child:Process?
    private var timer:Timer?
    private var lastReload=Date.distantPast
    private var settingsSave:Timer?
    private var pendingDesktop: [String:Any] = [:]
    private var desktopSave: DispatchWorkItem?
    private let sampleReader: PulseSampleReader
    private let sampleQueue = DispatchQueue(label: "local.qiushan.CodexPulse.samples", qos: .utility)
    private var refreshing = false
    private var refreshPending = false
    private var configStamp: PulseFileStamp?
    private var configLoaded = false
    private var receiptStamp: PulseFileStamp?
    private var receiptAccount: String?
    private var dataDirectory: URL { configuration.directory }
    private let configuration:PulseConfigurationStore
    private var lastConfig:[String:Any]=[:]
    private var monitoringAllowed=true
    var isPreview: Bool { !monitoringAllowed }
    private var monitoringRequested=false

    var isDirectKeyboard: Bool { keyboardProvider == .hidpp }
    var changingProvider: Bool { deviceScanAt != nil && deviceInventory.at == 0 && inventoryAfter > 0 }
    var selectedDevice: KeyboardDevice? { deviceInventory.devices.first { $0.key == selectedDeviceKey } }
    func canSelectDevice(_ device: KeyboardDevice) -> Bool {
        running && !directSampleBusy && deviceInventory.canSelect(device, provider: keyboardProvider.rawValue)
    }
    var deviceReady: Bool {
        guard let selectedDevice else { return false }
        return canSelectDevice(selectedDevice)
    }
    var keyboardStatusCurrent: Bool {
        snapshot.keyboard.connectionProvider == keyboardProvider.rawValue &&
            snapshot.generatedAt >= inventoryAfter && !snapshot.taskSampleStale
    }
    var keyboardStatusMessage: String {
        if directSampleBusy { return "正在试灯，结束后自动归还控制权…" }
        if !running { return "监控已暂停" }
        if changingProvider { return "正在切换连接方式…" }
        if keyboardStatusCurrent && snapshot.keyboard.status == "error" { return snapshot.keyboard.message }
        if deviceInventory.status != "ready" && deviceInventory.at > 0 { return deviceInventory.message }
        if !lighting && deviceInventory.activeKey != nil { return "正在归还灯光控制权…" }
        if !lighting { return "灯光联动已关闭" }
        if !deviceReady { return "等待设备连接" }
        if keyboardStatusCurrent && snapshot.keyboard.status == "stale" { return snapshot.keyboard.message }
        return lightingActive ? snapshot.keyboard.message : "已开启联动，等待键盘确认"
    }
    var lightingActive:Bool {lighting && deviceReady && deviceInventory.activeKey==selectedDeviceKey && snapshot.keyboard.status=="connected" && keyboardStatusCurrent}
    var inputRequested:Bool {running && lighting && deviceReady && deviceInventory.activeKey==selectedDeviceKey && (!isDirectKeyboard || lightingActive) && preferences.ambientEnabled && preferences.ambientInputEnabled && AmbientCatalog.shared.presets.first{$0.id==preferences.ambientPreset}?.category == "reactive"}

    init(startMonitoring:Bool=true,configurationDirectory:URL=PulsePaths.data) {
        configuration=PulseConfigurationStore(directory:configurationDirectory)
        sampleReader = PulseSampleReader(directory: configurationDirectory)
        monitoringAllowed=startMonitoring
        do {
            let backup=configurationDirectory.appendingPathComponent("keyboard-backup.json")
            let record=(try? Data(contentsOf:backup)).flatMap{try? JSONSerialization.jsonObject(with:$0)} as? [String:Any]
            lastConfig=try configuration.migrate(legacySignature:record?["signature"] as? String)
            applyConfig(lastConfig)
        } catch {configurationNotice=error.localizedDescription}
        if startMonitoring {
            timer=Timer.scheduledTimer(withTimeInterval:15,repeats:true){[weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
            timer?.tolerance=1
            start()
        }
        statusBar=PulseStatusBar(model:self)
        sidebar=SidebarController(model:self)
        stickyExpansion=StickyExpansionController(model:self)
        reminders=TaskNotificationController(enabled:startMonitoring,openTask:{[weak self] id in self?.openTaskID(id)})
        reminders?.configure(notificationPreferences)
        reminders?.sidebarPreferences = desktopPreferences
        sidebar?.configure(desktopPreferences)
        if startMonitoring {snapshotObserver=SnapshotObserver(directory:configurationDirectory){[weak self] in self?.refresh()}}
        refresh()
    }
    private func applyConfig(_ config: [String:Any]) {
        let selection = try? KeyboardSelection.read(config)
        let provider = selection?.provider ?? keyboardProvider
        if provider != keyboardProvider || selectedDeviceKey != selection?.key {
            settingsSave?.invalidate()
            settingsSave = nil
            previewScene = nil
            if provider != keyboardProvider {
                keyboardProvider = provider
                finishScan(nil)
                storedInventory = .empty
                let request = config["deviceScanRequest"] as? Double ?? 0
                inventoryAfter = request <= Date().timeIntervalSince1970 ? request : 0
            }
            selectedDeviceKey = selection?.key
            if monitoringAllowed { AmbientInput.shared.configure(false) }
        }
        let enabled = selection != nil && config["lighting"] as? Bool == true
        if lighting != enabled { lighting = enabled }
        if settingsSave == nil {
            let next = LightPreferences(config["lightSettings"] as? [String:Any] ?? [:])
            if preferences != next { preferences = next }
        }
        let menu = MenuBarPreferences(config["menuBarSettings"] as? [String:Any] ?? [:])
        if menu != menuBarPreferences { menuBarPreferences = menu; statusBar?.update() }
        let notifications = NotificationPreferences(config["notificationSettings"] as? [String:Any] ?? [:])
        if notificationPreferences != notifications {
            notificationPreferences = notifications
            reminders?.configure(notifications)
        }
        let quota = QuotaNotificationPreferences(config["quotaNotificationSettings"] as? [String:Any] ?? [:])
        if quotaNotificationPreferences != quota { quotaNotificationPreferences = quota }
        let settings = config["windowSettings"] as? [String:Any] ?? [:]
        let pinned = settings["stickyPinned"] as? Bool ?? false
        if pinned != stickyPinned { stickyPinned = pinned }
        let looks = SavedLook.read(config["savedLooks"])
        if savedLooks != looks { savedLooks = looks }
        let next = PulseAppearance(rawValue:config["appearance"] as? String ?? "") ?? .system
        if next != appearance {
            appearance = next
            NSApp.appearance = next == .system ? nil : NSAppearance(named: next == .dark ? .darkAqua : .aqua)
            sidebar?.applyAppearance()
            stickyExpansion?.synchronize(desktopPreferences)
        }
        applyDesktop(settings)
    }

    private func applyDesktop(_ stored: [String: Any]) {
        let next = DesktopPreferences(stored.merging(pendingDesktop) { _, preview in preview })
        guard next != desktopPreferences else { return }
        desktopPreferences = next
        reminders?.sidebarPreferences = next
        sidebar?.configure(next)
        stickyExpansion?.synchronize(next)
    }

    private func readConfigIfChanged() {
        let stamp = PulseFileStamp(configuration.file)
        guard !configLoaded || stamp != configStamp else { return }
        do {
            lastConfig = try configuration.read()
            configStamp = stamp
            configLoaded = true
            if configurationNotice != nil { configurationNotice = nil }
            applyConfig(lastConfig)
        } catch {
            configLoaded = false
            if configurationNotice != error.localizedDescription { configurationNotice = error.localizedDescription }
        }
    }

    @discardableResult private func updateConfig(_ change:(inout [String:Any])->Void)->Bool {
        do {lastConfig=try configuration.update(change);if configurationNotice != nil {configurationNotice=nil};return true}
        catch {configurationNotice=error.localizedDescription;return false}
    }
    func refresh() {
        guard monitoringAllowed else { accept(sampleReader.read()); return }
        // Never decode JSON or wait on another read on the main thread. Keep
        // one trailing read if a newer atomic replacement arrives in flight.
        if refreshing { refreshPending = true; return }
        refreshing = true
        sampleQueue.async { [weak self, sampleReader] in
            let sample = sampleReader.read()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.refreshing = false
                self.accept(sample)
                if self.refreshPending { self.refreshPending = false; self.refresh() }
            }
        }
    }

    private func accept(_ sample: PulseSampleReader.Sample) {
        readConfigIfChanged()
        if let next = sample.inventory, deviceInventory != next { deviceInventory = next }
        snapshot = sample.snapshot
        let active = monitoringRequested && (child?.isRunning ?? false)
        if running != active { running = active }
        readResetReceipt()
        reminders?.consume(snapshot, running: running)
        statusBar?.update()
        if monitoringAllowed { AmbientInput.shared.configure(inputRequested) }
        let scene: String?
        if let preview = lastConfig["preview"] as? [String:Any], let at = preview["startedAt"] as? Double,
           Date().timeIntervalSince1970 - at < (preview["duration"] as? Double ?? 8) {
            scene = preview["scene"] as? String
        } else { scene = nil }
        if previewScene != scene { previewScene = scene }
        if monitoringAllowed && Date().timeIntervalSince(lastReload)>300 {WidgetCenter.shared.reloadAllTimelines();lastReload=Date()}
    }

    func openTasks(_ filter: TaskStatusFilter = .all, selecting task: String? = nil, search: Bool = false, compare: Bool = false) {
        taskRequest = TaskNavigationRequest(filter: filter, selectedID: task, search: search, compare: compare)
        route = .tasks
    }

    func openQuota(_ section: WorkbenchQuotaSection, selectedID: String? = nil, revealReset: Bool = false) {
        self.selectedQuotaID = selectedID
        quotaSection = section
        resetRevealID = revealReset ? UUID() : nil
        route = .quota
    }

    var resetReady:Bool {
        let confirmedFresh = running && !snapshot.stale && (!((resetResult?.succeeded) ?? false) || snapshot.quotaAt >= (resetResult?.at ?? 0))
        return QuotaResetPolicy.canStart(accountKey:snapshot.accountKey,fresh:confirmedFresh,count:snapshot.resetCredits,busy:resetBusy,result:resetResult)
    }
    var pendingResetID:String? {resetResult?.pendingID(for:snapshot.accountKey)}
    private func readResetReceipt() {
        guard !resetBusy,let key=snapshot.accountKey,QuotaResetPolicy.validAccount(key) else{return}
        if let resetResult, resetResult.accountKey != key { self.resetResult = nil }
        let url=dataDirectory.appendingPathComponent("quota-reset-"+key+".json")
        let stamp = PulseFileStamp(url)
        guard receiptAccount != key || receiptStamp != stamp else { return }
        receiptAccount = key
        receiptStamp = stamp
        if let data=try? Data(contentsOf:url),let candidate=try? JSONDecoder().decode(QuotaResetResult.self,from:data),candidate.accountKey==key,
           candidate.uncertain || candidate.at >= (resetResult?.at ?? 0), candidate != resetResult {resetResult=candidate}
    }
    func requestQuotaRefresh() {
        guard monitoringAllowed, running else{return}
        let now=Date().timeIntervalSince1970
        do {
            let data=try JSONSerialization.data(withJSONObject:["at":now])
            try data.write(to:dataDirectory.appendingPathComponent("quota-refresh-request.json"),options:.atomic)
            quotaRefreshRequestedAt=now
        } catch {self.error="无法请求刷新额度"}
    }
    func useQuotaReset(accountKey:String,requestID:String) {
        guard !resetBusy else{return}
        func rejected(_ message:String) {resetResult=QuotaResetResult(requestID:requestID,accountKey:accountKey,state:"rejected",outcome:nil,message:message,at:Date().timeIntervalSince1970)}
        guard monitoringAllowed else {rejected("预览模式不会执行真实重置。");return}
        guard accountKey==snapshot.accountKey,resetReady else {rejected("账号或额度状态已变化，请刷新后重新确认。");return}
        if let pendingResetID,pendingResetID != requestID {rejected("请先确认上一次重置操作的结果。");readResetReceipt();return}
        let info=Bundle.main.infoDictionary ?? [:]
        guard let python=info["PulsePython"] as? String,let resources=Bundle.main.resourceURL else {rejected("缺少重置功能的运行配置。");return}
        let process=Process(),output=Pipe()
        process.executableURL=PulseRuntimePaths.resolve(python,resources:resources)
        process.currentDirectoryURL=resources.appendingPathComponent("backend")
        process.arguments=["-B","-m","codex_pulse.quota_reset","--data-dir",dataDirectory.path,"--request-id",requestID,"--expected-account-key",accountKey,"--confirmed"]
        process.standardOutput=output;process.standardError=FileHandle.nullDevice
        process.terminationHandler={[weak self] ended in
            let data=output.fileHandleForReading.readDataToEndOfFile()
            let result=try? JSONDecoder().decode(QuotaResetResult.self,from:data)
            Task { @MainActor in
                guard let self,self.resetChild === ended else{return}
                self.resetBusy=false;self.resetChild=nil
                self.resetResult=result ?? QuotaResetResult(requestID:requestID,accountKey:accountKey,state:"unknown",outcome:nil,message:"未取得操作结果，请沿用同一次请求确认。",at:Date().timeIntervalSince1970)
                self.receiptAccount=nil;self.readResetReceipt();self.requestQuotaRefresh()
            }
        }
        do {resetBusy=true;resetChild=process;try process.run()}
        catch {resetBusy=false;resetChild=nil;rejected("重置进程未能启动，未执行重置。");readResetReceipt()}
    }
    func presentWindow(_ id:String,using open:(String)->Void) {
        stickyExpansion?.dismiss()
        let revealHere = id == PulseWindowMode.sticky.rawValue && windows.hasMenuPlacement
        if revealHere && NSApp.isHidden { NSApp.unhideWithoutActivation() }
        if let mode=PulseWindowMode(rawValue:id) {windows.present(mode,open:open)} else {open(id)}
        // Activating a different workbench can switch Spaces before SwiftUI
        // attaches the requested sticky window. Let the menu reveal it in place.
        if !revealHere { NSApp.activate(ignoringOtherApps:true) }
    }
    func setStickyPinned(_ pinned: Bool) { saveDesktopSettings(["stickyPinned": pinned]) }

    func previewDesktopSettings(_ changes: [String:Any]) {
        pendingDesktop.merge(changes) { _, new in new }
        applyDesktop(lastConfig["windowSettings"] as? [String:Any] ?? [:])
        desktopSave?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.flushDesktopSettings() }
        desktopSave = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    @discardableResult func flushDesktopSettings() -> Bool {
        pendingDesktop.isEmpty || saveDesktopSettings([:])
    }

    @discardableResult func saveDesktopSettings(_ changes: [String:Any]) -> Bool {
        desktopSave?.cancel()
        desktopSave = nil
        let merged = pendingDesktop.merging(changes) { _, latest in latest }
        pendingDesktop.removeAll()
        do {
            lastConfig = try configuration.saveWindowSettings(merged)
            applyConfig(lastConfig)
            if configurationNotice != nil { configurationNotice = nil }
            return true
        } catch {
            applyDesktop(lastConfig["windowSettings"] as? [String:Any] ?? [:])
            configurationNotice = error.localizedDescription
            return false
        }
    }

    func applyLook(_ changes: [String:Any]) {
        let original = desktopPreferences
        if saveDesktopSettings(changes) && original != desktopPreferences { previousLook = original }
    }

    func undoLook() {
        guard let previousLook else { return }
        if saveDesktopSettings(previousLook.appearanceValues) { self.previousLook = nil }
    }

    @discardableResult func saveLook(named name: String, replacing id: String? = nil) -> Bool {
        guard flushDesktopSettings() else { return false }
        let look = SavedLook(name: name, preferences: desktopPreferences, id: id ?? UUID().uuidString)
        guard !look.name.isEmpty else { return false }
        do {
            lastConfig = try configuration.saveLook(look, replacing: id)
            applyConfig(lastConfig)
            configurationNotice = nil
            return true
        } catch { configurationNotice = error.localizedDescription; return false }
    }

    func setStickySize(_ size:StickySize) {saveDesktopSettings(["stickySize":size.rawValue])}
    func setMiniDiameter(_ value:Double) {saveDesktopSettings(["miniDiameter":MiniRingSizing.normalized(value)])}
    func setMiniClickAction(_ action:MiniRingClickAction) {saveDesktopSettings(["miniClickAction":action.rawValue])}
    func toggleSidebar() {saveDesktopSettings(["sidebarEnabled":!desktopPreferences.sidebarEnabled])}
    func setAppearance(_ next:PulseAppearance) {
        if updateConfig({$0["appearance"]=next.rawValue}) {applyConfig(lastConfig)}
    }
    func setKeyboardProvider(_ next: KeyboardProvider) {
        guard next != keyboardProvider, !changingProvider, !directSampleBusy else { return }
        let now = Date().timeIntervalSince1970
        do {
            lastConfig = try configuration.switchProvider(next, expected: keyboardSelection,
                pending: settingsSave == nil ? nil : preferences.dictionary, at: now)
            applyConfig(lastConfig)
            configurationNotice = nil
            directSampleResult = nil
            error = nil
            if running && !isPreview { beginScan(at: now) }
        } catch { configurationNotice = error.localizedDescription }
    }

    func selectDevice(_ device:KeyboardDevice) {
        guard canSelectDevice(device) else {error="该设备当前不可用于联动，请刷新设备列表。";return}
        do {
            lastConfig=try configuration.selectDevice(device.key,defaults:LightPreferences().dictionary,
                expected: keyboardSelection, pending: settingsSave == nil ? nil : preferences.dictionary)
            directSampleResult = nil
            applyConfig(lastConfig);configurationNotice=nil;previewScene=nil;error=nil
        } catch {configurationNotice=error.localizedDescription}
    }
    var canSampleDirect: Bool {
        guard isDirectKeyboard, deviceScanAt == nil, let device = selectedDevice, canSelectDevice(device),
              directSampleResult == nil || directSampleResult == .released else { return false }
        return deviceInventory.canSample(device, selected: selectedDeviceKey, lighting: lighting, preview: isPreview)
    }

    func sampleDirect() {
        guard canSampleDirect, let key = selectedDeviceKey else { return }
        do {
            let config = try configuration.read()
            guard try KeyboardSelection.read(config) == keyboardSelection,
                  config["lighting"] as? Bool == false else {
                directSampleResult = .refused
                return
            }
            let entries = try FileManager.default.contentsOfDirectory(atPath: PulsePaths.data.path)
            guard Set(entries).isDisjoint(with: ["keyboard-backup.json", "keyboard.lock", "hidpp-session.json"]) else {
                directSampleResult = .pending
                return
            }
        } catch {
            directSampleResult = .pending
            return
        }
        let process = Process(), output = Pipe()
        process.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/PulseHID")
        process.arguments = ["sample", key]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] ended in
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let result = KeyboardSampleOutcome(status: ended.terminationStatus, output: String(decoding: data, as: UTF8.self))
            Task { @MainActor in
                guard let self, self.sampleProcess === ended else { return }
                self.sampleProcess = nil
                self.directSampleBusy = false
                self.directSampleResult = result
            }
        }
        directSampleResult = nil
        sampleProcess = process
        directSampleBusy = true
        do { try process.run() }
        catch {
            sampleProcess = nil
            directSampleBusy = false
            directSampleResult = .unavailable
        }
    }
    func rescanDevices() {
        guard running, deviceScanAt == nil, !directSampleBusy else { return }
        guard !isPreview else { deviceScanNotice = "示例模式不会连接真实键盘。"; return }
        let now = Date().timeIntervalSince1970
        guard updateConfig({ $0["deviceScanRequest"] = now }) else { return }
        directSampleResult = nil
        beginScan(at: now)
    }
    private func beginScan(at now: Double) {
        scanTimeout?.cancel()
        deviceScanAt = now
        deviceScanNotice = nil
        scanTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            guard let self, self.deviceScanAt == now else { return }
            self.finishScan(self.isDirectKeyboard ? "设备列表未更新。请检查接收器，唤醒键盘后重试。" : "设备列表未更新。请检查 G HUB 后重试。")
        }
    }

    private func finishScan(_ note: String?) {
        scanTimeout?.cancel()
        scanTimeout = nil
        deviceScanAt = nil
        deviceScanNotice = note
    }
    func openTask(_ task:PulseTask) {
        guard !isPreview else { error = "示例会话仅供预览。"; return }
        guard let url=WorkbenchTasks.taskURL(for:task),NSWorkspace.shared.urlForApplication(toOpen:url) != nil else {error="未找到可打开该任务的 Codex 应用。";return}
        if !NSWorkspace.shared.open(url) {error="无法打开 Codex 任务，请检查 Codex 是否已安装。"}
    }
    func openTaskID(_ id:String) {
        openTask(snapshot.tasks.first{$0.id==id} ?? PulseTask(id:id,title:"任务",status:"unknown",at:0))
    }
    func saveNotificationPreferences(_ changes:[String:Any]) {
        if updateConfig({config in
            var values=config["notificationSettings"] as? [String:Any] ?? [:]
            changes.forEach{values[$0.key]=$0.value};config["notificationSettings"]=values
        }) {applyConfig(lastConfig)}
    }
    @discardableResult func saveQuotaNotificationSettings(_ values:[String:Any])->Bool {
        let saved=updateConfig {$0["quotaNotificationSettings"]=values}
        if saved {applyConfig(lastConfig)}
        return saved
    }
    func connectTaskSignals() {
        guard monitoringAllowed,!hookConnectionBusy,let resources=Bundle.main.resourceURL,
              let python=Bundle.main.infoDictionary?["PulsePython"] as? String else{return}
        let child=Process(),output=Pipe()
        child.executableURL=PulseRuntimePaths.resolve(python,resources:resources)
        child.currentDirectoryURL=resources.appendingPathComponent("backend")
        child.arguments=["-B","-m","codex_pulse.attention","--configure","--confirmed","--data-dir",dataDirectory.path]
        child.standardOutput=output;child.standardError=FileHandle.nullDevice
        child.terminationHandler={[weak self] process in
            let data=output.fileHandleForReading.readDataToEndOfFile()
            let result=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any]
            let configured=process.terminationStatus==0 && result?["configured"] as? Bool == true
            Task{@MainActor in
                self?.hookConnectionBusy=false;self?.hookChild=nil
                self?.hookNotice=configured ? "已添加提醒连接。请在 Codex 的 Hooks 中审阅并信任，再开始新轮次。":"连接未完成，请检查 Codex 的 hooks.json 配置。"
            }
        }
        do {hookConnectionBusy=true;hookChild=child;try child.run()}
        catch {hookConnectionBusy=false;hookChild=nil;hookNotice="无法启动提醒连接。"}
    }
    func saveLighting(_ enabled:Bool) {
        guard !enabled || !directSampleBusy else { return }
        guard !enabled || (deviceReady && selectedDeviceKey != nil && !changingProvider) else {route = .devices;error="请先选择已连接且支持的键盘。";return}
        if enabled && settingsSave != nil && !flushSettings() { return }
        do {
            lastConfig = try configuration.updateKeyboard(expected: keyboardSelection) { config, _ in
                config["lighting"] = enabled
                config.removeValue(forKey: "preview")
            }
            applyConfig(lastConfig)
            configurationNotice = nil
            previewScene = nil
            directSampleResult = nil
            if monitoringAllowed {AmbientInput.shared.configure(inputRequested)}
        } catch { configurationNotice = error.localizedDescription }
    }
    func setMenuBarStyle(_ style: MenuBarIconStyle) { saveMenuBar("style", value: style.rawValue) }
    func setMenuBarText(_ text: MenuBarText) { saveMenuBar("text", value: text.rawValue) }
    private func saveMenuBar(_ key: String, value: String) {
        if updateConfig({ config in
            var settings = config["menuBarSettings"] as? [String: Any] ?? [:]
            settings[key] = value
            config["menuBarSettings"] = settings
        }) { applyConfig(lastConfig) }
    }
    func setPreference<T>(_ path:WritableKeyPath<LightPreferences,T>,_ value:T) {
        updateLightPreferences { $0[keyPath:path] = value }
    }
    func selectPreset(_ preset: AmbientPreset) {
        updateLightPreferences {
            $0.ambientPreset = preset.id
            $0.ambientPalette = preset.palette
            $0.ambientProfile = preset.profile
            $0.ambientPeriod = preset.period
            $0.ambientZones = [:]
        }
    }
    func updateLightPreferences(_ change: (inout LightPreferences) -> Void) {
        var next = preferences
        change(&next)
        next.sleepAfterSeconds = max(next.sleepAfterSeconds, next.idleAfterSeconds + 30)
        guard preferences != next else { return }
        preferences = next
        settingsSave?.invalidate()
        settingsSave=Timer.scheduledTimer(withTimeInterval:0.25,repeats:false){[weak self] timer in
            MainActor.assumeIsolated {
                guard let self, timer === self.settingsSave else { return }
                self.flushSettings()
            }
        }
    }
    @discardableResult func flushSettings()->Bool {
        settingsSave?.invalidate();settingsSave=nil
        do {
            lastConfig=try configuration.saveLightSettings(preferences.dictionary, expected: keyboardSelection);configurationNotice=nil
            if monitoringAllowed {AmbientInput.shared.configure(inputRequested)}
            return true
        } catch {
            configurationNotice=error.localizedDescription
            preferences=LightPreferences(lastConfig["lightSettings"] as? [String:Any] ?? [:]);return false
        }
    }
    func setAmbientColor(_ color:Color) {
        guard let rgb=NSColor(color).usingColorSpace(.sRGB) else{return}
        let value=String(format:"#%02X%02X%02X",Int((rgb.redComponent*255).rounded()),Int((rgb.greenComponent*255).rounded()),Int((rgb.blueComponent*255).rounded()))
        setPreference(\.otherColor,value)
    }
    func resetLightPreferences(){preferences=LightPreferences();flushSettings()}
    func setStyle(_ count:Int,_ style:RunningStyle) {
        switch count {case 1:setPreference(\.mode1,style.rawValue);case 2:setPreference(\.mode2,style.rawValue);case 3:setPreference(\.mode3,style.rawValue);default:setPreference(\.mode4,style.rawValue)}
    }
    func preview(_ scene:String,taskCount:Int=1) {
        guard running && lightingActive, settingsSave == nil || flushSettings() else{return}
        do {
            lastConfig = try configuration.updateKeyboard(expected: keyboardSelection) { config, _ in
                guard config["lighting"] as? Bool == true else { throw PulseConfigurationStore.Failure.keyboardChanged }
                config["preview"] = ["scene":scene,"startedAt":Date().timeIntervalSince1970,"taskCount":taskCount,
                                     "duration":scene=="running" ? preferences.cycleSeconds+2:scene=="brightness-test" ? 5:8]
            }
            configurationNotice = nil
            previewScene = scene
        } catch { configurationNotice = error.localizedDescription }
    }
    func stopPreview() {
        do {
            lastConfig = try configuration.updateKeyboard(expected: keyboardSelection) { config, _ in config.removeValue(forKey: "preview") }
            previewScene = nil
            configurationNotice = nil
        } catch { configurationNotice = error.localizedDescription }
    }
    func start() {
        guard monitoringAllowed,child?.isRunning != true else { return }
        let info = Bundle.main.infoDictionary ?? [:]
        guard let python = info["PulsePython"] as? String, let resources = Bundle.main.resourceURL else { error = "缺少后台运行配置";return }
        let process = Process()
        process.executableURL = PulseRuntimePaths.resolve(python, resources: resources)
        process.currentDirectoryURL = resources.appendingPathComponent("backend")
        var args = ["-B","-m","codex_pulse.monitor","--parent",String(getpid()),"--data-dir",dataDirectory.path]
        if let configured=info["PulseAntigravityCLI"] as? String {
            let executable=PulseRuntimePaths.resolve(configured,resources:resources).standardizedFileURL.path
            if FileManager.default.isExecutableFile(atPath:executable) {args += ["--antigravity-cli",executable]}
        }
        if let node = info["PulseNode"] as? String { args += ["--node",PulseRuntimePaths.resolve(node, resources: resources).path] }
        process.arguments = args
        process.terminationHandler = { [weak self] ended in
            Task { @MainActor in
                guard let self, self.child === ended else { return }
                self.running = false
                AmbientInput.shared.configure(false)
                if ended.terminationStatus != 0 && ended.terminationReason == .exit {
                    self.error = ended.terminationStatus == 75 ? "监控仍被其他进程占用，请稍后重试；详情见设置的“隐私与诊断”。":"监控后台已退出（代码 \(ended.terminationStatus)），请在设置的“隐私与诊断”中查看日志"
                }
            }
        }
        let log = dataDirectory.appendingPathComponent("monitor.log")
        if !FileManager.default.fileExists(atPath:log.path) { FileManager.default.createFile(atPath:log.path,contents:nil) }
        if let handle = try? FileHandle(forWritingTo:log) {
            _ = try? handle.seekToEnd()
            let marker="[\(ISO8601DateFormatter().string(from:Date()))] 启动监控，应用 PID \(getpid())\n"
            try? handle.write(contentsOf:Data(marker.utf8))
            process.standardOutput=handle;process.standardError=handle
        }
        do { try process.run();child=process;monitoringRequested=true;running=true;error=nil }
        catch { self.error = "后台启动失败：\(error.localizedDescription)" }
    }
    func stop() {
        if sampleProcess?.isRunning == true { sampleProcess?.terminate() }
        flushDesktopSettings()
        monitoringRequested = false
        running = false
        reminders?.dismissAll()
        guard monitoringAllowed else { return }
        AmbientInput.shared.configure(false)
        if settingsSave != nil { flushSettings() }
        if previewScene != nil || lastConfig["preview"] != nil { stopPreview() }
        child?.terminate()
    }
    func quit(){stop();NSApp.terminate(nil)}
}

struct Dashboard:View {
    let model: PulseModel
    var body: some View { WorkbenchShell(model: model) }
}

@main
struct CodexPulseApp: App {
    @NSApplicationDelegateAdaptor(PulseApplicationDelegate.self) private var appDelegate
    @StateObject private var model = PulseModel()
    @StateObject private var initialWindow = InitialWindowGate()
    @Environment(\.openWindow) private var openWindow
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        Window("Codex Pulse",id:"dashboard") {
            PulseDashboardWindow(model:model)
                .onAppear { initialWindow.didPresent() }
                .onOpenURL { _ in NSApp.activate(ignoringOtherApps:true) }
        }
            .defaultSize(width:1280,height:820)
            .onChange(of: phase, initial: true) { _, _ in
                if appDelegate.reopen == nil {
                    appDelegate.reopen = {
                        model.statusBar?.openWindow?((model.windows.selected ?? .dashboard).rawValue)
                    }
                }
                initialWindow.schedule { openWindow(id: "dashboard") }
            }
        Window("Codex Pulse 便签",id:"sticky") {
            StickyDashboard(model:model).onAppear { initialWindow.didPresent() }
        }.defaultSize(width:StickySize.standard.contentSize.width,height:StickySize.standard.contentSize.height)
            .windowResizability(.contentSize)
        Window("Codex Pulse 设置",id:"settings") {
            PulseSettings(model:model).preferredColorScheme(model.appearance.preferredScheme)
                .onAppear { initialWindow.didPresent() }
        }
        .defaultSize(width: 920, height: 700)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing:.appTermination) {Button("退出 Codex Pulse"){model.quit()}.keyboardShortcut("q",modifiers:.command)}
            CommandGroup(after:.windowArrangement) {
                Button("打开便签模式"){model.statusBar?.openWindow?("sticky")}.keyboardShortcut("m",modifiers:[.command,.shift])
                Button(model.desktopPreferences.sidebarEnabled ? "关闭屏幕侧边栏":"开启屏幕侧边栏"){model.toggleSidebar()}
                    .keyboardShortcut("b",modifiers:[.command,.shift])
            }
            CommandGroup(after:.appSettings) {
                Button("设置…") {model.statusBar?.openWindow?("settings")}.keyboardShortcut(",",modifiers:.command)
            }
        }
    }
}

struct PulseDashboardWindow: View {
    @Environment(\.openWindow) private var openWindow
    let model: PulseModel
    var body: some View {
        Dashboard(model:model).background(WindowModeRegistration(mode:.dashboard,coordinator:model.windows).allowsHitTesting(false).accessibilityHidden(true)).onAppear {
            model.statusBar?.openWindow = { id in model.presentWindow(id,using:{openWindow(id:$0)}) }
            model.sidebar?.start()
        }
    }
}

@MainActor
final class PulseStatusBar: NSObject {
    private weak var model: PulseModel?
    private let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    var openWindow: ((String)->Void)?
    private var displayedStyle: MenuBarIconStyle?
    private var displayedQuota: MenuBarQuota?
    private var displayedSummary: String?
    private var displayedText: String?
    init(model: PulseModel) {
        self.model=model
        super.init()
        item.button?.target=self
        item.button?.action=#selector(showMenu)
        item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        update()
    }
    func update() {
        guard let model else { return }
        let style = model.menuBarPreferences.style
        let quota = MenuBarQuota(remaining: model.snapshot.primary?.remaining, stale: !model.running || model.snapshot.stale)
        if style != displayedStyle || (style == .waveformQuota && quota != displayedQuota) {
            item.button?.image = MenuBarIcon.image(style: style, quota: quota)
            displayedStyle = style
            displayedQuota = quota
        }
        let current = model.running && !model.snapshot.taskSampleStale && model.snapshot.taskError == nil
        let active = current ? model.snapshot.activeCount : nil
        let attention = current ? model.snapshot.tasks.filter(TaskStatusFilter.attention.matches).count : nil
        let text = model.menuBarPreferences.text.label(quota: quota, active: active, attention: attention)
        if text != displayedText {
            displayedText = text
            item.button?.imagePosition = text.isEmpty ? .imageOnly : .imageLeading
            item.button?.attributedTitle = NSAttributedString(string: text.isEmpty ? "" : " " + text, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            ])
        }
        let tasks = current ? " · \(active ?? 0) 运行中 · \(attention ?? 0) 需要关注" : " · 任务待更新"
        let summary = model.running ? quota.summary + tasks : "监控已暂停"
        guard displayedSummary != summary else { return }
        displayedSummary = summary
        item.button?.toolTip = "Codex Pulse · " + summary
        item.button?.setAccessibilityLabel("Codex Pulse · " + summary)
    }

    func makeMenu(on display: PulseMenuDisplay? = nil) -> NSMenu {
        let menu = NSMenu()
        guard let model else { return menu }
        func add(_ title: String, _ action: Selector, _ symbol: String, to target: NSMenu? = nil) {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.representedObject = display?.id
            entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            (target ?? menu).addItem(entry)
        }
        let quota = MenuBarQuota(remaining: model.snapshot.primary?.remaining, stale: !model.running || model.snapshot.stale)
        let current = model.running && !model.snapshot.taskSampleStale && model.snapshot.taskError == nil
        let attention = model.snapshot.tasks.filter(TaskStatusFilter.attention.matches).count
        let summary = !model.running ? "监控已暂停" : quota.summary
        add(summary + "  ·  查看额度", #selector(showQuota), "gauge.with.dots.needle.67percent")
        if current && attention > 0 {
            add("\(attention) 个会话需要关注", #selector(showAttention), "bell.badge")
        }
        add(current ? "任务  ·  \(model.snapshot.activeCount) 运行中" : "查看任务", #selector(showTasks), "list.bullet.rectangle")
        menu.addItem(.separator())
        add("打开 Codex Pulse", #selector(showDashboard), "macwindow")
        add(display == nil ? "打开便签模式" : "在此屏打开便签", #selector(showSticky(_:)), "rectangle.on.rectangle")
        if let display, let sidebar = model.sidebar, !sidebar.isPresented(on: display.id) {
            add(model.desktopPreferences.sidebarEnabled ? "将侧边栏移至此屏" : "在此屏开启侧边栏",
                #selector(showSidebar(_:)), "sidebar.right")
        } else {
            add(model.desktopPreferences.sidebarEnabled ? "关闭屏幕侧边栏" : "开启屏幕侧边栏", #selector(toggleSidebar), "sidebar.right")
        }
        add(model.lighting ? "关闭键盘状态灯" : "开启键盘状态灯", #selector(toggleLighting), "keyboard")
        menu.addItem(.separator())
        add("外观与布局…", #selector(showAppearance), "paintpalette")
        add("设置…", #selector(showSettings), "gearshape")
        let links = NSMenuItem(title: "相关链接", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        add("OpenAI 服务状态", #selector(openOpenAIStatus), "arrow.up.right", to: submenu)
        add("Tibo 的 X 主页", #selector(openTibo), "arrow.up.right", to: submenu)
        links.submenu = submenu
        links.image = NSImage(systemSymbolName: "link", accessibilityDescription: nil)
        if !model.isPreview { menu.addItem(links) }
        menu.addItem(.separator())
        add("隐藏 Codex Pulse", #selector(hideApplication), "eye.slash")
        add("退出", #selector(quit), "power")
        return menu
    }
    @objc private func showMenu() {
        let screens = PulseMenuDisplay.connected
        let source = PulseMenuDisplay.at(NSEvent.mouseLocation, in: screens)
            ?? item.button?.window?.screen.flatMap { PulseMenuDisplay.current(PulseMenuDisplay.displayID($0)) }
        update()
        item.menu = makeMenu(on: source)
        item.button?.performClick(nil)
        item.menu = nil
    }
    @objc private func showQuota() { model?.openQuota(.windows); showDashboard() }
    @objc private func showTasks() { model?.openTasks(); showDashboard() }
    @objc private func showAttention() { model?.openTasks(.attention); showDashboard() }
    @objc private func showAppearance() { model?.settingsCategory = .appearance; showSettings() }
    @objc private func hideApplication(){NSApp.hide(nil)}
    @objc private func showSticky(_ sender: NSMenuItem) {
        guard let model, let openWindow else {return}
        if let screen = PulseMenuDisplay.current(sender.representedObject as? String) {
            let prefs = model.desktopPreferences
            let point = DesktopPlacement.point(x: prefs.stickyPositionX, y: prefs.stickyPositionY, in: screen.visible)
            model.windows.placeFromMenu(on: screen, preferredCenter: point, size: prefs.stickyContentSize)
        }
        openWindow("sticky")
    }
    @objc private func showSidebar(_ sender: NSMenuItem) {
        guard let display = PulseMenuDisplay.current(sender.representedObject as? String) else { return }
        model?.sidebar?.revealFromMenu(on: display.id)
    }
    @objc private func toggleSidebar(){model?.toggleSidebar()}
    @objc private func showDashboard() { openWindow?("dashboard") }
    @objc private func showSettings() { openWindow?("settings") }
    @objc private func openTibo() {
        if !NSWorkspace.shared.open(URL(string:"https://x.com/thsottiaux")!) {
            model?.error="无法打开浏览器，请检查默认浏览器设置"
            openWindow?("dashboard")
        }
    }
    @objc private func openOpenAIStatus() {
        if !NSWorkspace.shared.open(URL(string:"https://status.openai.com")!) {
            model?.error="无法打开浏览器，请检查默认浏览器设置";openWindow?("dashboard")
        }
    }
    @objc private func toggleLighting() { if let model { model.saveLighting(!model.lighting) } }
    @objc private func quit() { model?.quit() }
}

struct InputAttentionNotice:View {
    @ObservedObject var model:PulseModel
    @ObservedObject private var input=AmbientInput.shared
    @Environment(\.openWindow) private var openWindow
    var body:some View {
        if model.running && model.lighting && model.preferences.ambientEnabled && model.preferences.ambientInputEnabled &&
            ["permission_required","signature_changed_denied","listener_failed"].contains(input.assessment.code) {
            HStack {
                Label("按键交互需要处理",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                Spacer()
                Button("查看设置") {model.settingsCategory = .input;openWindow(id:"settings")}
                    .buttonStyle(.bordered).controlSize(.small)
            }
            .font(.callout)
            .padding(.horizontal,14).padding(.vertical,10)
            .background(Color.orange.opacity(0.08),in:RoundedRectangle(cornerRadius:9))
            .padding(.top,24)
        }
    }
}

enum SettingsCategory: String, CaseIterable, Identifiable {
    case general="通用", appearance="外观与布局", desktop="便签与侧边栏", reminders="提醒与通知", input="隐私与诊断", widgets="小组件"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintpalette"
        case .reminders: return "bell.badge"
        case .desktop: return "sidebar.right"
        case .input: return "checkmark.shield"
        case .widgets: return "square.grid.2x2"
        }
    }
}

struct PulseSettings: View {
    @AppStorage("showInDock") private var showInDock=true
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var model: PulseModel
    private var category:SettingsCategory {model.settingsCategory}
    private var theme: PulseStyle { model.desktopPreferences.style }
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text("设置").font(.title2.bold()).padding(.horizontal, 10).padding(.bottom, 18)
                ForEach(SettingsCategory.allCases) { item in
                    Button { model.settingsCategory = item } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.icon).frame(width: 20)
                            Text(item.rawValue).fontWeight(category == item ? .semibold : .regular)
                            Spacer(minLength: 0)
                        }.frame(maxWidth: .infinity, minHeight: 38, alignment: .leading).padding(.horizontal, 10)
                            .foregroundStyle(category == item ? theme.accent : .primary)
                            .background(category == item ? theme.accent.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 10))
                    }.buttonStyle(WorkbenchRowButtonStyle())
                        .accessibilityAddTraits(category == item ? .isSelected : [])
                }
                Spacer()
            }.padding(.horizontal, 10).padding(.vertical, 22).frame(width: 182)
                .modifier(PulseNavigationSurface()).padding(.vertical, 12).padding(.leading, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(category.rawValue).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    if let notice = model.configurationNotice {
                        WorkbenchNotice(message: notice, symbol: "exclamationmark.triangle")
                    }
                    switch category {
                    case .general: generalSettings.workbenchCard()
                    case .appearance: AppearanceSettings(model: model)
                    case .desktop: DesktopSurfaceSettings(model: model)
                    case .reminders:
                        if let reminders = model.reminders {
                            TaskReminderSettings(model: model, reminders: reminders).workbenchCard()
                        }
                        QuotaNotificationSettings(model: model).workbenchCard()
                    case .input: diagnosticSettings
                    case .widgets: widgetSettings.workbenchCard()
                    }
                }.padding(24).frame(maxWidth: 850, alignment: .leading).frame(maxWidth: .infinity)
            }.id(category)
        }.frame(minWidth: 830, idealWidth: 920, minHeight: 550, idealHeight: 700)
            .background { PulseBackdrop().ignoresSafeArea(.container, edges: .top) }
            .desktopAppearance(model.desktopPreferences)
            .tint(theme.accent)
            .preferredColorScheme(model.appearance.preferredScheme)
            .onAppear {
                model.statusBar?.openWindow = { id in model.presentWindow(id, using: { openWindow(id: $0) }) }
                model.sidebar?.start()
            }
            .onDisappear { model.flushDesktopSettings() }
    }
    private var generalSettings: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Dock 与菜单栏").font(.headline)
            Toggle("在 Dock 中显示",isOn:$showInDock)
                .onChange(of:showInDock) { _,visible in PulseApplicationDelegate.applyDockVisibility(visible) }
                .help("关闭后仍可从菜单栏打开窗口，后台监控继续运行。")
            Divider()
            Text("应用外观").font(.headline)
            Picker("配色",selection:Binding(get:{model.appearance},set:{model.setAppearance($0)})) {
                ForEach(PulseAppearance.allCases) {Text($0.title).tag($0)}
            }.pickerStyle(.segmented)
            Divider()
            HStack {
                Text("菜单栏外观").font(.headline)
                PulseInfo(title:"菜单栏外观",message:"半环表示主额度窗口中的最低剩余值；数据待更新时显示虚线。")
            }
            ForEach(MenuBarIconStyle.allCases,id:\.rawValue) { style in
                Button { model.setMenuBarStyle(style) } label: {
                    HStack(spacing:14) {
                        Image(nsImage:MenuBarIcon.image(style:style,quota:MenuBarQuota(remaining:65,stale:false))).frame(width:30)
                        Text(style.title)
                        Spacer()
                        Image(systemName:model.menuBarPreferences.style == style ? "checkmark.circle.fill":"circle")
                            .foregroundStyle(model.menuBarPreferences.style == style ? theme.accent:.secondary)
                    }.padding(12).background(Color.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(model.menuBarPreferences.style == style ? .isSelected:[])
            }
            Picker("图标旁的文字", selection: Binding(get: { model.menuBarPreferences.text }, set: { model.setMenuBarText($0) })) {
                ForEach(MenuBarText.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            if model.menuBarPreferences.text != .none {
                HStack(spacing: 10) {
                    Text("示例").foregroundStyle(.secondary)
                    Image(nsImage: MenuBarIcon.image(style: model.menuBarPreferences.style, quota: MenuBarQuota(remaining: 65, stale: false)))
                    Text(model.menuBarPreferences.text.label(quota: MenuBarQuota(remaining: 65, stale: false), active: 3, attention: 1))
                        .monospacedDigit()
                    if model.menuBarPreferences.text != .remaining {
                        Text("▶ 运行中  ·  ! 需要关注").foregroundStyle(.secondary)
                    }
                }.font(.callout)
            }
            Divider()
            HStack {
                Text("后台监控").font(.headline)
                PulseInfo(title:"后台监控",message:"运行任务时每 15 秒读取额度，空闲时每 120 秒读取；任务变化与手动刷新会触发补读。关闭窗口后继续运行，退出应用后停止。")
            }
            HStack {
                Label(model.running ? "监控运行中":"监控已暂停",systemImage:"waveform.path")
                Spacer()
                Button(model.running ? "暂停监控":"启动监控") {
                    if model.isPreview { model.running.toggle() }
                    else { model.running ? model.stop() : model.start() }
                }
            }
            Divider()
            Stepper("连续同步失败 \(Int(model.desktopPreferences.quotaGraceMinutes)) 分钟后提示",
                    value: Binding(get: { model.desktopPreferences.quotaGraceMinutes },
                                   set: { model.saveDesktopSettings(["quotaGraceMinutes": $0]) }), in: 1...30, step: 1)
                .help("尚无历史额度时立即提示。宽限期内保留上次额度。")
            HStack {
                Toggle("显示 Antigravity 额度", isOn: Binding(get: { model.desktopPreferences.antigravityEnabled },
                       set: { model.saveDesktopSettings(["antigravityEnabled": $0]) }))
                PulseInfo(title: "Antigravity 额度", message: "通过 Google Antigravity CLI（agy）的 /usage 读取 Gemini 与 Claude／GPT 的额度。未安装可用 CLI 时不会显示实时数据。")
                Spacer()
                if model.desktopPreferences.antigravityEnabled && model.running { Button("刷新") { model.requestQuotaRefresh() } }
            }
            if model.desktopPreferences.antigravityEnabled, let error = model.snapshot.antigravity?.error {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private var diagnosticSettings:some View {
        VStack(alignment:.leading,spacing:20) {
            GroupBox("普通按键响应") {
                VStack(alignment:.leading,spacing:12) {
                    Toggle("响应普通键盘输入",isOn:Binding(get:{model.preferences.ambientInputEnabled},set:{model.setPreference(\.ambientInputEnabled,$0)}))
                        .help("同时开启键盘联动和交互预设后才会监听；只接收物理按键位置，不读取输入文字。")
                    InputAuthorizationView()
                }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
            }
            GroupBox("服务状态") {
                VStack(alignment:.leading,spacing:12) {
                    LabeledContent("后台监控",value:model.running ? "运行中":"已暂停")
                    LabeledContent("键盘连接",value:model.keyboardStatusMessage)
                    if let error=model.error {Text(error).foregroundStyle(.orange)}
                    if let error=model.snapshot.taskError {Text(error).foregroundStyle(.orange)}
                    if let error=model.snapshot.quotaError {Text(error).foregroundStyle(.orange)}
                    Button("查看监控日志") {NSWorkspace.shared.open(PulsePaths.data.appendingPathComponent("monitor.log"))}.disabled(model.isPreview)
                }.font(.callout).padding(12).frame(maxWidth:.infinity,alignment:.leading)
            }
            GroupBox("本机数据") {
                VStack(alignment:.leading,spacing:12) {
                    LabeledContent("会话范围",value:"最近 30 个未归档会话")
                    LabeledContent("记录内容",value:"会话元数据；不保存正文或登录令牌")
                    LabeledContent("历史保留",value:"30 天")
                }.font(.callout).padding(12).frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }
    private var widgetSettings: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("添加桌面／通知中心小组件").font(.headline)
            Text("右键桌面 → 编辑小组件 → 搜索 Codex Pulse。")
            Button("刷新小组件") { model.refresh();WidgetCenter.shared.reloadAllTimelines() }.disabled(model.isPreview)
            Text("小组件由 macOS 安排刷新，可能有延迟。").font(.caption).foregroundStyle(.secondary)
        }.font(.callout)
    }
}

struct LightingPanel: View {
    @ObservedObject var model: PulseModel
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Toggle("启用键盘联动",isOn:Binding(get:{model.lighting},set:{model.saveLighting($0)})).toggleStyle(.switch)
                    .disabled(!model.lighting && !model.deviceReady)
                Spacer()
            }
            Text(model.keyboardStatusMessage).font(.caption).foregroundStyle(.secondary)
            AnimatedKeyboardDiagram(expectedDeviceKey:model.selectedDeviceKey,enabled:model.lightingActive)
            VStack(alignment:.leading,spacing:10) {
                Text("按任务数量选择风格").font(.headline)
                ForEach(1...4,id:\.self) { count in
                    HStack {
                        Text(count==4 ? "4 个及以上":"\(count) 个任务").frame(width:84,alignment:.leading)
                        Picker("风格",selection:Binding(get:{model.preferences.style(count)},set:{model.setStyle(count,$0)})) {
                            ForEach(RunningStyle.allCases) { style in Text(style.title(count)).tag(style) }
                        }.labelsHidden().accessibilityLabel(count == 4 ? "4 个及以上任务的风格":"\(count) 个任务的风格")
                            .help(model.preferences.style(count).detail).frame(maxWidth:.infinity)
                        Button("演示") { model.preview("running",taskCount:count) }.disabled(!model.running || !model.lightingActive)
                    }
                }
            }
            Divider()
                    HStack { Text("运行一轮时长").font(.headline);Spacer();Text("约 \(model.preferences.cycleSeconds,specifier:"%.0f") 秒").monospacedDigit() }
                    Slider(value:Binding(get:{model.preferences.cycleSeconds},set:{model.setPreference(\.cycleSeconds,$0)}),in:2...30,step:1).accessibilityLabel("运行一轮时长")
                    HStack { Text("2 秒 · 更快");Spacer();Text("30 秒 · 更慢") }.font(.caption).foregroundStyle(.secondary)
                    Toggle("低额度时 Logo 红色常亮",isOn:Binding(get:{model.preferences.lowAlertEnabled},set:{model.setPreference(\.lowAlertEnabled,$0)}))
                        .help("低额度阈值为 25%。关闭后仅熄灭低额度红灯，重置提示仍保留。")
            HStack(spacing:8) {
                Text("状态演示").font(.caption).foregroundStyle(.secondary)
                ForEach(["completed","reset","low"],id:\.self) { scene in
                    Button(["completed":"轮次结束","reset":"重置","low":"低额度"][scene]!) { model.preview(scene) }
                        .disabled(!model.running || !model.lightingActive)
                }
                if model.previewScene != nil { Button("结束演示") { model.stopPreview() } }
            }.controlSize(.small)
            if model.previewScene != nil {
                Text("正在演示 · 结束后恢复实时状态").font(.caption).foregroundStyle(.cyan)
            }
        }
    }
}

struct LightSettingsSheet: View {
    @ObservedObject var model: PulseModel
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @State private var hexInput="#FFC284"
    @State private var hexError=false
    @State private var confirmReset=false
    private func binding(_ path: WritableKeyPath<LightPreferences,Double>)->Binding<Double> {
        Binding(get:{model.preferences[keyPath:path]},set:{model.setPreference(path,$0)})
    }
    private func brightness(_ title: String,_ path: WritableKeyPath<LightPreferences,Double>)->some View {
        HStack(spacing:12) {
            Text(title).font(.callout).frame(width:105,alignment:.leading)
            Slider(value:binding(path),in:0...1,step:0.01).accessibilityLabel(title)
            Text("\(model.preferences[keyPath:path]*100,specifier:"%.0f")%").font(.callout).monospacedDigit().frame(width:42,alignment:.trailing)
        }
    }
    private func applyHexColor() {
        guard hexInput.range(of:"^#[0-9A-Fa-f]{6}$",options:.regularExpression) != nil else {
            hexError=true
            return
        }
        hexError=false
        model.setPreference(\.otherColor,hexInput.uppercased())
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            if !embedded {
                HStack { Text("灯光设置").font(.title2.bold());Spacer();Button("完成"){model.flushSettings();dismiss()}.keyboardShortcut(.defaultAction) }
            }
            Group {
                VStack(alignment:.leading,spacing:15) {
                    HStack {
                        Text("亮度").font(.headline)
                        PulseInfo(title:"亮度",message:"实际亮度为全局亮度乘以分区亮度；设为 0% 会关闭该区域。")
                    }
                    brightness("全局亮度",\.globalBrightness)
                    Divider()
                    Text("功能区").font(.headline)
                    brightness("F1–F10 额度条",\.quotaBrightness)
                    brightness("左上角 Logo",\.logoBrightness)
                    brightness("右侧小键盘",\.keypadBrightness)
                    Divider()
                    Text("非功能区").font(.headline)
                    brightness("其他按键亮度",\.otherBrightness)
                    Toggle("自定义其他区域颜色",isOn:Binding(get:{model.preferences.otherColorEnabled},set:{model.setPreference(\.otherColorEnabled,$0)}))
                    HStack {
                        ColorPicker("颜色",selection:Binding(get:{model.preferences.ambientColor},set:{model.setAmbientColor($0)}),supportsOpacity:false)
                        TextField("#RRGGBB",text:$hexInput).font(.system(.body,design:.monospaced)).frame(width:96)
                            .accessibilityLabel("颜色十六进制值")
                            .onSubmit {applyHexColor()}
                            .onChange(of:hexInput) {_,_ in hexError=false}
                        Button("应用颜色") {applyHexColor()}
                    }.disabled(!model.preferences.otherColorEnabled || model.preferences.ambientEnabled)
                    if hexError {Text("请输入 #RRGGBB 格式的颜色。").font(.caption).foregroundStyle(.orange)}
                    if model.preferences.ambientEnabled && model.preferences.otherColorEnabled {
                        Text("预设启用时，自定义颜色暂不生效。").font(.caption).foregroundStyle(.secondary)
                    }
                    Divider()
                    if model.isDirectKeyboard {
                        Label("直连沿用键盘自身的省电设置。休眠后按一下 Shift 唤醒键盘。", systemImage: "moon")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("空闲降亮与休眠").font(.headline)
                        Stepper(value:binding(\.idleAfterSeconds),in:30...1800,step:30) {
                            HStack { Text("空闲多久后降亮");Spacer();Text("\(model.preferences.idleAfterSeconds,specifier:"%.0f") 秒").monospacedDigit() }
                        }.accessibilityLabel("空闲降亮延时")
                        brightness("降亮后的亮度",\.idleBrightness)
                        Stepper(value:binding(\.sleepAfterSeconds),in:60...7200,step:30) {
                            HStack { Text("空闲多久后休眠");Spacer();Text("\(model.preferences.sleepAfterSeconds/60,specifier:"%.1f") 分钟").monospacedDigit() }
                        }.accessibilityLabel("空闲休眠延时")
                        Button("显示 5 秒满亮白光（自检）") { model.preview("brightness-test") }
                            .disabled(!model.running || !model.lightingActive)
                            .help("自检会唤醒灯光，5 秒后恢复原颜色与动画。")
                    }
                }.padding(.trailing,4)
            }
            HStack { Button("恢复全部灯光默认设置…"){confirmReset=true};Spacer();Text(model.deviceReady && model.lighting ? "自动保存 · 等待设备应用":"自动保存 · 设备连接后应用").font(.caption).foregroundStyle(.secondary) }
        }.padding(embedded ? 0:24).frame(maxWidth:.infinity).preferredColorScheme(model.appearance.preferredScheme)
            .confirmationDialog("恢复全部灯光默认设置？",isPresented:$confirmReset) {
                Button("恢复默认设置",role:.destructive){model.resetLightPreferences()}
                Button("取消",role:.cancel){}
            } message: {Text(model.isDirectKeyboard ? "当前直连的灯效偏好将恢复默认值。保留联动开关、键盘板载设置和 G HUB 配置。" : "任务风格、亮度、省电和非功能区预设将恢复默认值；灯光总开关保持不变。")}
            .onAppear { hexInput=model.preferences.otherColor }
            .onChange(of:model.preferences.otherColor) { _,value in hexInput=value }
    }
}
