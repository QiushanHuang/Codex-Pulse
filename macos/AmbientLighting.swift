import SwiftUI
import AppKit
import Network
import CoreGraphics

@MainActor
final class AmbientInput:ObservableObject {
    static let shared=AmbientInput()
    @Published var status=L("全局按键交互未开启", "Global key response is off")
    let signature=InputSignature.current()
    private(set) var baseline:InputAuthorizationBaseline?
    @Published private(set) var continuity="unknown"
    @Published private(set) var assessment=InputMonitorState.assess(requested:false,preflight:false,tapActive:false,continuity:"unknown")
    @Published private(set) var checkedAt=Date.distantPast
    @Published private(set) var preflight=false
    @Published private(set) var tapActive=false
    private var savedSuccess=false
    init(){
        baseline=InputAuthorizationBaseline.read(PulsePaths.data.appendingPathComponent("input-authorized-identity.json"))
        if baseline == nil, let url=Bundle.main.url(forResource:"input-install-baseline",withExtension:"json") {
            baseline=InputAuthorizationBaseline.read(url)
        }
        continuity=InputSignature.continuity(with:baseline?.signature)
    }
    private var tap:CFMachPort?,source:CFRunLoopSource?
    private var connection:NWConnection?
    private var requested=false
    @Published private(set) var capturedCount=0
    private var receivedCount=0
    private var deliveredCount=0
    private var lastPublish=Date.distantPast
    private var lastAttempt=Date.distantPast
    private func publish(force:Bool=false){
        let now=Date();guard force || now.timeIntervalSince(lastPublish)>=1 else{return};lastPublish=now
        if capturedCount != receivedCount { capturedCount=receivedCount }
        tapActive=tap.map{CFMachPortIsValid($0) && CGEvent.tapIsEnabled(tap:$0)} ?? false
        checkedAt=now
        assessment=InputMonitorState.assess(requested:requested,preflight:preflight,tapActive:tapActive,continuity:continuity)
        status=assessment.title
        var value:[String:Any]=["at":now.timeIntervalSince1970,"pid":ProcessInfo.processInfo.processIdentifier,"appPath":Bundle.main.bundlePath,"requested":requested,"preflight":preflight,"tapActive":tapActive,"capturedCount":capturedCount,"deliveredCount":deliveredCount,"status":status,"state":assessment.code,"continuity":continuity,"baselineSource":baseline?.source ?? "none","guidance":assessment.guidance]
        if let signature, let data=try? JSONEncoder().encode(signature),let object=try? JSONSerialization.jsonObject(with:data){value["signature"]=object}
        if tapActive && !savedSuccess, let signature {
            let record=InputAuthorizationBaseline(signature:signature,source:"verified_live_listener",at:now.timeIntervalSince1970)
            if let data=try? JSONEncoder().encode(record) {
                do {try data.write(to:PulsePaths.data.appendingPathComponent("input-authorized-identity.json"),options:.atomic);savedSuccess=true} catch {value["baselineWriteError"]=L("无法保存本机验证记录", "Couldn’t save the local verification record.")}
            }
        }
        if let data=try? JSONSerialization.data(withJSONObject:value){try? data.write(to:PulsePaths.data.appendingPathComponent("input-status.json"),options:.atomic)}
    }
    // Physical ANSI key positions only; no text, clipboard or macro assignments are read.
    private let hid:[Int:Int]=[0:4,1:22,2:7,3:9,4:11,5:10,6:29,7:27,8:6,9:25,11:5,12:20,13:26,14:8,15:21,16:28,17:23,18:30,19:31,20:32,21:33,22:35,23:34,24:46,25:38,26:36,27:45,28:37,29:39,30:48,31:18,32:24,33:47,34:12,35:19,36:40,37:15,38:13,39:52,40:14,41:51,42:49,43:54,44:56,45:17,46:16,47:55,48:43,49:44,50:53,51:42,53:41,103:68,111:69,115:74,116:75,117:76,119:77,121:78,123:80,124:79,125:81,126:82]
    func send(_ id:String,preview:Bool=true,deviceKey:String?=nil) {
        if connection == nil {let c=NWConnection(host:"127.0.0.1",port:49315,using:.udp);c.start(queue:.main);connection=c}
        let value:Any=Int(id).map{$0 as Any} ?? id
        var payload:[String:Any]=["id":value,"source":preview ? "preview":"physical"]
        if preview,let deviceKey {payload["deviceKey"]=deviceKey}
        guard let data=try? JSONSerialization.data(withJSONObject:payload) else{return}
        connection?.send(content:data,completion:.contentProcessed({error in
            Task{@MainActor in if !preview && error == nil {self.deliveredCount+=1;self.publish()}}
        }))
    }
    func receive(_ code:Int){guard requested,let id=hid[code] else{return};receivedCount+=1;send(String(id),preview:false);publish()}
    func recheck(){lastAttempt = .distantPast;lastPublish = .distantPast;stop();configure(requested)}
    func openPrivacySettings(){if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"){NSWorkspace.shared.open(url)}}
    func requestPermission(){_ = CGRequestListenEventAccess();lastAttempt = .distantPast;lastPublish = .distantPast;configure(requested)}
    func configure(_ enabled:Bool){
        let changed = requested != enabled
        if !enabled && !changed && tap == nil && Date().timeIntervalSince(lastPublish) < 60 { return }
        requested=enabled
        preflight=CGPreflightListenEventAccess()
        guard enabled else {stop();publish(force:changed);return}
        if let tap, !CFMachPortIsValid(tap) {stop()}
        if let tap {CGEvent.tapEnable(tap:tap,enable:true);status=InputMonitorState.status(requested:true,preflight:preflight,tapActive:CGEvent.tapIsEnabled(tap:tap));publish();return}
        guard Date().timeIntervalSince(lastAttempt)>=5 else{return};lastAttempt=Date()
        // Creation is still enforced by macOS. Preflight is diagnostic, not a substitute for its result.
        let mask=CGEventMask(1)<<CGEventType.keyDown.rawValue
        guard let created=CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.listenOnly,eventsOfInterest:mask,callback:{_,type,event,_ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                Task{@MainActor in AmbientInput.shared.recheck()}
            }
            if type == .keyDown {
                let code=Int(event.getIntegerValueField(.keyboardEventKeycode))
                if event.getIntegerValueField(.keyboardEventAutorepeat)==0 {Task{@MainActor in AmbientInput.shared.receive(code)}}
            }
            return Unmanaged.passUnretained(event)
        },userInfo:nil) else {status=InputMonitorState.status(requested:true,preflight:preflight,tapActive:false);publish(force:true);return}
        tap=created;source=CFMachPortCreateRunLoopSource(kCFAllocatorDefault,created,0)
        if let source {CFRunLoopAddSource(CFRunLoopGetMain(),source,.commonModes)}
        CGEvent.tapEnable(tap:created,enable:true);status=InputMonitorState.status(requested:true,preflight:preflight,tapActive:CGEvent.tapIsEnabled(tap:created));publish(force:true)
    }
    private func stop(){if let tap {CGEvent.tapEnable(tap:tap,enable:false);CFMachPortInvalidate(tap)};if let source {CFRunLoopRemoveSource(CFRunLoopGetMain(),source,.commonModes)};tap=nil;source=nil}
}

struct AmbientKeyboardView:View {
    @StateObject private var store=LightingDiagramStore()
    @State private var visible=false
    let enabled:Bool
    var expectedDeviceKey:String? = nil
    var previewWidth:CGFloat?=nil
    private var healthy:Bool {enabled && store.healthy && store.plan?.isCurrent(for:expectedDeviceKey)==true}
    var body:some View {
        TimelineView(.animation(minimumInterval:1/15,paused:!PreviewAnimationPolicy.shouldAnimate(visible:visible,healthy:healthy,frameCount:store.plan?.frames?.count ?? 0))) { context in
            let plan = healthy ? store.plan : nil
            let time = context.date.timeIntervalSince1970
            AmbientKeysCanvas { keyID in plan?.rgb(keyID, at: time) ?? (0, 0, 0) }
        }
        .aspectRatio(24.8 / 6.5, contentMode: .fit)
        .frame(width: previewWidth, height: previewWidth.map { $0 * 6.5 / 24.8 })
        .overlay {
            if healthy {
                AmbientKeyTargets(actionName: L("交互测试", "Test key response")) { keyID in
                    guard healthy else { return }
                    AmbientInput.shared.send(keyID, deviceKey: expectedDeviceKey)
                }
            }
        }.background(PreviewVisibility {visible=$0;if $0 && enabled {store.start()} else {store.stop()}}).onDisappear{visible=false;store.stop()}.onChange(of:enabled){_,value in if value && visible {store.start()} else {store.stop()}}
        Text(healthy ? L("显示实际发送帧；交互预设可点击键帽测试。", "Showing sent frames. Click a key to test a reactive preset."):L("键盘未连接或预览不可用。", "Keyboard disconnected or preview unavailable."))
            .font(.caption).foregroundStyle(.secondary)
    }
}

struct AmbientSettingsView:View {
    @ObservedObject var model:PulseModel
    var compactControls=false
    @State private var category="all"
    private let catalog=AmbientCatalog.shared
    private var duration: String {
        model.preferences.ambientPeriod.formatted(.number.locale(PulseL10n.locale).precision(.fractionLength(1)))
    }
    private var preset:AmbientPreset? {catalog.presets.first{$0.id==model.preferences.ambientPreset}}
    private func pick(_ id:String){guard let p=catalog.presets.first(where:{$0.id==id}) else{return}
        model.selectPreset(p)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            if !compactControls {
            Text(L("非功能区 · 48 个预设", "Ambient lighting · 48 presets")).font(.headline)
            Toggle(L("启用非功能区预设（含 G1–G5）", "Enable ambient lighting, including G1–G5"),isOn:Binding(get:{model.preferences.ambientEnabled},set:{model.setPreference(\.ambientEnabled,$0)}))
            Picker(L("分类", "Category"), selection: $category) {
                ForEach(AmbientCatalog.categories, id: \.0) { id, title in Text(title).tag(id) }
            }
            Picker(L("预设", "Preset"),selection:Binding(get:{model.preferences.ambientPreset},set:{pick($0)})){
                ForEach(catalog.presets.filter{category=="all" || (category=="gkeys" ? $0.gkeyFocus:$0.category==category) || $0.id==model.preferences.ambientPreset}){p in Text(p.name).tag(p.id)}
            }
            Text(preset?.description ?? L("灯效目录不可用", "Lighting catalog unavailable")).font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment:.leading,spacing:12) {
                Picker(L("色板", "Palette"),selection:Binding(get:{model.preferences.ambientPalette},set:{model.setPreference(\.ambientPalette,$0)})){ForEach(catalog.palettes.keys.sorted(),id:\.self){id in Text(catalog.palettes[id]!.name).tag(id)}}
                Picker(L("亮度布局", "Brightness layout"),selection:Binding(get:{model.preferences.ambientProfile},set:{ profile in model.updateLightPreferences { $0.ambientProfile=profile; $0.ambientZones=[:] } })){ForEach(catalog.profiles.keys.sorted(),id:\.self){id in Text(catalog.profiles[id]!.name).tag(id)}}
            }
            if preset?.category == "loop" || preset?.category == "reactive" {
                if ["heat", "trail"].contains(preset?.effect ?? "") {
                    LabeledContent(L("响应时长", "Response time"), value: L("固定 8 秒", "Fixed at 8 seconds")).foregroundStyle(.secondary)
                } else {
                    HStack {
                        Text(preset?.category == "loop" ? L("循环周期", "Cycle length") : L("响应时长", "Response time"))
                        Slider(value:Binding(get:{model.preferences.ambientPeriod},set:{model.setPreference(\.ambientPeriod,$0)}),
                               in:1...(preset?.category == "reactive" ? 8:24),step:0.2)
                            .accessibilityLabel(L("循环或响应时长", "Cycle or response time"))
                        Text(L("\(duration) 秒", "\(duration) s")).monospacedDigit()
                    }
                }
            }
            DisclosureGroup(L("八个分区亮度", "Brightness by zone")){
                ForEach(catalog.zones){zone in
                    let value=model.preferences.ambientZones[zone.id] ?? catalog.profiles[model.preferences.ambientProfile]?.values[zone.id] ?? 1
                    HStack {
                        Text(zone.name).frame(width: PulseL10n.english ? 138 : 120, alignment: .leading)
                        Slider(value:Binding(get:{value},set:{newValue in var zones=model.preferences.ambientZones;zones[zone.id]=newValue;model.setPreference(\.ambientZones,zones)}),in:0...1,step:0.01) {
                            Text(L("\(zone.name)亮度", "\(zone.name) brightness"))
                        }.labelsHidden().accessibilityLabel(L("\(zone.name)亮度", "\(zone.name) brightness"))
                        Text("\(value*100,specifier:"%.0f")%").monospacedDigit().frame(width:40)
                    }
                }
            }
            if !compactControls {
                AmbientLowLightSettings(model:model)
                AmbientKeyboardView(enabled:(model.preferences.ambientEnabled || model.preferences.lowLight.enabled) && model.lightingActive,
                                    expectedDeviceKey:model.selectedDeviceKey)
            }
            if preset?.category == "reactive" {
                HStack {
                    Toggle(L("响应普通键盘输入", "Respond to regular keypresses"),isOn:Binding(get:{model.preferences.ambientInputEnabled},set:{model.setPreference(\.ambientInputEnabled,$0)}))
                    PulseInfo(title:L("按键响应", "Key response"),message:L("按键事件仅在内存中短暂保留，不记录文字。实体 G1–G5 独立按下事件暂不支持；主键输入可驱动 G 区，点击 G 键帽可测试反向联动。Secure Input 下系统可能暂停输入通知。", "Pulse briefly keeps key positions in memory and never records typed text. Physical G1–G5 presses are unavailable. Typing can light the G-keys. Click a G-key in the preview to test the reverse direction. Secure Input may block events."))
                }
                InputAuthorizationView()
            }
        }
    }
}

struct AmbientLowLightSettings:View {
    @ObservedObject var model:PulseModel

    private func setting<Value>(_ field:WritableKeyPath<LowLightPreferences,Value>)->Binding<Value> {
        Binding(get:{model.preferences.lowLight[keyPath:field]},set:{value in
            var next=model.preferences.lowLight
            next[keyPath:field]=value
            model.setPreference(\.lowLight,next)
        })
    }
    private func color(_ field:WritableKeyPath<LowLightPreferences,String>)->Binding<Color> {
        let binding=setting(field)
        return Binding(get:{RingPalette.color(binding.wrappedValue,fallback:.white)},
                       set:{binding.wrappedValue=RingPalette.hex($0)})
    }
    private func selected(_ zone:String)->Binding<Bool> {
        let binding=setting(\.zones)
        return Binding(get:{binding.wrappedValue.contains(zone)},set:{enabled in
            let other=binding.wrappedValue.filter{$0 != zone}
            binding.wrappedValue=enabled ? other+[zone]:other
        })
    }

    var body:some View {
        let prefs=model.preferences.lowLight
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                Toggle(L("低亮底光", "Base lighting"),isOn:setting(\.enabled)).toggleStyle(.switch)
                PulseInfo(title:L("低亮底光", "Base lighting"),message:L("在可配置键区提供照明。交互响应在上层显示，F1–F10、数字小键盘和 Logo 继续显示各自的状态。", "Lights the selected zones underneath reactive effects. F1–F10, the number pad, and the logo keep their status signals."))
            }
            if prefs.enabled {
                Picker(L("底光区域", "Base lighting zones"),selection:setting(\.scope)) {
                    ForEach(LowLightPreferences.Scope.allCases) {Text($0.title).tag($0)}
                }.pickerStyle(.segmented).labelsHidden().accessibilityLabel(L("底光区域", "Base lighting zones"))
                if prefs.scope == .selected {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum: PulseL10n.english ? 154 : 130),alignment:.leading)],alignment:.leading,spacing:7) {
                        ForEach(AmbientCatalog.shared.zones) {zone in
                            Toggle(zone.name,isOn:selected(zone.id))
                        }
                    }
                }
                Picker(L("底光样式", "Pattern"),selection:setting(\.pattern)) {
                    ForEach(LowLightPreferences.Pattern.allCases) {Text($0.title).tag($0)}
                }.pickerStyle(.segmented)
                HStack(spacing:18) {
                    ColorPicker(prefs.pattern == .solid ? L("颜色", "Color"):L("起始色", "Start color"),selection:color(\.color),supportsOpacity:false)
                    if prefs.pattern != .solid {ColorPicker(L("结束色", "End color"),selection:color(\.endColor),supportsOpacity:false)}
                }
                HStack {
                    Slider(value:setting(\.brightness),in:0...1,step:0.01) {Text(L("底光亮度", "Base brightness"))}
                    Text("\(prefs.brightness*100,specifier:"%.0f")%").monospacedDigit().frame(width:42,alignment:.trailing)
                }
            }
        }
    }
}


struct InputAuthorizationView:View {
    @ObservedObject private var input=AmbientInput.shared
    private var checkedTime: String {
        if input.checkedAt == .distantPast { return L("尚未检查", "Pending") }
        return input.checkedAt.formatted(.dateTime.locale(PulseL10n.locale).hour().minute().second())
    }
    private var continuityText: String {
        switch input.continuity {
        case "matches": return L("符合之前身份", "Matches previous identity")
        case "changed": return L("不符合之前身份", "Changed")
        default: return L("无可用记录", "No record")
        }
    }
    private var referenceText: String {
        guard let baseline = input.baseline else { return L("无", "None") }
        return baseline.source == "verified_live_listener"
            ? L("本机上次监听成功记录", "Last verified listener on this Mac")
            : L("构建前安装版本（不是 TCC 记录）", "Previously installed build (signature only)")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:7){
            Label(input.assessment.title,systemImage:input.tapActive ? "checkmark.shield":"keyboard")
                .foregroundStyle(input.assessment.needsPermission ? Color.orange:Color.secondary)
            Text(input.assessment.guidance).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button(L("重新检查", "Check again")){input.recheck()}
                if input.assessment.needsPermission { Button(L("打开输入监控设置", "Open Input Monitoring")){input.openPrivacySettings()} }
            }
            Text(L("已接收 \(input.capturedCount) 次普通按键 · 检查于 \(checkedTime)",
                   "Keypresses received \(input.capturedCount) · Last check \(checkedTime)"))
                .font(.caption).foregroundStyle(.secondary)
            DisclosureGroup(L("授权检查详情", "Permission details")) {
                VStack(alignment:.leading,spacing:5){
                    Text(L("权限预检：\(input.preflight ? "允许":"未允许") · 实际监听：\(input.tapActive ? "已启用":"未启用")",
                           "Permission check \(input.preflight ? "passed" : "denied") · Listener \(input.tapActive ? "active" : "inactive")"))
                    LabeledContent(L("签名连续性", "Signing identity"), value: continuityText)
                    LabeledContent(L("对照来源", "Reference"), value: referenceText)
                    LabeledContent(L("当前 app", "Current app"), value: Bundle.main.bundlePath).textSelection(.enabled)
                    LabeledContent("CDHash", value: input.signature?.cdhash ?? L("无法读取", "Unavailable")).textSelection(.enabled)
                    LabeledContent(L("签名", "Team ID"), value: input.signature?.displayTeam ?? L("无法读取", "Unavailable"))
                    Text(L("系统未公开 TCC 条目的签名绑定查询；签名对照只说明连续性，当前授权以实际监听为准。这里只记录计数，不保存按键文字。", "macOS does not expose the signing identity bound to an Input Monitoring permission. The signature check shows identity continuity. A live listener confirms access. Only event counts are recorded, never typed text."))
                    Button(L("在 Finder 中显示当前 app", "Show app in Finder")){NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])}
                }.font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
