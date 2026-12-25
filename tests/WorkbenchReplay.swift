import AppKit
import Darwin
import SwiftUI

#if PULSE_DESKTOP_PREVIEW
/// Process-local measurements only. These counters exclude the display, other
/// processes and the hardware. A missing/zero energy counter is not a zero cost.
private struct PulseCounters {
    let energy: UInt64?
    let instructions: UInt64?
    let wakeups: UInt64?
    let cpu: Double

    init() {
        var times = rusage()
        getrusage(RUSAGE_SELF, &times)
        cpu = Double(times.ru_utime.tv_sec + times.ru_stime.tv_sec) * 1000 +
            Double(times.ru_utime.tv_usec + times.ru_stime.tv_usec) / 1000
        var usage = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0)
            }
        }
        energy = result == 0 && usage.ri_energy_nj > 0 ? usage.ri_energy_nj : nil
        instructions = result == 0 && usage.ri_instructions > 0 ? usage.ri_instructions : nil
        wakeups = result == 0 ? usage.ri_interrupt_wkups : nil
    }

    func report(_ name: String, since start: PulseCounters, elapsed: Double, count: Int) {
        func delta(_ new: UInt64?, _ old: UInt64?) -> String {
            guard let new, let old, new >= old else { return "NA" }
            return String(new - old)
        }
        print("replay \(name) count \(count) elapsed_s \(String(format: "%.3f", elapsed)) " +
              "cpu_ms \(String(format: "%.3f", cpu - start.cpu)) energy_nj \(delta(energy, start.energy)) " +
              "instructions \(delta(instructions, start.instructions)) interrupts \(delta(wakeups, start.wakeups))")
        fflush(stdout)
    }
}

@MainActor enum WorkbenchReplay {
    static func run() throws {
        let directory = PulsePaths.data
        let store = PulseConfigurationStore(directory: directory)
        _ = try store.migrate(legacySignature: nil)
        let model = PulseModel(startMonitoring: false, configurationDirectory: directory)
        let base = WorkbenchChecks.sample()
        model.running = true
        model.snapshot = base
        model.route = .overview
        let content = Dashboard(model: model).environment(\.locale, Locale(identifier: "zh_CN"))
            .environment(\.colorScheme, .light).frame(width: 1024, height: 700)
        let host = NSHostingView(rootView: content)
        let panel = NSPanel(contentRect: NSRect(x: 40, y: 40, width: 1024, height: 700),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.appearance = NSAppearance(named: .aqua)
        panel.contentView = host
        panel.orderFront(nil)
        defer { panel.orderOut(nil) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.65))
        for scenario in ["heartbeat", "updates"] {
            var sample = base
            let count = 40
            let period = 0.1
            let start = Date()
            let clock = ProcessInfo.processInfo.systemUptime
            let before = PulseCounters()
            var visible = 0
            for step in 1...count {
                // Two traces use the same input clocks. One changes only the
                // heartbeat, the other really changes task counters on every tick.
                sample.generatedAt = start.timeIntervalSince1970 + Double(step) * period
                if scenario == "updates" { sample.tasks[0].tokensUsed = 135_714 + 1_000 * step }
                model.snapshot = sample
                host.layoutSubtreeIfNeeded()
                panel.displayIfNeeded()
                RunLoop.main.run(until: start.addingTimeInterval(Double(step) * period))
                if panel.occlusionState.contains(.visible) { visible += 1 }
            }
            let after = PulseCounters()
            after.report(scenario, since: before, elapsed: ProcessInfo.processInfo.systemUptime - clock, count: count)
            print("surface_visible \(visible) final_tokens \(model.snapshot.tasks[0].tokensUsed ?? -1)")
            precondition(model.snapshot.tasks[0].tokensUsed == (scenario == "heartbeat" ? 135_714 : 175_714))
        }
    }
}
#endif
