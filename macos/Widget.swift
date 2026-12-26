import SwiftUI
import WidgetKit

struct PulseEntry: TimelineEntry {
    let date: Date
    let snapshot: PulseSnapshot
}
struct PulseProvider: TimelineProvider {
    private func entry(_ date: Date, placeholder: Bool = false) -> PulseEntry {
        PulseL10n.use(.saved(in: PulsePaths.data))
        return PulseEntry(date: date, snapshot: placeholder ? .empty : .read())
    }
    func placeholder(in context: Context) -> PulseEntry { entry(Date(), placeholder: true) }
    func getSnapshot(in context: Context, completion: @escaping (PulseEntry) -> Void) {
        completion(entry(Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PulseEntry>) -> Void) {
        let now = Date()
        completion(Timeline(entries: [entry(now)], policy: .after(now.addingTimeInterval(300))))
    }
}
struct WidgetContent: View {
    let entry: PulseEntry
    @Environment(\.widgetFamily) var family
    var body: some View {
        PulseCard(snapshot: entry.snapshot, compact: family == .systemSmall, expanded: family == .systemLarge)
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red:0.055,green:0.11,blue:0.14),Color(red:0.04,green:0.065,blue:0.09)],startPoint:.topLeading,endPoint:.bottomTrailing)
            }
            .widgetURL(URL(string: "codexpulse://dashboard"))
            .environment(\.locale,PulseL10n.locale)
    }
}
@main
struct CodexPulseWidget: Widget {
    init() { PulseL10n.use(.saved(in: PulsePaths.data)) }
    let kind = "CodexPulseWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PulseProvider()) { entry in WidgetContent(entry: entry) }
            .configurationDisplayName("Codex Pulse")
            .description(L("Codex 剩余额度、消耗速度、重置时间与本机任务状态。", "Track quota, consumption, reset times and local tasks."))
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge])
    }
}
