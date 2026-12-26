import SwiftUI
import AppKit

struct StickyDashboard:View {
    @ObservedObject var model:PulseModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var controlsBounds=CGRect.zero

    private var controls:some View {
        HStack(spacing:7) {
            Menu {
                ForEach(StickySize.allCases) { size in
                    Button {model.setStickySize(size)} label: {
                        if model.desktopPreferences.stickySize == size {Label(size.title,systemImage:"checkmark")}
                        else {Text(size.title)}
                    }
                }
            } label: {Image(systemName:"rectangle.compress.vertical")}
                .menuStyle(.borderlessButton).fixedSize()
                .help(L("便签大小", "Sticky size")).accessibilityLabel(L("便签大小", "Sticky size"))
            Button {model.setStickyPinned(!model.stickyPinned)} label: {
                Image(systemName:model.stickyPinned ? "pin.fill":"pin")
                    .foregroundStyle(model.stickyPinned ? model.desktopPreferences.style.accent:Color.secondary)
            }.help(model.stickyPinned ? L("取消置顶", "Unpin Sticky Card"):L("置顶便签", "Pin Sticky Card"))
                .accessibilityLabel(model.stickyPinned ? L("取消置顶", "Unpin Sticky Card"):L("置顶便签", "Pin Sticky Card"))
                .accessibilityAddTraits(model.stickyPinned ? .isSelected:[])
            Button {model.presentWindow("dashboard",using:{openWindow(id:$0)})} label: {
                Image(systemName:"arrow.up.left.and.arrow.down.right")
            }.help(L("打开完整工作台", "Open Workbench")).accessibilityLabel(L("打开完整工作台", "Open Workbench"))
            Button {dismissWindow(id:"sticky")} label: {Image(systemName:"xmark")}
                .help(L("关闭便签", "Close Sticky Card")).accessibilityLabel(L("关闭便签", "Close Sticky Card"))
        }.font(.system(size:10)).buttonStyle(.plain)
            .background(GeometryReader {proxy in
                Color.clear.preference(key:StickyControlsBoundsKey.self,value:proxy.frame(in:.named("sticky-card")))
            })
    }

    private var visualCard:some View {
        StickyCardContent(snapshot:model.snapshot,size:model.desktopPreferences.stickySize,running:model.running,
                          notice:model.configurationNotice.map(PulseL10n.message),controls:AnyView(controls),miniDiameter:model.desktopPreferences.miniDiameter,
                          drawsSurface:false)
    }
    @ViewBuilder private var interactiveCard:some View {
        if model.desktopPreferences.stickySize == .mini {
            let fresh=model.running && !model.snapshot.stale
            let value=DesktopQuotaValue(remaining:model.snapshot.primary?.remaining,fresh:fresh)
            let status = model.running ? value.summary(model.desktopPreferences.stickyPrecision) : L("监控已暂停", "Monitoring paused")
            let summary=model.configurationNotice.map{status+" · "+PulseL10n.message($0)} ?? status
            MiniRingInteraction(summary:summary,remaining:value.remaining,credits:model.snapshot.credits,fresh:fresh,center:model.desktopPreferences.ringCenter,resetCredits:model.snapshot.resetCredits,
                    warnsInRed:model.desktopPreferences.miniRingLowWarning,
                    onClick:model.desktopPreferences.miniClickAction.target.map {target in {anchor in model.stickyExpansion?.toggle(target,from:anchor)}},
                    onDragBegin:{model.stickyExpansion?.dismiss()},
                    onDragEnd:{window in model.sidebar?.dockSticky(window)},
                    clickDescription:model.desktopPreferences.miniClickAction.hint,makeMenu:miniMenu)
            .frame(width:model.desktopPreferences.miniDiameter,height:model.desktopPreferences.miniDiameter)
            .allowsHitTesting(true)
        } else {
            DesktopGlassSurface(radius: model.desktopPreferences.stickySize == .strip ? 30 : DesktopGlassAppearance.cardRadius,
                                softensBackdrop: model.desktopPreferences.stickySize != .strip, interactive: true) {
                visualCard.overlay {StickyDragHandle(excludedRect:controlsBounds,onDragEnd:{window in model.sidebar?.dockSticky(window)}).frame(maxWidth:.infinity,maxHeight:.infinity)}
                    .contextMenu {regularMenu}
                    .coordinateSpace(name:"sticky-card")
                    .onPreferenceChange(StickyControlsBoundsKey.self) {controlsBounds=$0}
            }
        }
    }
    var body:some View {
        interactiveCard
        .desktopAppearance(model.desktopPreferences, quota: .sticky)
            .preferredColorScheme(model.desktopPreferences.prefersDarkGlass ? .dark:model.appearance.preferredScheme).tint(model.desktopPreferences.style.accent)
        .environment(\.locale,PulseL10n.locale)
        .background(WindowModeRegistration(mode:.sticky,coordinator:model.windows).allowsHitTesting(false).accessibilityHidden(true))
        .background(StickyWindowAccessor(pinned:model.stickyPinned,contentSize:model.desktopPreferences.stickyContentSize,
                                        resizable:model.desktopPreferences.stickySize == .standard,
                                        circular:model.desktopPreferences.stickySize == .mini,
                                        onSizeApplied:{model.windows.placeStickyIfReady($0)}).allowsHitTesting(false).accessibilityHidden(true))
        .onAppear {
            model.statusBar?.openWindow = {id in model.presentWindow(id,using:{openWindow(id:$0)})}
            model.sidebar?.start()
        }
    }
    @ViewBuilder private var regularMenu:some View {
            Menu(L("环内显示", "Ring content")) {
                ForEach(RingCenterContent.allCases) {option in
                    Button {model.saveDesktopSettings(["ringCenter":option.rawValue])} label: {
                        if model.desktopPreferences.ringCenter==option {Label(option.title,systemImage:"checkmark")}
                        else {Text(option.title)}
                    }
                }
            }
            Menu(L("额度小数位", "Quota decimals")) {
                Picker(L("便签与圆环", "Sticky & Ring"), selection: model.precisionBinding(for: .sticky)) {
                    ForEach(QuotaPrecision.allCases) { Text($0.title).tag($0) }
                }
            }
            Divider()
            ForEach(StickySize.allCases) {size in
                Button {model.setStickySize(size)} label: {
                    if model.desktopPreferences.stickySize == size {Label(size.menuTitle,systemImage:"checkmark")}
                    else {Text(size.menuTitle)}
                }
            }
            Divider()
            Button(model.stickyPinned ? L("取消置顶", "Unpin Sticky Card"):L("置顶便签", "Pin Sticky Card")){model.setStickyPinned(!model.stickyPinned)}
            Button(L("打开完整工作台", "Open Workbench")){model.presentWindow("dashboard",using:{openWindow(id:$0)})}
            Button(L("便签与侧边栏设置", "Sticky & Sidebar Settings")) {model.desktopTab = .sticky;model.settingsCategory = .desktop;openWindow(id:"settings")}
            Divider()
            Button(L("关闭便签", "Close Sticky Card")){dismissWindow(id:"sticky")}
    }
    func miniMenu()->NSMenu {
        let menu=NSMenu();menu.autoenablesItems=false
        let slider=NSMenuItem()
        slider.view=MiniRingSizeMenuView(diameter:model.desktopPreferences.miniDiameter,
            change:{model.previewDesktopSettings(["miniDiameter":$0])},
            commit:{model.flushDesktopSettings()})
        menu.addItem(slider)
        let looks=NSMenuItem(title:L("外观预设", "Preset"),action:nil,keyEquivalent:"")
        let lookChoices=NSMenu()
        for preset in GlassPreset.allCases where preset != .custom {
            lookChoices.addItem(MiniRingMenuAction.item(preset.title,selected:model.desktopPreferences.glassPreset==preset) {
                model.saveDesktopSettings(preset.configuration)
            })
        }
        looks.submenu=lookChoices;menu.addItem(looks)
        let centerItem=NSMenuItem(title:L("环内显示", "Ring content"),action:nil,keyEquivalent:"")
        let centers=NSMenu()
        for option in RingCenterContent.allCases {
            centers.addItem(MiniRingMenuAction.item(option.title,selected:model.desktopPreferences.ringCenter==option){model.saveDesktopSettings(["ringCenter":option.rawValue])})
        }
        centerItem.submenu=centers;menu.addItem(centerItem)
        let digitItem = NSMenuItem(title: L("额度小数位", "Quota decimals"), action: nil, keyEquivalent: "")
        let digits = NSMenu()
        for choice in QuotaPrecision.allCases {
            let item = MiniRingMenuAction.item(choice.title, selected: model.desktopPreferences.stickyPrecision == choice) {
                model.saveDesktopSettings([QuotaSurface.sticky.rawValue: choice.rawValue])
            }
            item.identifier = NSUserInterfaceItemIdentifier("sticky.precision." + choice.rawValue)
            digits.addItem(item)
        }
        digitItem.submenu = digits
        menu.addItem(digitItem)
        let presets=NSMenuItem(title:L("常用尺寸", "Ring Size"),action:nil,keyEquivalent:"")
        let sizes=NSMenu()
        for diameter in [48.0,64,80,96,128] {
            sizes.addItem(MiniRingMenuAction.item(L("\(Int(diameter)) 点", "\(Int(diameter)) pt"),selected:model.desktopPreferences.miniDiameter==diameter){model.setMiniDiameter(diameter)})
        }
        presets.submenu=sizes;menu.addItem(presets)
        menu.addItem(MiniRingMenuAction.item(L("恢复默认大小（96 点）", "Reset Size (96 pt)")){model.setMiniDiameter(96)})
        let clickOptions=NSMenuItem(title:L("左键单击后", "On Click"),action:nil,keyEquivalent:"")
        let actions=NSMenu()
        for action in MiniRingClickAction.allCases {
            actions.addItem(MiniRingMenuAction.item(action.title,selected:model.desktopPreferences.miniClickAction==action){model.setMiniClickAction(action)})
        }
        clickOptions.submenu=actions;menu.addItem(clickOptions)
        menu.addItem(.separator())
        menu.addItem(MiniRingMenuAction.item(L("置顶便签", "Pin Sticky Card"),selected:model.stickyPinned){model.setStickyPinned(!model.stickyPinned)})
        for size in StickySize.allCases {
            menu.addItem(MiniRingMenuAction.item(size.menuTitle,selected:model.desktopPreferences.stickySize==size){model.setStickySize(size)})
        }
        menu.addItem(.separator())
        menu.addItem(MiniRingMenuAction.item(L("便签与侧边栏设置", "Sticky & Sidebar Settings")){model.desktopTab = .sticky;model.settingsCategory = .desktop;model.presentWindow("settings",using:{openWindow(id:$0)})})
        menu.addItem(MiniRingMenuAction.item(L("打开完整工作台", "Open Workbench")){model.presentWindow("dashboard",using:{openWindow(id:$0)})})
        menu.addItem(MiniRingMenuAction.item(L("关闭便签", "Close Sticky Card")){dismissWindow(id:"sticky")})
        return menu
    }
}

// Also used by synthetic visual checks; no monitor or configuration access here.
struct StickyCardContent:View {
    let snapshot:PulseSnapshot
    let size:StickySize
    var running=true
    var notice:String?=nil
    var controls:AnyView?=nil
    var miniDiameter:Double=96
    var drawsSurface=true
    @Environment(\.pulseStyle) private var theme
    @Environment(\.ringCenterContent) private var center
    @Environment(\.quotaPrecision) private var precision
    private var fresh:Bool {running && !snapshot.stale}
    private var status:String { !running ? L("监控已暂停", "Monitoring paused"):snapshot.stale ? L("数据待更新", "Data pending"):L("\(snapshot.activeCount) 个任务运行中", "\(snapshot.activeCount) running") }
    var body:some View {
        Group {
            if size == .mini {
                let value=DesktopQuotaValue(remaining:snapshot.primary?.remaining,fresh:fresh)
                let diameter=MiniRingSizing.normalized(miniDiameter)
                DesktopQuotaRing(value:value,lineWidth:max(2.5,diameter/16),fontSize:diameter/3,
                                 credits:fresh ? snapshot.credits:nil,resetCredits:fresh ? snapshot.resetCredits:nil)
                    .padding(max(2.5,diameter*5/96))
                    .frame(width:diameter,height:diameter)
                    .background {if drawsSurface {SidebarSurface(radius:diameter/2)}}
                    .contentShape(Circle())
                    .help((notice ?? (running ? value.summary(precision):L("监控已暂停", "Monitoring paused")))+L(" · 拖动移动，右键打开菜单", " · Drag to move, right-click for options"))
                    .accessibilityHint(L("拖动移动，右键打开便签菜单", "Drag to move. Right-click for sticky options."))
            } else if size == .strip {
                strip
            } else if size == .standard {
                VStack(alignment:.leading,spacing:8) {
                    if let notice {Text(notice).font(.caption2).foregroundStyle(.orange)}
                    if !running {Text(L("监控已暂停 · 保留最近采样", "Monitoring paused · Last sample")).font(.caption2).foregroundStyle(.orange)}
                    PulseCard(snapshot:snapshot,expanded:true,headerControls:controls,adaptiveForeground:true,running:running)
                }
                .padding([.top,.horizontal],12)
                .padding(.bottom,DesktopGlassAppearance.cardBottomInset)
                .frame(minWidth:320,idealWidth:344,maxWidth:440,minHeight:320,alignment:.topLeading)
            } else {smallContent}
        }.background {if drawsSurface && size != .mini {SidebarSurface(radius:size == .strip ? 30 : DesktopGlassAppearance.cardRadius,softensBackdrop:size != .strip)}}
    }
    private var strip: some View {
        let waiting = snapshot.tasks.filter { $0.status == "waiting_input" || $0.status == "waiting_approval" }.count
        let current = running && !snapshot.taskSampleStale && snapshot.taskError == nil
        let activity = !running ? L("监控暂停", "Paused") : !current ? L("任务待更新", "Pending") : waiting > 0 ? L("\(waiting) 待处理", "\(waiting) pending") : L("\(snapshot.activeCount) 运行中", "\(snapshot.activeCount) running")
        return HStack(spacing: 13) {
            stripMeter("5 小时", color: theme.accent)
            stripMeter("每周", color: theme.companion)
            Divider().frame(height: 36)
            VStack(alignment: .leading, spacing: 7) {
                if let controls { controls }
                Label(notice ?? activity, systemImage: waiting > 0 && current ? "bell.badge" : "waveform.path.ecg")
                    .font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(notice != nil || !current || waiting > 0 ? workbenchAmber : theme.accent)
                    .help(notice ?? activity)
            }.frame(width: 94, alignment: .leading)
        }.padding(.horizontal, 17)
            .frame(width: size.contentSize.width, height: size.contentSize.height)
    }

    private func stripMeter(_ label: String, color: Color) -> some View {
        let quota = snapshot.mainWindows.first { $0.label == label }
        let displayLabel = PulseL10n.message(label)
        let value = DesktopQuotaValue(remaining: quota?.remaining, fresh: fresh)
        let tint: Color = value.remaining == nil ? .secondary : (value.remaining ?? 100) <= 10 ? .red : color
        return VStack(alignment: .leading, spacing: 7) {
            Text(displayLabel).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            Text(precision.percent(value.remaining))
                .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.74)
            WorkbenchMeter(fraction: value.fraction, tint: tint).frame(height: 6)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore).accessibilityLabel(displayLabel + " · " + value.summary(precision))
    }

    private var smallContent:some View {
        let live=fresh
        let quota=snapshot.primary
        let remaining=DesktopQuotaValue(remaining:quota?.remaining,fresh:live).remaining
        return VStack(alignment:.leading,spacing:6) {
                HStack(spacing:5) {
                    HStack(spacing:5) {
                        Image(systemName:"waveform.path").foregroundStyle(theme.accent)
                        Text("PULSE").font(.system(size:10,weight:.bold,design:.rounded)).tracking(1.2)
                    }.frame(maxWidth:.infinity,minHeight:18,alignment:.leading)

                    if let controls {controls}
                }
                HStack(spacing:12) {
                    QuotaRing(remaining:remaining,stale:!live,size:76,credits:live ? snapshot.credits:nil,
                              resetCredits:live ? snapshot.resetCredits:nil)
                    VStack(alignment:.leading,spacing:5) {
                        Text(quota?.displayLabel ?? L("额度", "Quota")).font(.system(size:11)).foregroundStyle(.secondary)
                        Text(remaining.map { precision.percent($0) + L(" 剩余", " left") } ?? "—")
                            .font(.system(size:14,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                            .foregroundStyle(remaining == nil ? Color.secondary:theme.accent)
                        Text(center.title).font(.system(size:10)).foregroundStyle(theme.companion)
                    }
                }
                if size == .compact {
                    let metrics=StickyQuotaMetrics(quota:live ? quota:nil,fresh:live)
                    HStack {
                        Text(L("重置", "Next reset")).foregroundStyle(.secondary)
                        Spacer()
                        if metrics.secondsToReset != nil,let reset=quota?.reset {
                            Text(Date(timeIntervalSince1970:reset),style:.relative)
                        } else {Text(live ? L("等待更新", "Pending"):"—").foregroundStyle(.secondary)}
                    }.font(.system(size:11))
                    HStack {
                        Text(L("消耗速度", "Usage rate")).foregroundStyle(.secondary)
                        Spacer()
                        Text(metrics.rate.map{String(format:L("%.1f 百分点 / 小时", "%.1f pp/hr"),$0)} ?? (live ? L("积累样本中", "Sampling"):"—"))
                            .accessibilityLabel(metrics.rate.map{String(format:L("每小时消耗 %.1f 百分点", "%.1f percentage points per hour"),$0)} ?? (live ? L("积累样本中", "Sampling"):"—"))
                    }.font(.system(size:11))
                }
                HStack(spacing:5) {
                    Circle().fill(live ? theme.accent:.orange).frame(width:5,height:5)
                    Text(notice ?? status).font(.system(size:10)).foregroundStyle(notice == nil ? Color.secondary:.orange).lineLimit(1).help(notice ?? status)
                    Spacer(minLength:0)
                }
        }
        .padding(12)
        .frame(width:size.contentSize.width,height:size.contentSize.height,alignment:.topLeading)
    }
}

private struct StickyControlsBoundsKey:PreferenceKey {
    static let defaultValue=CGRect.zero
    static func reduce(value:inout CGRect,nextValue:()->CGRect) {let next=nextValue();if !next.isEmpty {value=next}}
}
