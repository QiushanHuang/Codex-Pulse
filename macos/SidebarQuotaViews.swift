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
    var centerNumber: String {
        DesktopQuotaValue(remaining: (weekly ?? fiveHour)?.remaining, fresh: true).number
    }

    func summary(showReset: Bool) -> String {
        let values = [("每周", weekly), ("5 小时", fiveHour)].compactMap { label, window -> String? in
            guard let window, window.remaining.isFinite else { return nil }
            let number = DesktopQuotaValue(remaining: window.remaining, fresh: true).number
            var line = "\(label)剩余百分之\(number)"
            if showReset, let reset = window.reset, reset > 0 {
                line += " · " + Date(timeIntervalSince1970: reset).formatted(date: .abbreviated, time: .shortened) + " 重置"
            }
            return line
        }
        return values.isEmpty ? "额度待更新" : values.joined(separator: "\n")
    }
}

private func quotaPercent(_ value: Double) -> String {
    value.isFinite ? String(format: "%.0f%%", min(100, max(0, value))) : "—"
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
    @Environment(\.colorScheme) private var scheme
    private var ink: Color { scheme == .dark ? Color(white: 0.96) : Color(white: 0.11) }
    private var floatsOnGlass: Bool { layout.showsDials && style == .glass }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                control("打开额度工作台", symbol: "arrow.up.left.and.arrow.down.right", action: openWorkbench)
                if !floatsOnGlass { Spacer(minLength: 0) }
                if let status {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(ink.opacity(0.7)).help(status).accessibilityLabel(status)
                }
                control("侧边栏与额度来源设置", symbol: "slider.horizontal.3", action: openSettings)
                control("收起侧边栏（Esc）", symbol: "xmark", action: close)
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
                    Label("每周", systemImage: "circle")
                        .foregroundStyle(outer)
                    if rows.contains(where: { $0.fiveHour != nil }) {
                        Label("5 小时", systemImage: "circle.dotted")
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
        VStack(spacing: 4) {
            DesktopGlassSurface(style: style, radius: 32) {
                SidebarQuotaDial(row:row,outer:outer,inner:inner,diameter:64)
            }.frame(width: 64, height: 64)
            Text(row.name).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
                .padding(.horizontal, floatsOnGlass ? 6 : 0)
                .padding(.vertical, floatsOnGlass ? 2 : 0)
                .background { if floatsOnGlass { Capsule().fill(ink.opacity(0.08)) } }
        }
        .padding(.vertical, 2)
        .help(row.accessibilityName + "\n" + row.summary(showReset: showReset))
        .accessibilityElement(children: .ignore).accessibilityLabel(row.accessibilityName)
        .accessibilityValue(row.summary(showReset: showReset))
    }

    private func barTile(_ row: SidebarQuotaReadout) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(row.name).font(.system(size: 12, weight: .semibold))
            bar("每周", value: row.weekly?.remaining, tint: outer)
            if let short = row.fiveHour { bar("5 小时", value: short.remaining, tint: inner) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11))
        .help(row.accessibilityName + "\n" + row.summary(showReset: showReset))
        .accessibilityElement(children: .ignore).accessibilityLabel(row.accessibilityName)
        .accessibilityValue(row.summary(showReset: showReset))
    }

    private func bar(_ name: String, value: Double?, tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(name).frame(width: 32, alignment: .leading).foregroundStyle(ink.opacity(0.7))
            GeometryReader { geometry in
                let fraction = DesktopQuotaValue(remaining: value, fresh: true).fraction
                Capsule().fill(tint.opacity(0.16)).overlay(alignment: .leading) {
                    Capsule().fill(tint).frame(width: geometry.size.width * fraction)
                }
            }.frame(height: 4)
            Text(DesktopQuotaValue(remaining: value, fresh: true).number)
                .monospacedDigit().frame(width: 28, alignment: .trailing)
        }.font(.system(size: 10, weight: .medium))
    }
}

struct AntigravityQuotaList: View {
    let sample: AntigravityQuotaSnapshot?
    let running: Bool
    var showReset = true
    @Environment(\.ringOuterColor) private var outer
    @Environment(\.ringInnerColor) private var inner

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Antigravity").font(.headline)
            if running, let sample, sample.isFresh, !sample.groups.isEmpty {
                ForEach(sample.groups) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.title).font(.callout.weight(.medium))
                        ForEach(group.windows) { window in
                            let title = window.id == "weekly" ? "每周" : "5 小时"
                            let tint = window.id == "weekly" ? outer : inner
                            VStack(alignment: .leading, spacing: 4) {
                                LabeledContent(title, value: quotaPercent(window.remaining))
                                    .font(.caption).monospacedDigit()
                                WorkbenchMeter(fraction: window.remaining / 100, tint: tint)
                                if showReset, let reset = window.reset, reset > 0 {
                                    Text("\(workbenchDate(reset)) 重置").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } else {
                Text(running ? sample?.error ?? "等待 Antigravity 额度同步" : "监控已暂停")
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

    var body:some View {
        let weekly=DesktopQuotaValue(remaining:row.weekly?.remaining,fresh:true).fraction
        ZStack {
            SidebarQuotaStroke(fraction:weekly,tint:outer,diameter:diameter)
            if row.fiveHour != nil || showsStaticDots {
                dots.padding(diameter*12/64)
            }
            Text(row.centerNumber)
                .font(.system(size:diameter*0.32,weight:.semibold,design:.rounded)).monospacedDigit()
                .foregroundStyle(row.centerNumber=="—" ? Color.secondary:row.weekly != nil ? outer:inner)
                .minimumScaleFactor(0.65).lineLimit(1).padding(diameter*0.18)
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
