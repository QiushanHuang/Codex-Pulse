import Foundation
import Darwin

@MainActor final class SnapshotObserver {
    private var source:DispatchSourceFileSystemObject?
    private var pending:DispatchWorkItem?
    private var lastSnapshot: PulseFileStamp?
    private var lastDevices: PulseFileStamp?
    private let snapshotURL: URL
    private let devicesURL: URL
    private let changed:()->Void
    init(directory:URL,changed:@escaping ()->Void) {
        snapshotURL = directory.appendingPathComponent("snapshot.json")
        devicesURL = directory.appendingPathComponent("devices.json")
        lastSnapshot = PulseFileStamp(snapshotURL)
        lastDevices = PulseFileStamp(devicesURL)
        self.changed = changed
        let fd=Darwin.open(directory.path,O_EVTONLY)
        guard fd>=0 else{return}
        let source=DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:.write,queue:.main)
        source.setCancelHandler{Darwin.close(fd)}
        source.setEventHandler{[weak self] in MainActor.assumeIsolated {self?.schedule()}}
        self.source=source;source.resume()
    }
    private func schedule() {
        guard pending == nil else { return }
        let snapshot = PulseFileStamp(snapshotURL), devices = PulseFileStamp(devicesURL)
        guard snapshot != lastSnapshot || devices != lastDevices else { return }
        // Schedule once per burst. Rescheduling on every write can starve
        // visible updates when an active task continuously streams events.
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pending = nil
                self.lastSnapshot = PulseFileStamp(self.snapshotURL)
                self.lastDevices = PulseFileStamp(self.devicesURL)
                self.changed()
            }
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: item)
    }
    deinit {pending?.cancel();source?.cancel()}
}

/// Include the inode for atomic replacement and nanosecond precision for quick edits.
struct PulseFileStamp: Equatable {
    private let inode: ino_t
    private let size: off_t
    private let seconds: Int
    private let nanos: Int
    init?(_ url: URL) {
        var value = stat()
        guard stat(url.path, &value) == 0 else { return nil }
        inode = value.st_ino
        size = value.st_size
        seconds = value.st_mtimespec.tv_sec
        nanos = value.st_mtimespec.tv_nsec
    }
}

/// Used on a single serial queue when monitoring, synchronously by the offline harness.
final class PulseSampleReader: @unchecked Sendable {
    struct Sample {
        let snapshot: PulseSnapshot
        let inventory: DeviceInventory?
    }
    let directory: URL
    private var snapshotStamp: PulseFileStamp?
    private var inventoryStamp: PulseFileStamp?
    private var snapshot: PulseSnapshot = .empty
    private var inventory: DeviceInventory?

    init(directory: URL) { self.directory = directory }

    func read() -> Sample {
        let snapshotURL = directory.appendingPathComponent("snapshot.json")
        let next = PulseFileStamp(snapshotURL)
        if snapshotStamp != next {
            snapshot = next == nil ? .empty : PulseSnapshot.read(from: directory)
            snapshotStamp = snapshot.generatedAt > 0 ? next : nil
        }
        let devicesURL = directory.appendingPathComponent("devices.json")
        let deviceStamp = PulseFileStamp(devicesURL)
        if inventoryStamp != deviceStamp {
            inventory = (try? Data(contentsOf: devicesURL)).flatMap { try? JSONDecoder().decode(DeviceInventory.self, from: $0) }
            inventoryStamp = inventory == nil ? nil : deviceStamp
        }
        return Sample(snapshot: snapshot, inventory: inventory)
    }
}

/// A heartbeat still updates the exact timestamp that guards actions. Only refresh
/// views when the displayed minute, a freshness boundary, or the payload changes.
struct PulseDisplayTime: Equatable {
    let minute: Double
    let day: Date
    let tasksStale: Bool
    let usageStale: Bool
    let providerFresh: Bool
    let deviceStale: Bool
    let resetsDue: Int

    init(_ snapshot: PulseSnapshot, inventory: DeviceInventory, now: Date = .now) {
        minute = floor(snapshot.generatedAt / 60)
        day = Calendar.current.startOfDay(for: now)
        let time = now.timeIntervalSince1970
        tasksStale = snapshot.generatedAt <= 0 || time - snapshot.generatedAt > 30
        usageStale = time - (snapshot.usageAt ?? 0) > 660
        providerFresh = snapshot.antigravity.map { time - $0.at < 180 } ?? false
        deviceStale = inventory.isStale(now: time)
        resetsDue = snapshot.windows.filter { ($0.reset ?? .infinity) <= time }.count
    }
}
