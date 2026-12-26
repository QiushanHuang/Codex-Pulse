import Foundation
import SwiftUI
import Charts

struct UsageDay:Codable,Equatable {let date:String;let tokens:Int}
struct AccountUsage:Codable,Equatable {let days:[UsageDay];let lifetimeTokens:Int?}

enum SidebarTokenPeriod: String, CaseIterable, Identifiable {
    case today, month, total
    var id: String { rawValue }
    var title: String {
        switch self {
        case .today: return L("今日", "Today")
        case .month: return L("本月", "Month")
        case .total: return L("累计", "All time")
        }
    }
}

/// Only generate keys for real local calendar days. This avoids a full
/// DateFormatter parse/round-trip per service record, and rejects malformed
/// or out-of-range dates without relying on lenient normalization.
struct UsageDayIndex {
    private var entries: [String: Int] = [:]
    private var duplicates: Set<String> = []
    let calendar: Calendar
    let today: Date

    init(usage: AccountUsage?, now: Date, calendar input: Calendar) {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = input.timeZone
        iso.firstWeekday = 2
        iso.minimumDaysInFirstWeek = 4
        calendar = iso
        today = iso.startOfDay(for: now)
        entries.reserveCapacity(usage?.days.count ?? 0)
        for day in usage?.days ?? [] where day.tokens >= 0 {
            if entries.updateValue(day.tokens, forKey: day.date) != nil { duplicates.insert(day.date) }
        }
    }

    private func key(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return "" }
        return "\(year)-\(month < 10 ? "0" : "")\(month)-\(day < 10 ? "0" : "")\(day)"
    }

    func range(from start: Date, days: Int, countDuplicates: Bool = true) -> UsagePeriodRow {
        var valid = true, total = 0, reported = 0
        let first = key(start)
        var last = first
        for offset in 0..<days {
            if offset > 0, let date = calendar.date(byAdding: .day, value: offset, to: start) { last = key(date) }
            guard let tokens = entries[last] else { continue }
            if duplicates.contains(last) {
                valid = false
                if !countDuplicates { continue }
            }
            reported += 1
            let sum = total.addingReportingOverflow(tokens)
            valid = valid && !sum.overflow
            total = sum.partialValue
        }
        return UsagePeriodRow(id: first, label: days == 1 ? String(first.suffix(5)) : "\(first.suffix(5))–\(last.suffix(5))",
                              tokens: reported == 0 || !valid ? nil : total, reportedDays: reported, expectedDays: days)
    }

    func row(_ period: UsagePeriod, offset: Int = 0) -> UsagePeriodRow {
        if period == .daily {
            return range(from: calendar.date(byAdding: .day, value: -offset, to: today) ?? today, days: 1)
        }
        let monday = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let lower = calendar.date(byAdding: .day, value: -offset * 7, to: monday) ?? monday
        let elapsed = (calendar.dateComponents([.day], from: monday, to: today).day ?? 0) + 1
        return range(from: lower, days: offset == 0 ? elapsed : 7)
    }
}

struct SidebarTokenTotals {
    private let today: Int?
    private let month: Int?
    private let lifetime: Int?
    let monthReportedDays: Int
    let monthElapsedDays: Int

    init(usage: AccountUsage?, now: Date = Date(), calendar input: Calendar = .current) {
        let index = UsageDayIndex(usage: usage, now: now, calendar: input)
        let start = index.calendar.dateInterval(of: .month, for: index.today)?.start ?? index.today
        monthElapsedDays = (index.calendar.dateComponents([.day], from: start, to: index.today).day ?? 0) + 1
        let row = index.range(from: start, days: monthElapsedDays, countDuplicates: false)
        monthReportedDays = row.reportedDays
        month = row.tokens
        today = index.row(.daily).tokens
        lifetime = usage?.lifetimeTokens.flatMap { $0 >= 0 ? $0 : nil }
    }

    func tokens(for period: SidebarTokenPeriod) -> Int? {
        switch period {
        case .today: return today
        case .month: return month
        case .total: return lifetime
        }
    }
}

struct UsagePeriodRow:Identifiable {
    let id:String
    let label:String
    let tokens:Int?
    let reportedDays:Int
    let expectedDays:Int
    var formattedTokens:String {tokens.map{PulseUsageFormat.compact(Double($0))} ?? "—"}
}
enum UsagePeriod:String,CaseIterable,Identifiable {
    case daily,weekly
    var id:String {rawValue}
    var title:String {self == .daily ? L("每天", "Daily"):L("每周", "Weekly")}
    func rows(usage:AccountUsage?,now:Date=Date(),calendar input:Calendar = .current)->[UsagePeriodRow] {
        let index = UsageDayIndex(usage: usage, now: now, calendar: input)
        return (0..<(self == .daily ? 14 : 8)).map { index.row(self, offset: $0) }
    }
}

struct AccountUsageSummary:View {
    let snapshot:PulseSnapshot
    var compact=false
    var showsFreshness=true
    var running = true
    private var stale: Bool { !running || snapshot.usageStale }
    var body:some View {
        let index = UsageDayIndex(usage: snapshot.usage, now: .now, calendar: .current)
        VStack(alignment:.leading,spacing:5) {
            if showsFreshness && stale {
                Text(L("用量待更新", "Usage out of date")).font(.caption).foregroundStyle(.orange)
            }
            HStack(spacing:compact ? 12:24) {
                metric(L("今日 Token", "Tokens today"),row:index.row(.daily))
                Divider()
                metric(L("本周 Token", "This week"),row:index.row(.weekly))
            }.foregroundStyle(stale ? Color.secondary : Color.primary)
        }.fixedSize(horizontal:false,vertical:true)
            .help(L("账号用量来自服务每日记录，本周从周一开始；未返回日期不填零。\(stale ? "当前为历史采样。":"")", "Account usage comes from daily reports. Weeks start on Monday. Missing days are excluded.\(stale ? " Showing previous readings." : "")"))
    }
    private func metric(_ title:String,row:UsagePeriodRow)->some View {
        VStack(alignment:.leading,spacing:compact ? 3:6) {
            Text(title).font(.system(size:compact ? 10:12)).foregroundStyle(.secondary)
            Text(row.formattedTokens).font(.system(size:compact ? 17:28,weight:.semibold,design:.rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.65)
            if !compact && row.reportedDays < row.expectedDays {
                Text(L("已报告 \(row.reportedDays)/\(row.expectedDays) 天", "Days: \(row.reportedDays)/\(row.expectedDays)")).font(.caption).foregroundStyle(.secondary)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct AccountUsageHistory: View {
    let snapshot: PulseSnapshot
    var running = true
    @Environment(\.pulseStyle) private var theme
    @State private var period: UsagePeriod = .daily
    @State private var selectedID: String?
    @State private var showsDetails = false

    var body: some View {
        let rows = period.rows(usage: snapshot.usage)
        let selected = rows.first { $0.id == selectedID } ?? rows[0]
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 5) {
                    Text(L("账号 Token 用量", "Account token usage")).font(.headline)
                    PulseInfo(title: L("账号 Token 用量", "Account token usage"), message: L("用量来自服务返回的每日记录。周一至周日合计，仅计入已报告日期。账号 Token 与本机记录的时段增量分别统计。", "Weekly totals run from Monday to Sunday and include only reported days. Account usage is separate from local token changes over time."))
                    Spacer()
                    if let at = snapshot.usageAt, at > 0 {
                        let sampleDate = Date(timeIntervalSince1970: at).formatted(.dateTime.locale(PulseL10n.locale).month().day().hour().minute())
                        Text(L("采样于 \(sampleDate)", "Sampled \(sampleDate)"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let error = snapshot.usageError {
                    Label(PulseL10n.message(error), systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(workbenchAmber)
                } else if !running || snapshot.usageStale {
                    Label(L("用量待更新 · 上次采样", "Usage out of date · Last sample"), systemImage: "clock").font(.callout).foregroundStyle(workbenchAmber)
                }
                AccountUsageSummary(snapshot: snapshot, showsFreshness: false, running: running)
            }.workbenchCard()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(period == .daily ? L("近 14 天", "Last 14 days") : L("近 8 周", "Last 8 weeks")).font(.title3.weight(.semibold))
                    Spacer()
                    Picker(L("统计周期", "Period"), selection: $period) {
                        ForEach(UsagePeriod.allCases) { Text($0.title).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityLabel(L("统计周期", "Period"))
                }
                if rows.contains(where: { $0.tokens != nil }) {
                    HStack(spacing: 8) {
                        Text(selected.label).foregroundStyle(.secondary)
                        Text(selected.tokens.map { "\($0.formatted()) tokens" } ?? L("用量未提供", "Usage unavailable")).fontWeight(.semibold)
                        if period == .weekly {
                            Text(L("已报告 \(selected.reportedDays)/\(selected.expectedDays) 天", "Days reported: \(selected.reportedDays)/\(selected.expectedDays)")).foregroundStyle(.secondary)
                        }
                    }.font(.callout.monospacedDigit())
                    periodChart(Array(rows.reversed()), selected: selected)
                        .frame(height: 165)
                } else {
                    Text(L("这个时段还没有可用的账号记录。", "No account usage for this period.")).font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 110)
                }
                Divider()
                DisclosureGroup(period == .daily ? L("每日明细", "Daily details") : L("每周明细", "Weekly details"), isExpanded: $showsDetails) {
                    Grid(alignment: .leading, horizontalSpacing: 30, verticalSpacing: 8) {
                        GridRow {
                            Text(L("日期", "Date"))
                            Text(L("已报告天数", "Days reported"))
                            Text(L("Token", "Tokens")).gridColumnAlignment(.trailing)
                        }.foregroundStyle(.secondary)
                        ForEach(rows) { row in
                            GridRow {
                                Text(row.label)
                                Text("\(row.reportedDays)/\(row.expectedDays)")
                                Text(row.tokens.map { $0.formatted() } ?? "—")
                            }.monospacedDigit()
                        }
                    }.font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
                }
            }.workbenchCard()
        }.onChange(of: period) { _, _ in selectedID = nil }
    }

    private func periodChart(_ rows: [UsagePeriodRow], selected: UsagePeriodRow) -> some View {
        let tint: Color = !running || snapshot.usageStale ? .secondary : theme.accent
        return Chart(rows) { row in
            if let tokens = row.tokens, tokens > 0 {
                BarMark(x: .value(L("日期", "Date"), row.id), y: .value(L("Token", "Tokens"), Double(tokens)), width: .ratio(0.63))
                    .foregroundStyle(tint.opacity(selected.id == row.id ? 1 : 0.50))
                    .cornerRadius(3)
                    .annotation(position: .top, spacing: 2) {
                        if period == .weekly && row.reportedDays < row.expectedDays {
                            Text(L("\(row.reportedDays)/\(row.expectedDays) 天", "\(row.reportedDays)/\(row.expectedDays) days")).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
            } else {
                PointMark(x: .value(L("日期", "Date"), row.id), y: .value(L("Token", "Tokens"), 0))
                    .symbol {
                        if row.tokens == 0 { Circle().fill(tint).frame(width: 5, height: 5) }
                        else { Text("—").font(.caption).foregroundStyle(.secondary) }
                    }
                    .accessibilityValue(row.tokens == 0 ? "0 tokens" : L("用量未提供", "Usage unavailable"))
            }
        }
        .chartXScale(domain: rows.map(\.id))
        .chartYScale(domain: 0...max(1, Double(rows.compactMap(\.tokens).max() ?? 0) * 1.08))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { mark in
                AxisGridLine()
                AxisValueLabel(anchor: .trailing) { if let n = mark.as(Double.self) { Text(PulseUsageFormat.compact(n)) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: rows.map(\.id)) { mark in
                AxisValueLabel(anchor: .top) { if let key = mark.as(String.self) { Text(String(key.suffix(5))) } }
            }
        }
        .chartXSelection(value: $selectedID)
        .accessibilityLabel(period == .daily ? L("每日账号 Token 用量", "Daily account token usage") : L("每周账号 Token 用量", "Weekly account token usage"))
    }
}
