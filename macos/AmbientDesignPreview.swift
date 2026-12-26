import SwiftUI
import JavaScriptCore

@MainActor
final class AmbientPreviewRenderer:ObservableObject {
    struct Input: Equatable {
        let id: String
        let at: Double
        var value: [String: Any] { ["id": Int(id).map { $0 as Any } ?? id, "at": at] }
    }

    private var context: JSContext?
    private var prepare: JSValue?
    private var renderer: JSValue?
    private var settings: LightPreferences?
    private var inputs: [Input] = []
    private(set) var available = false

    init() {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("backend/scripts/ambient-engine.mjs"),
              let source = try? String(contentsOf: url, encoding: .utf8), let js = JSContext() else { return }
        js.evaluateScript(source.replacingOccurrences(of: "export ", with: ""))
        guard js.exception == nil else { return }
        js.evaluateScript("""
        function preparePreview(id, options) {
            if (options.baseOnly) {
                const colors = lowLightColors(options.lowLight);
                const frame = Object.fromEntries(Object.entries(colors).map(([key, rgb]) =>
                    [key, rgb.map(value => value * options.brightness)]));
                return () => frame;
            }
            const preset = presets.find(p => p.id === id);
            return preset ? createAmbientRenderer(preset, options) : () => ({});
        }
        """)
        context = js
        prepare = js.objectForKeyedSubscript("preparePreview")
        available = js.exception == nil && prepare?.isUndefined == false
    }

    func frame(time: Double, preferences: LightPreferences, events: [Input]) -> [String: AmbientKeysCanvas.RGB] {
        guard available else { return [:] }
        if preferences != settings || events != inputs {
            let options: [String: Any] = ["palette": preferences.ambientPalette, "profile": preferences.ambientProfile,
                "period": preferences.ambientPeriod, "zones": preferences.ambientZones,
                "brightness": preferences.globalBrightness * preferences.otherBrightness,
                "events": events.map(\.value), "lowLight": preferences.lowLight.renderOptions,
                "baseOnly": preferences.lowLight.enabled && !preferences.ambientEnabled]
            renderer = prepare?.call(withArguments: [preferences.ambientPreset, options])
            settings = preferences
            inputs = events
        }
        guard let value = renderer?.call(withArguments: [time])?.toDictionary() else { return [:] }
        var frame: [String: AmbientKeysCanvas.RGB] = [:]
        frame.reserveCapacity(value.count)
        for (key, rgb) in value {
            if let key = key as? String, let rgb = rgb as? [NSNumber], rgb.count == 3 {
                frame[key] = (rgb[0].doubleValue / 255, rgb[1].doubleValue / 255, rgb[2].doubleValue / 255)
            }
        }
        return frame
    }
}

struct AmbientDesignPreview:View {
    @ObservedObject var model:PulseModel
    var previewWidth:CGFloat?=nil
    @StateObject private var renderer=AmbientPreviewRenderer()
    @State private var events: [AmbientPreviewRenderer.Input] = []
    @State private var paused=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var manuallyPlaying=false
    @State private var visible=false
    @State private var settleAt=Date.distantPast
    @State private var reactiveAnimating=false
    @State private var heldTime=0.0
    @State private var offset=0.0
    private var preset:AmbientPreset? {AmbientCatalog.shared.presets.first{$0.id==model.preferences.ambientPreset}}
    private var baseOnly:Bool {model.preferences.lowLight.enabled && !model.preferences.ambientEnabled}
    private var reactive:Bool {preset?.category == "reactive" && !baseOnly}
    private var stopped: Bool { paused || (reduceMotion && !manuallyPlaying) }
    private var responseDuration: Double {
        PreviewAnimationPolicy.responseDuration(effect: preset?.effect, period: model.preferences.ambientPeriod)
    }
    private func time(_ date:Date)->Double {stopped ? heldTime:date.timeIntervalSinceReferenceDate-offset}
    private func press(_ id: String) {
        let t = time(Date())
        events = Array(events.filter { t - $0.at < 8 }.suffix(63)) + [.init(id: id, at: t)]
        scheduleSettle()
    }
    private func scheduleSettle(){
        let remaining=max(0,(events.map(\.at).max() ?? 0)+responseDuration-time(Date()))
        reactiveAnimating=remaining>0
        settleAt=Date().addingTimeInterval(remaining)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:8){
            TimelineView(.animation(minimumInterval:1/15,paused:stopped || !visible || baseOnly || model.preferences.globalBrightness * model.preferences.otherBrightness == 0 || (preset?.category != "loop" && !(reactive && reactiveAnimating)))){timeline in
                let t=time(timeline.date)
                let frame = renderer.frame(time: t, preferences: model.preferences, events: events)
                AmbientKeysCanvas { keyID in frame[keyID] ?? (0.07, 0.08, 0.10) }
            }
            .aspectRatio(24.8 / 6.5, contentMode: .fit)
            .frame(width: previewWidth, height: previewWidth.map { $0 * 6.5 / 24.8 })
            .overlay {
                if reactive { AmbientKeyTargets(actionName: L("模拟按键", "Simulate keypress"), press: press).disabled(stopped) }
            }
            HStack {
                if !baseOnly && (reactive || preset?.category == "loop") {
                    Button(stopped ? L("播放预览", "Play"):L("暂停预览", "Pause")){
                        if stopped {
                            offset=Date().timeIntervalSinceReferenceDate-heldTime
                            manuallyPlaying=true;paused=false;scheduleSettle()
                        } else {heldTime=time(Date());paused=true}
                    }.controlSize(.small)
                }
                if reactive {
                    Button(L("模拟 G1–G5", "Simulate G1–G5")){
                        let t=time(Date());events=(1...5).map{.init(id:"G\($0)",at:t+Double($0-1)*0.4)};scheduleSettle()
                    }.controlSize(.small).disabled(stopped)
                    Button(L("模拟主键输入", "Simulate typing")){
                        let t=time(Date());events=[4,22,7,9,10,11,13,14,15,44].enumerated().map{.init(id:String($0.element),at:t+Double($0.offset)*0.18)};scheduleSettle()
                    }.controlSize(.small).disabled(stopped)
                }
            }
            if !renderer.available {
                Text(L("预览引擎不可用，请检查应用资源。", "Preview unavailable. Check the app resources.")).font(.caption).foregroundStyle(.secondary)
            } else if reactive {
                Text(L("点击键帽只模拟画面，不发送按键。", "Click a key to preview the effect. No keystrokes are sent.")).font(.caption).foregroundStyle(.secondary)
            }
        }.background(PreviewVisibility {visible=$0}).onDisappear {visible=false}
        .onChange(of:model.preferences.ambientPreset){_,_ in events=[];reactiveAnimating=false;settleAt = .distantPast}
        .onChange(of:model.preferences.ambientPeriod){_,_ in if reactive && !stopped { scheduleSettle() }}
        .onChange(of:reduceMotion) { _, enabled in
            if enabled { heldTime=Date().timeIntervalSinceReferenceDate-offset; manuallyPlaying=false }
        }
        .task(id:settleAt) {
            let delay=settleAt.timeIntervalSinceNow
            guard delay>0 else {if !stopped {reactiveAnimating=false};return}
            do {try await Task.sleep(for:.seconds(delay))}catch{return}
            if !stopped {reactiveAnimating=false}
        }
    }
}

/// Both previews paint the same layout. Only the canvas runs at frame rate.
/// Semantic buttons stay in a separate, stable overlay for mouse and VoiceOver.
struct AmbientKeysCanvas: View {
    typealias RGB = (Double, Double, Double)
    let color: (String) -> RGB
    var body: some View {
        Canvas { context, size in
            let scale = size.width / 24.8
            guard scale > 0 else { return }
            for key in AmbientCatalog.shared.keys {
                let rect = key.previewRect(scale)
                let (r, g, b) = color(key.id)
                let shape = Path(roundedRect: rect, cornerRadius: min(rect.height * 0.22, 4))
                context.fill(shape, with: .color(Color(red: r, green: g, blue: b)))
                context.stroke(shape, with: .color(.gray.opacity(key.protected ? 0.3 : 0.6)), lineWidth: 0.55)
                let ink: Color = 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.55 ? .black : .white
                let fit = max(6, (rect.width - 2) / (CGFloat(max(1, key.label.count)) * 0.60))
                let text = Text(key.label).font(.system(size: min(10, scale * 0.50, fit), weight: .medium)).foregroundColor(ink)
                context.draw(text, at: CGPoint(x: rect.midX, y: rect.midY))
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

private extension AmbientKey {
    func previewRect(_ scale: CGFloat) -> CGRect {
        CGRect(x: (x + 1.7) * scale, y: y * scale, width: max(1, (w - 0.09) * scale), height: max(1, (h - 0.1) * scale))
    }
}

struct AmbientKeyTargets: View {
    let actionName: String
    let press: (String) -> Void
    var body: some View {
        GeometryReader { proxy in
            ForEach(AmbientCatalog.shared.keys) { key in
                if !key.protected {
                    let rect = key.previewRect(proxy.size.width / 24.8)
                    Button { press(key.id) } label: {
                        Color.clear.frame(width: rect.width, height: rect.height).contentShape(Rectangle())
                    }.buttonStyle(WorkbenchRowButtonStyle())
                        .accessibilityLabel(key.label + " " + actionName)
                        .help(key.label + " · " + actionName)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
        }
    }
}
