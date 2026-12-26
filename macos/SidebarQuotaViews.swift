import SwiftUI

struct SidebarQuotaReadout: Identifiable {
    let id: String
    let name: String
    let weekly: AntigravityQuotaWindow?
    let fiveHour: AntigravityQuotaWindow?

    static func quick(snapshot: PulseSnapshot, running: Bool, antigravity: Bool) -> [Self] {
        func codex(_ label: String) -> AntigravityQuotaWindow? {
            guard running, !snapshot.stale, let window = snapshot.mainWindows.first(where: { $0.label == label })
            else { return nil }
            return AntigravityQuotaWindow(id: window.id, remaining: window.remaining, reset: window.reset)
        }
        var rows = [Self(id: "codex", name: "Codex", weekly: codex("每周"), fiveHour: codex("5 小时"))]
        if antigravity {
            let groups = running && snapshot.antigravity?.isFresh == true ? snapshot.antigravity?.groups ?? [] : []
            for (id, name) in [("gemini", "Gemini"), ("claude-gpt", "Claude / GPT")] {
                let group = groups.first { $0.id == id }
                rows.append(Self(id: id, name: name, weekly: group?.windows.first { $0.id == "weekly" },
                                 fiveHour: group?.windows.first { $0.id == "5h" }))
            }
        }
        return rows
    }

    var accessibilityName: String { id == "codex" ? name : "Antigravity · " + name }
    var centerNumber: String { centerNumber(precision: .automatic) }

    func centerNumber(precision: QuotaPrecision) -> String {
        precision.number((weekly ?? fiveHour)?.remaining)
    }

    func summary(showReset: Bool, precision: QuotaPrecision = .automatic) -> String {
        let values = [(L("每周", "Weekly"), weekly), (L("5 小时", "5 hours"), fiveHour)].compactMap { label, window -> String? in
            guard let window, window.remaining.isFinite else { return nil }
            let number = precision.number(window.remaining)
            var line = L("\(label)剩余百分之\(number)", "\(label) · \(number) percent left")
            if showReset, let reset = window.reset, reset.isFinite, reset > 0 {
                let when = Date(timeIntervalSince1970: reset).formatted(.dateTime.locale(PulseL10n.locale).month().day().hour().minute())
                line += L(" · \(when) 重置", " · Resets \(when)")
            }
            return line
        }
        return values.isEmpty ? L("额度待更新", "Quota pending") : values.joined(separator: "\n")
    }
}

struct SidebarQuotaPanel: View {
    let rows: [SidebarQuotaReadout]
    let layout: SidebarLayout
    let showReset: Bool
    var style: SidebarStyle = .glass
    var status: String? = nil
    var openWorkbench: () -> Void = {}
    var openSettings: () -> Void = {}
    var close: () -> Void = {}
    @Environment(\.ringOuterColor) private var outer
    @Environment(\.ringInnerColor) private var inner
    @Environment(\.quotaPrecision) private var precision
    @Environment(\.colorScheme) private var scheme
    private var ink: Color { scheme == .dark ? Color(white: 0.96) : Color(white: 0.11) }
    private var floatsOnGlass: Bool { layout.showsDials && style == .glass }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                control(L("打开额度工作台", "Open Quota & Usage"), symbol: "arrow.up.left.and.arrow.down.right", action: openWorkbench)
                if !floatsOnGlass { Spacer(minLength: 0) }
                if let status {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(ink.opacity(0.7)).help(status).accessibilityLabel(status)
                }
                control(L("侧边栏与额度来源设置", "Sidebar and quota sources"), symbol: "slider.horizontal.3", action: openSettings)
                control(L("收起侧边栏（Esc）", "Close sidebar (Esc)"), symbol: "xmark", action: close)
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, floatsOnGlass ? 5 : 0)
            .background { if floatsOnGlass { Capsule().fill(ink.opacity(0.08)) } }
            ScrollView {
                switch layout {
                case .vertical:
                    VStack(spacing: 12) { ForEach(rows) { ringTile($0) } }.frame(maxWidth: .infinity)
                case .horizontal:
                    HStack(spacing: 6) {
                        ForEach(rows) { row in ringTile(row).frame(maxWidth: .infinity) }
                    }
                case .bars:
                    VStack(alignment: .leading, spacing: 8) { ForEach(rows) { barTile($0) } }
                case .detail:
                    EmptyView()
                }
            }
            .scrollIndicators(.hidden)
            if layout.showsDials {
                HStack(spacing: 6) {
                    Label(L("每周", "Weekly"), systemImage: "circle")
                        .foregroundStyle(outer)
                    if rows.contains(where: { $0.fiveHour != nil }) {
                        Label(L("5 小时", "5 hr"), systemImage: "circle.dotted")
                            .foregroundStyle(inner)
                    }
                }
                .font(.system(size: 9, weight: .medium))
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, floatsOnGlass ? 7 : 0)
                .padding(.vertical, floatsOnGlass ? 3 : 0)
                .background { if floatsOnGlass { Capsule().fill(ink.opacity(0.08)) } }
                .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .foregroundStyle(ink)
    }

    private func control(_ name: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).foregroundStyle(ink).frame(width: 20, height: 23).contentShape(Rectangle())
        }
            .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }

    private func ringTile(_ row: SidebarQuotaReadout) -> some View {
        let summary = row.summary(showReset: showReset, precision: precision)
        return VStack(spacing: 4) {
            DesktopGlassSurface(style: style, radius: 32) {
                SidebarQuotaDial(row:row,outer:outer,inner:inner,diameter:64)
            }.frame(width: 64, height: 64)
            Text(row.name).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
                .padding(.horizontal, floatsOnGlass ? 6 : 0)
                .padding(.vertical, floatsOnGlass ? 2 : 0)
                .background { if floatsOnGlass { Capsule().fill(ink.opacity(0.08)) } }
        }
        .padding(.vertical, 2)
        .help(row.accessibilityName + "\n" + summary)
        .accessibilityElement(children: .ignore).accessibilityLabel(row.accessibilityName)
        .accessibilityValue(summary)
    }

    private func barTile(_ row: SidebarQuotaReadout) -> some View {
        let summary = row.summary(showReset: showReset, precision: precision)
        return VStack(alignment: .leading, spacing: 5) {
            Text(row.name).font(.system(size: 12, weight: .semibold))
            bar(L("每周", "Weekly"), value: row.weekly?.remaining, tint: outer)
            if let short = row.fiveHour { bar(L("5 小时", "5 hr"), value: short.remaining, tint: inner) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
        .help(row.accessibilityName + "\n" + summary)
        .accessibilityElement(children: .ignore).accessibilityLabel(row.accessibilityName)
        .accessibilityValue(summary)
    }

    private func bar(_ name: String, value: Double?, tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(name).frame(width: PulseL10n.english ? 38 : 32, alignment: .leading).foregroundStyle(ink.opacity(0.7))
            GeometryReader { geometry in
                let fraction = DesktopQuotaValue(remaining: value, fresh: true).fraction
                Capsule().fill(tint.opacity(0.16)).overlay(alignment: .leading) {
                    Capsule().fill(tint).frame(width: geometry.size.width * fraction)
                }
            }.frame(height: 4)
            Text(precision.number(value))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: precision == .whole ? 28 : 42, alignment: .trailing)
        }.font(.system(size: 10, weight: .medium))
    }
}

struct AntigravityQuotaList: View {
    let sample: AntigravityQuotaSnapshot?
    let running: Bool
    var showReset = true
    @Environment(\.ringOuterColor) private var outer
    @Environment(\.ringInnerColor) private var inner
    @Environment(\.quotaPrecision) private var precision

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Antigravity").font(.headline)
            if running, let sample, sample.isFresh, !sample.groups.isEmpty {
                ForEach(sample.groups) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.title).font(.callout.weight(.medium))
                        ForEach(group.windows) { window in
                            let title = window.id == "weekly" ? L("每周", "Weekly") : L("5 小时", "5 hours")
                            let tint = window.id == "weekly" ? outer : inner
                            VStack(alignment: .leading, spacing: 4) {
                                LabeledContent(title, value: precision.percent(window.remaining))
                                    .font(.caption).monospacedDigit()
                                WorkbenchMeter(fraction: window.remaining / 100, tint: tint)
                                if showReset, let reset = window.reset, reset > 0 {
                                    Text(L("\(workbenchDate(reset)) 重置", "Resets \(workbenchDate(reset))")).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } else {
                Text(running ? sample?.error.map(PulseL10n.message) ?? L("等待 Antigravity 额度同步", "Waiting for Antigravity quota") : L("监控已暂停", "Monitoring paused"))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Shared geometry for the expandable quota panel and the docked vertical rail.
struct SidebarQuotaStroke:View {
    let fraction:Double
    let tint:Color
    let diameter:CGFloat

    var body:some View {
        let width=max(2,diameter*2.8/64)
        Circle().stroke(tint.opacity(0.18),lineWidth:width)
            .overlay {
                if fraction>=1 {
                    Circle().stroke(tint,lineWidth:width)
                } else if fraction>0 {
                    Circle().trim(from:0,to:fraction)
                        .stroke(tint,style:StrokeStyle(lineWidth:width,lineCap:.round))
                        .rotationEffect(.degrees(-90))
                }
            }.padding(diameter*6/64)
    }
}

struct SidebarQuotaDial:View {
    let row:SidebarQuotaReadout
    let outer:Color
    let inner:Color
    let diameter:CGFloat
    var showsStaticDots=false
    @Environment(\.quotaPrecision) private var precision

    var body:some View {
        let weekly=DesktopQuotaValue(remaining:row.weekly?.remaining,fresh:true).fraction
        let number = row.centerNumber(precision: precision)
        let withDots = row.fiveHour != nil || showsStaticDots
        let wide = number.count > 3
        ZStack {
            SidebarQuotaStroke(fraction:weekly,tint:outer,diameter:diameter)
            if withDots {
                // Leave the center free for up to six characters even on the 44 pt rail.
                dots.padding(diameter * (wide ? 10 : 12) / 64)
            }
            SidebarDialNumber(number: number, diameter: diameter, withDots: withDots)
                .foregroundStyle(number == "—" ? Color.secondary : row.weekly != nil ? outer : inner)
        }.frame(width:diameter,height:diameter)
    }

    private var dots:some View {
        let count=24
        let filled=row.fiveHour.map{DesktopQuotaValue(remaining:$0.remaining,fresh:true).fraction*Double(count)}
        let dotRadius=diameter*1.2/64
        return Canvas { context,size in
            let radius=min(size.width,size.height)/2-dotRadius
            for index in 0..<count {
                let angle = 2 * Double.pi * Double(index) / Double(count) - Double.pi / 2
                let x = size.width / 2 + radius * cos(angle)
                let y = size.height / 2 + radius * sin(angle)
                let path=Path(ellipseIn:CGRect(x:x-dotRadius,y:y-dotRadius,width:2*dotRadius,height:2*dotRadius))
                let tint=filled.map{inner.opacity(0.23+0.70*min(1,max(0,$0-Double(index))))}
                    ?? Color.secondary.opacity(0.65)
                context.fill(path,with:.color(tint))
            }
        }
    }
}

struct SidebarDialNumber: View {
    let number: String
    let diameter: CGFloat
    var withDots = false

    var body: some View {
        Text(number)
            .font(.system(size: diameter * 0.32, weight: .semibold, design: .rounded))
            .fontWidth(number.count >= 5 ? .condensed : .standard)
            .monospacedDigit().lineLimit(1).allowsTightening(true).minimumScaleFactor(0.38)
            .frame(width: diameter * (withDots ? 0.59 : 0.70))
    }
}
