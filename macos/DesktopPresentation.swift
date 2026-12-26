import Foundation
import CoreGraphics

enum RingCenterContent:String,CaseIterable,Identifiable {
    case credit,percentage,resetCredits
    var id:String {rawValue}
    var title:String {self == .credit ? L("Credit 余额", "Credit balance"):self == .percentage ? L("剩余百分比", "Quota left"):L("可用重置次数", "Resets left")}
}

enum GlassMaterial:String,CaseIterable,Identifiable {
    case clear,regular
    var id:String {rawValue}
    var title:String {self == .clear ? L("清澈折射", "Clear"):L("柔和磨砂", "Frosted")}
}
enum GlassPreset:String,CaseIterable,Identifiable {
    case mintRing,crystal,soft,contrast,custom
    static let clearTransparency=1.0
    var id:String {rawValue}
    var title:String {
        switch self {
        case .mintRing:return L("薄荷圆环", "Mint ring")
        case .crystal:return L("清透易读", "Crystal")
        case .soft:return L("柔雾", "Frosted")
        case .contrast:return L("高对比", "High contrast")
        case .custom:return L("自定义", "Custom")
        }
    }
    var configuration:[String:Any] {
        switch self {
        case .mintRing:
            return ["glassPreset":rawValue,"glassMaterial":"clear","glassTransparency":Self.clearTransparency,
                    "sidebarStyle":"glass","ringCenter":"percentage","outerRingColor":NSNull(),
                    "innerRingColor":"#A6D9CB","miniRingLowWarning":false]
        case .crystal:return ["glassPreset":rawValue,"glassTransparency":Self.clearTransparency,"glassMaterial":"clear"]
        case .soft:return ["glassPreset":rawValue,"glassTransparency":0.75,"glassMaterial":"regular"]
        case .contrast:return ["glassPreset":rawValue,"glassTransparency":0.35,"glassMaterial":"regular"]
        case .custom:return ["glassPreset":rawValue]
        }
    }
}
enum DesktopPositionPreset:String,CaseIterable,Identifiable {
    case leftTop,leftCenter,leftBottom,rightTop,rightCenter,rightBottom,floatingCenter,custom
    var id:String {rawValue}
    var title:String {
        switch self {
        case .leftTop:return L("左侧 · 靠上", "Top left");case .leftCenter:return L("左侧 · 居中", "Center left");case .leftBottom:return L("左侧 · 靠下", "Bottom left")
        case .rightTop:return L("右侧 · 靠上", "Top right");case .rightCenter:return L("右侧 · 居中", "Center right");case .rightBottom:return L("右侧 · 靠下", "Bottom right")
        case .floatingCenter:return L("便签 · 屏幕中央", "Center sticky on screen");case .custom:return L("自定义位置", "Custom position")
        }
    }
    var side:SidebarSide? {
        switch self {case .leftTop,.leftCenter,.leftBottom:return .left;case .rightTop,.rightCenter,.rightBottom:return .right;default:return nil}
    }
    var position:Double {switch self {case .leftTop,.rightTop:return 0.85;case .leftBottom,.rightBottom:return 0.15;default:return 0.5}}
}
enum DesktopPlacement {
    static func point(x:Double,y:Double,in frame:CGRect)->CGPoint {
        CGPoint(x:frame.minX+8+max(0,frame.width-16)*max(0,min(1,x)),y:frame.minY+8+max(0,frame.height-16)*max(0,min(1,y)))
    }
    static func fractions(_ point:CGPoint,in frame:CGRect)->CGPoint {
        CGPoint(x:max(0,min(1,(point.x-frame.minX-8)/max(1,frame.width-16))),y:max(0,min(1,(point.y-frame.minY-8)/max(1,frame.height-16))))
    }
}

enum MiniRingSizing {
    static let range:ClosedRange<Double>=40...160
    static let defaultDiameter=96.0
    static func normalized(_ value:Double)->Double {
        value.isFinite ? max(range.lowerBound,min(range.upperBound,value.rounded())):defaultDiameter
    }
}

enum StickySize:String,CaseIterable,Identifiable {
    case mini,strip,compact,standard
    var id:String {rawValue}
    var title:String {self == .mini ? L("迷你", "Mini"):self == .strip ? L("横条", "Strip"):self == .compact ? L("紧凑", "Compact"):L("标准", "Standard")}
    var menuTitle: String {
        switch self {
        case .mini: return L("迷你便签", "Mini Ring")
        case .strip: return L("横条便签", "Sticky Strip")
        case .compact: return L("紧凑便签", "Compact Card")
        case .standard: return L("标准便签", "Standard Card")
        }
    }
    var contentSize:CGSize {
        switch self {
        case .mini:return CGSize(width:96,height:96)
        case .strip:return CGSize(width:326,height:72)
        case .compact:return CGSize(width:220,height:180)
        case .standard:return CGSize(width:344,height:400)
        }
    }
    var detail:String {self == .mini ? L("圆环与剩余数字 · 右键打开菜单", "Quota ring · Right-click for options"):self == .strip ? L("双额度与任务状态", "Both quotas and task status"):self == .compact ? L("额度与重置时间", "Quota and reset time"):L("趋势与最近任务", "Trend and recent tasks")}
}

enum MiniRingClickAction:String,CaseIterable,Identifiable {
    case none,compact,standard
    var id:String {rawValue}
    var title:String {self == .none ? L("不展开", "None"):self == .compact ? L("紧凑浮层", "Compact"):L("标准浮层", "Standard")}
    var target:StickySize? {self == .none ? nil:self == .compact ? .compact:.standard}
    var hint: String? {
        target.map { size in L("单击临时展开\(size.title)信息", "Click to show the \(size.title.lowercased()) panel") }
    }
}

enum StickyExpansionGeometry {
    static func frame(anchor:CGRect,in screen:CGRect,size:CGSize)->CGRect {
        let width=min(size.width,screen.width-16),height=min(size.height,screen.height-16)
        let right=anchor.maxX+10
        let x=right+width<=screen.maxX-8 ? right:anchor.minX-width-10
        return CGRect(x:max(screen.minX+8,min(x,screen.maxX-width-8)),
                      y:max(screen.minY+8,min(anchor.midY-height/2,screen.maxY-height-8)),width:width,height:height)
    }
}

enum SidebarHandleStyle:String,CaseIterable,Identifiable {
    case bar,dots,segments
    var id:String {rawValue}
    var title:String {self == .bar ? L("连续光柱", "Bar"):self == .dots ? L("四个点", "Dots"):L("四段光条", "Segments")}
    func levels(remaining:Double) -> [Double] {
        let value=remaining.isFinite ? max(0,min(100,remaining)):0
        return (0..<4).map { max(0,min(1,(value-Double($0)*25)/25)) }
    }
}

enum SidebarSection:String,CaseIterable,Identifiable {
    case quota,reset,consumption,summary,tasks,trend
    var id:String {rawValue}
    var key:String {"sidebarShow"+rawValue.prefix(1).uppercased()+rawValue.dropFirst()}
    var title:String {
        switch self {
        case .quota:return L("剩余额度", "Remaining quota")
        case .reset:return L("重置时间", "Reset time")
        case .consumption:return L("消耗速度与预计可用时间", "Usage rate and time left")
        case .summary:return L("运行中与今日结束统计", "Running tasks and turns ended today")
        case .tasks:return L("最近任务", "Recent tasks")
        case .trend:return L("额度趋势", "Quota trend")
        }
    }
    var requiresQuota:Bool {self == .reset || self == .consumption}
}

struct SidebarContent:Equatable {
    var sections:Set<SidebarSection>=[.quota,.reset,.tasks]
    var taskLimit=3
    init(_ values:[String:Any]=[:]) {
        for section in SidebarSection.allCases {
            if let enabled=values[section.key] as? Bool {
                if enabled {sections.insert(section)} else {sections.remove(section)}
            }
        }
        if let count=values["sidebarTaskLimit"] as? Int {taskLimit=max(1,min(8,count))}
    }
    func shows(_ section:SidebarSection)->Bool {
        sections.contains(section) && (!section.requiresQuota || sections.contains(.quota))
    }
    func preferredHeight(quotaCount:Int,taskCount:Int,antigravityGroups:Int=0)->CGFloat {
        var height=172
        if shows(.summary) {height += 30}
        if shows(.quota) {
            let rows=max(1,min(3,(quotaCount+1)/2))+min(3,antigravityGroups)
            height += 60+rows*(60+(shows(.reset) ? 16:0)+(shows(.consumption) ? 20:0))
        }
        if shows(.tasks) {height += 34+max(1,min(taskLimit,taskCount))*52}
        if shows(.trend) {height += 90}
        return CGFloat(max(200,min(690,height)))
    }
}

/// Display only. Quota measurements, warnings and arc lengths keep their original values.
enum QuotaPrecision: String, CaseIterable, Identifiable {
    case automatic, whole, one, two
    var id: Self { self }
    var title: String {
        switch self {
        case .automatic: return L("自动", "Auto")
        case .whole: return L("整数", "Whole")
        case .one: return L("1 位", "1 digit")
        case .two: return L("2 位", "2 digits")
        }
    }
    private var digits: ClosedRange<Int> {
        switch self {
        case .automatic: return 0...2
        case .whole: return 0...0
        case .one: return 1...1
        case .two: return 2...2
        }
    }
    func number(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return min(100, max(0, value)).formatted(.number.grouping(.never)
            .precision(.fractionLength(digits)).locale(Locale(identifier: "en_US_POSIX")))
    }
    func percent(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return number(value) + "%"
    }
}

enum QuotaSurface: String, CaseIterable, Identifiable {
    case workbench = "workbenchPrecision"
    case sidebar = "sidebarPrecision"
    case sticky = "stickyPrecision"
    var id: Self { self }
    var title: String {
        switch self {
        case .workbench: return L("总览与详情", "Workbench")
        case .sidebar: return L("侧边栏", "Sidebar")
        case .sticky: return L("便签与圆环", "Sticky & Ring")
        }
    }
    func read(_ values: [String: Any]) -> QuotaPrecision {
        QuotaPrecision(rawValue: values[rawValue] as? String ?? "") ?? .automatic
    }
}

struct DesktopQuotaValue {
    let remaining:Double?
    init(remaining:Double?,fresh:Bool) {
        if fresh,let remaining,remaining.isFinite {self.remaining=max(0,min(100,remaining))}
        else {self.remaining=nil}
    }
    var number: String { QuotaPrecision.automatic.number(remaining) }
    var fraction:Double {(remaining ?? 0)/100}
    var summary: String { summary(.automatic) }
    func summary(_ precision: QuotaPrecision) -> String {
        remaining.map { value in L("剩余 " + precision.percent(value), precision.percent(value) + " left") } ?? L("额度待更新", "Quota pending")
    }
}

struct DesktopDisplay:Identifiable,Equatable {
    let id:String
    let name:String
    let frame:CGRect
}
struct DesktopDockTarget:Equatable {
    let screenID:String
    let side:SidebarSide
    let position:Double
}
enum DesktopDocking {
    static let edgeBand:CGFloat=32
    static func target(at point:CGPoint,displays:[DesktopDisplay])->DesktopDockTarget? {
        guard let display=displays.first(where:{$0.frame.contains(point)}) else{return nil}
        let left=point.x-display.frame.minX,right=display.frame.maxX-point.x
        guard min(left,right)<=edgeBand else{return nil}
        return DesktopDockTarget(screenID:display.id,side:left<=right ? .left:.right,position:SidebarGeometry.position(centerY:point.y,in:display.frame))
    }
    static func target(for frame:CGRect,displays:[DesktopDisplay])->DesktopDockTarget? {
        let center=CGPoint(x:frame.midX,y:frame.midY)
        guard let display=displays.first(where:{$0.frame.contains(center)}) else{return nil}
        let nearLeft=frame.minX<=display.frame.minX+edgeBand,nearRight=frame.maxX>=display.frame.maxX-edgeBand
        guard nearLeft || nearRight else{return nil}
        let side:SidebarSide=nearLeft && (!nearRight || center.x-display.frame.minX<=display.frame.maxX-center.x) ? .left:.right
        return DesktopDockTarget(screenID:display.id,side:side,position:SidebarGeometry.position(centerY:center.y,in:display.frame))
    }
}

enum SidebarSide:String,CaseIterable,Identifiable {
    case left,right
    var id:String {rawValue}
    var title:String {self == .left ? L("屏幕左侧", "Left"):L("屏幕右侧", "Right")}
}

enum SidebarStyle:String,CaseIterable,Identifiable {
    case glass,solid
    var id:String {rawValue}
    var title:String {self == .glass ? L("液态玻璃", "Liquid Glass"):L("实色", "Solid")}
}

enum GlassBackgroundTone:String,CaseIterable,Identifiable {
    case system,dark,deeper
    var id:String {rawValue}
    var title:String {
        switch self {
        case .system:return L("跟随外观", "Match app")
        case .dark:return L("深色", "Dark")
        case .deeper:return L("更深", "Darker")
        }
    }
}

struct DesktopGlassAppearance: Equatable {
    static let cardRadius:CGFloat=28
    static let cardBottomInset:CGFloat=20
    static let railRadius:CGFloat=22
    var style: SidebarStyle = .glass
    var material: GlassMaterial = .clear
    var transparency = GlassPreset.clearTransparency
    var softensBackdrop = false
    var backgroundTone:GlassBackgroundTone = .system

    var accentInk: AdaptiveInk? = nil
    var tintAmount: Double = 0
    var motion: PulseMotion = .natural
    var pauseWhenLowPower = true
    var prefersDarkGlass:Bool {style == .glass && backgroundTone != .system}
    var renderedMaterial: GlassMaterial {softensBackdrop ? .regular:material}
    var softened: Self {
        var result=self
        result.softensBackdrop=true
        return result
    }

    var tintStrength: Double {
        // Clear glass retains the wallpaper's detail. Keep a base native tint for text.
        material == .clear ? 0.52+(1-transparency)*0.16:(1-transparency)*0.18
    }
    var darkeningOpacity:Double {
        switch backgroundTone {
        case .system:return 0
        case .dark:return 0.24
        case .deeper:return 0.44
        }
    }
}

enum SidebarLayout: String, CaseIterable, Identifiable {
    case detail, vertical, horizontal, bars
    // Older releases stored the compact layout. The new click overview is the
    // default until the user selects a layout for this interaction.
    static let clickPreferenceKey = "sidebarClickLayout"
    var id: String { rawValue }
    var showsDials: Bool { self == .vertical || self == .horizontal }
    var title: String {
        switch self {
        case .detail: return L("用量总览", "Usage")
        case .vertical: return L("竖排圆环", "Vertical rings")
        case .horizontal: return L("横排圆环", "Horizontal rings")
        case .bars: return L("额度条", "Bars")
        }
    }
    func quotaSize(count: Int) -> CGSize {
        switch self {
        case .vertical: return CGSize(width: 132, height: 67 + 103 * count)
        case .horizontal: return CGSize(width: max(152, 24 + 105 * count), height: 157)
        case .bars: return CGSize(width: 286, height: 48 + 76 * count)
        case .detail: return .zero
        }
    }
}

enum SidebarQuotaSource: String, CaseIterable, Identifiable {
    case codex, gemini, claudeGPT = "claude-gpt"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .codex: return "Codex"
        case .gemini: return "Gemini"
        case .claudeGPT: return L("Claude／GPT", "Claude/GPT")
        }
    }
    static func visible(antigravity: Bool) -> [Self] { antigravity ? allCases : [.codex] }
}

enum DesktopPalette {
    static func normalized(_ value:Any?)->String? {
        guard let raw=value as? String else {return nil}
        let text=raw.trimmingCharacters(in:.whitespacesAndNewlines).uppercased()
        guard text.count==7,text.first=="#",text.dropFirst().allSatisfy({$0.isHexDigit}) else {return nil}
        return text
    }
}

enum SidebarDetailSizing {
    static let widthRange:ClosedRange<Double>=300...960
    static let heightRange:ClosedRange<Double>=200...1200
    static func normalized(_ value:Double?,in range:ClosedRange<Double>)->Double? {
        guard let value,value.isFinite else{return nil}
        return max(range.lowerBound,min(range.upperBound,value.rounded()))
    }
}

struct SidebarResizeSession {
    let original:CGRect
    let anchor:CGPoint
    let horizontal:Int
    let vertical:Int
    init?(frame:CGRect,point:CGPoint) {
        let local=CGPoint(x:point.x-frame.minX,y:point.y-frame.minY)
        guard CGRect(origin:.zero,size:frame.size).contains(local) else{return nil}
        horizontal=local.x<8 ? -1:local.x>frame.width-8 ? 1:0
        vertical=local.y<8 ? -1:local.y>frame.height-8 ? 1:0
        guard horizontal != 0 || vertical != 0 else{return nil}
        original=frame;anchor=point
    }
    func frame(at point:CGPoint,in display:CGRect)->CGRect {
        let bounds=display.insetBy(dx:8,dy:8)
        var result=original
        if horizontal != 0 {
            let available=horizontal<0 ? original.maxX-bounds.minX:bounds.maxX-original.minX
            let maximum=max(1,min(CGFloat(SidebarDetailSizing.widthRange.upperBound),available))
            result.size.width=max(min(300,maximum),min(maximum,original.width+CGFloat(horizontal)*(point.x-anchor.x)))
            if horizontal<0 {result.origin.x=original.maxX-result.width}
        }
        if vertical != 0 {
            let available=vertical<0 ? original.maxY-bounds.minY:bounds.maxY-original.minY
            let maximum=max(1,min(CGFloat(SidebarDetailSizing.heightRange.upperBound),available))
            result.size.height=max(min(200,maximum),min(maximum,original.height+CGFloat(vertical)*(point.y-anchor.y)))
            if vertical<0 {result.origin.y=original.maxY-result.height}
        }
        return result
    }
}

struct DesktopPreferences:Equatable {
    var style = PulseStyle()
    var workbenchPrecision: QuotaPrecision = .automatic
    var sidebarPrecision: QuotaPrecision = .automatic
    var stickyPrecision: QuotaPrecision = .automatic
    func precision(for surface: QuotaSurface) -> QuotaPrecision {
        switch surface {
        case .workbench: return workbenchPrecision
        case .sidebar: return sidebarPrecision
        case .sticky: return stickyPrecision
        }
    }
    var glassTransparency=GlassPreset.clearTransparency
    var glassPreset:GlassPreset = .crystal
    var glassMaterial:GlassMaterial = .clear
    var glassBackgroundTone:GlassBackgroundTone = .system
    var positionPreset:DesktopPositionPreset = .custom
    var placementScreenID=""
    var stickyPositionX=0.5
    var stickyPositionY=0.5
    var outerRingColor:String?=nil
    var innerRingColor:String?=nil
    var miniRingLowWarning=true
    var ringCenter:RingCenterContent = .credit
    var stickySize:StickySize = .standard
    var miniDiameter=MiniRingSizing.defaultDiameter
    var miniClickAction:MiniRingClickAction = .none
    var stickyContentSize:CGSize {stickySize == .mini ? CGSize(width:miniDiameter,height:miniDiameter):stickySize.contentSize}
    var sidebarDetailWidth:Double?=nil
    var sidebarDetailHeight:Double?=nil
    var sidebarEnabled=false
    var sidebarSide:SidebarSide = .right
    var sidebarAutoHide=true
    var sidebarPosition=0.5
    var sidebarScreenID=""
    var sidebarFollowPrimary=false
    var sidebarLayout:SidebarLayout = .detail
    var antigravityEnabled=false
    var sidebarStyle:SidebarStyle = .glass
    var glassAppearance:DesktopGlassAppearance {
        DesktopGlassAppearance(style:sidebarStyle,material:glassMaterial,transparency:glassTransparency,backgroundTone:glassBackgroundTone,
                               accentInk:style.accentInk,tintAmount:style.tintAmount,motion:style.motion,pauseWhenLowPower:style.pauseWhenLowPower)
    }
    var prefersDarkGlass:Bool {glassAppearance.prefersDarkGlass}
    var sidebarHandleStyle:SidebarHandleStyle = .bar
    var sidebarHandleColor:String? = nil
    var quotaGraceMinutes=5.0
    var sidebarContent=SidebarContent()
    init(_ values:[String:Any]=[:]) {
        style = PulseStyle(values)
        workbenchPrecision = QuotaSurface.workbench.read(values)
        sidebarPrecision = QuotaSurface.sidebar.read(values)
        stickyPrecision = QuotaSurface.sticky.read(values)
        let hasCustom=values["glassTransparency"] != nil || values["outerRingColor"] != nil || values["innerRingColor"] != nil
        glassPreset=GlassPreset(rawValue:values["glassPreset"] as? String ?? "") ?? (hasCustom ? .custom:.crystal)
        let presetDefaults=glassPreset.configuration
        glassTransparency=presetDefaults["glassTransparency"] as? Double ?? GlassPreset.clearTransparency
        glassMaterial=GlassMaterial(rawValue:values["glassMaterial"] as? String ?? presetDefaults["glassMaterial"] as? String ?? "clear") ?? .clear
        glassBackgroundTone=GlassBackgroundTone(rawValue:values["glassBackgroundTone"] as? String ?? "") ?? .system
        positionPreset=DesktopPositionPreset(rawValue:values["positionPreset"] as? String ?? "") ?? .custom
        placementScreenID=values["placementScreenID"] as? String ?? ""
        if let x=values["stickyPositionX"] as? Double,x.isFinite {stickyPositionX=max(0,min(1,x))}
        if let y=values["stickyPositionY"] as? Double,y.isFinite {stickyPositionY=max(0,min(1,y))}
        if let value=values["glassTransparency"] as? Double,value.isFinite {glassTransparency=max(0,min(1,value))}
        outerRingColor=DesktopPalette.normalized(values["outerRingColor"])
        innerRingColor=DesktopPalette.normalized(values["innerRingColor"])
        miniRingLowWarning=values["miniRingLowWarning"] as? Bool ?? true
        ringCenter=RingCenterContent(rawValue:values["ringCenter"] as? String ?? "") ?? .credit
        stickySize=StickySize(rawValue:values["stickySize"] as? String ?? "") ?? .standard
        if let value=values["miniDiameter"] as? Double {miniDiameter=MiniRingSizing.normalized(value)}
        miniClickAction=MiniRingClickAction(rawValue:values["miniClickAction"] as? String ?? "") ?? .none
        sidebarDetailWidth=SidebarDetailSizing.normalized(values["sidebarDetailWidth"] as? Double,in:SidebarDetailSizing.widthRange)
        sidebarDetailHeight=SidebarDetailSizing.normalized(values["sidebarDetailHeight"] as? Double,in:SidebarDetailSizing.heightRange)
        sidebarEnabled=values["sidebarEnabled"] as? Bool ?? false
        sidebarSide=SidebarSide(rawValue:values["sidebarSide"] as? String ?? "") ?? .right
        sidebarAutoHide=values["sidebarAutoHide"] as? Bool ?? true
        if let position=values["sidebarPosition"] as? Double,position.isFinite {sidebarPosition=max(0,min(1,position))}
        sidebarScreenID=values["sidebarScreenID"] as? String ?? ""
        sidebarFollowPrimary=values["sidebarFollowPrimary"] as? Bool ?? false
        sidebarLayout=SidebarLayout(rawValue:values[SidebarLayout.clickPreferenceKey] as? String ?? "") ?? .detail
        antigravityEnabled=values["antigravityEnabled"] as? Bool ?? false
        sidebarStyle=SidebarStyle(rawValue:values["sidebarStyle"] as? String ?? "") ?? .glass
        sidebarHandleStyle=SidebarHandleStyle(rawValue:values["sidebarHandleStyle"] as? String ?? "") ?? .bar
        sidebarHandleColor=DesktopPalette.normalized(values["sidebarHandleColor"])
        if let value=values["quotaGraceMinutes"] as? Double,value.isFinite {quotaGraceMinutes=max(1,min(30,value))}
        sidebarContent=SidebarContent(values)
    }

    func sidebarDisplayID(primary: String?, previous: String, available: [String]) -> String? {
        let candidates = sidebarFollowPrimary ? [primary] : [sidebarScreenID, previous, primary]
        return candidates.compactMap { $0 }.first(where: available.contains) ?? available.first
    }
}

enum SidebarGeometry {
    static let railWidth:CGFloat=86
    static let railFlare:CGFloat=19
    static let railHeaderHeight:CGFloat=59
    static let railRowHeight:CGFloat=74
    static let railBottom:CGFloat=8
    static let calloutDepth:CGFloat=12
    static let calloutHalfHeight:CGFloat=12

    static func handle(in screen:CGRect,side:SidebarSide,position:Double)->CGRect {
        let height=min(48,screen.height),width=min(12,screen.width)
        let fraction=position.isFinite ? max(0,min(1,position)):0.5
        let y=screen.minY+CGFloat(fraction)*max(0,screen.height-height)
        let x=side == .left ? screen.minX:screen.maxX-width
        return CGRect(x:x,y:y,width:width,height:height)
    }
    static func detail(in screen:CGRect,handle:CGRect,side:SidebarSide,preferredHeight:CGFloat=570,preferredWidth:CGFloat=376)->CGRect {
        quotaDetail(in:screen,handle:handle,side:side,size:CGSize(width:max(300,preferredWidth),height:max(200,preferredHeight)))
    }
    static func quotaDetail(in screen:CGRect,handle:CGRect,side:SidebarSide,size:CGSize)->CGRect {
        let width=min(size.width,max(1,screen.width-16)),height=min(size.height,max(1,screen.height-16))
        let proposedX=side == .left ? handle.maxX+10:handle.minX-width-10
        return CGRect(x:max(screen.minX+8,min(proposedX,screen.maxX-width-8)),
                      y:max(screen.minY+8,min(handle.midY-height/2,screen.maxY-height-8)),width:width,height:height)
    }
    static func hoverRail(in screen:CGRect,handle:CGRect,side:SidebarSide,count:Int)->CGRect {
        let width=min(railWidth,screen.width)
        let height=min(screen.height,railHeight(count:count))
        let x=side == .left ? screen.minX:screen.maxX-width
        let y=max(screen.minY,min(handle.midY-height/2,screen.maxY-height))
        return CGRect(x:x,y:y,width:width,height:height)
    }
    static func railHeight(count:Int)->CGFloat {
        2*railFlare+railHeaderHeight+CGFloat(max(1,count))*railRowHeight+railBottom
    }
    static func hoverRowHeight(in height:CGFloat,count:Int)->CGFloat {
        max(0,min(railRowHeight,(height-2*railFlare-railHeaderHeight-railBottom)/CGFloat(max(1,count))))
    }
    static func hoverRowCenter(in rail:CGRect,index:Int,count:Int)->CGFloat {
        rail.maxY-railFlare-railHeaderHeight-(CGFloat(index)+0.5)*hoverRowHeight(in:rail.height,count:count)
    }
    static func hoverPreviewSize(source:SidebarQuotaSource,showsTasks:Bool,measuredHeight:CGFloat?=nil)->CGSize {
        let estimate:CGFloat=source == .codex ? (showsTasks ? 630:454):292
        let height=measuredHeight.flatMap{$0.isFinite && $0>0 ? max(126,ceil($0)):nil} ?? estimate
        return CGSize(width:356+calloutDepth,height:height)
    }
    static func hoverPreview(in screen:CGRect,rail:CGRect,side:SidebarSide,rowCenterY:CGFloat,size:CGSize)->CGRect {
        let nearX=side == .left ? rail.maxX:rail.minX
        let available=side == .left ? screen.maxX-8-nearX:nearX-screen.minX-8
        let width=max(0,min(size.width,available))
        let height=max(0,min(size.height,screen.height-16))
        let y=max(screen.minY+8,min(rowCenterY-height/2,screen.maxY-height-8))
        return CGRect(x:side == .left ? nearX:nearX-width,y:y,width:width,height:height)
    }
    static func arrowOffset(in preview:CGRect,rowCenterY:CGFloat)->CGFloat {
        let margin=min(preview.height/2,DesktopGlassAppearance.cardRadius+calloutHalfHeight)
        return max(margin,min(preview.maxY-rowCenterY,preview.height-margin))
    }
    static func position(centerY:CGFloat,in screen:CGRect)->Double {
        let travel=max(1,screen.height-min(48,screen.height))
        return max(0,min(1,Double((centerY-screen.minY-24)/travel)))
    }
}
