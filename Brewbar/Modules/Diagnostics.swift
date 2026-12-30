import Darwin
import Foundation
import IOKit
import IOKit.storage
import Network
import Observation

/// The result of macOS's own speed test, in megabits a second.
struct SpeedTest: Equatable, Sendable {
    var down: Double
    var up: Double
    /// Milliseconds.
    var delay: Double?

    static func parse(_ data: Data) -> SpeedTest? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let down = root["dl_throughput"] as? Double, let up = root["ul_throughput"] as? Double, down > 0 else { return nil }
        return SpeedTest(down: down / 1e6, up: up / 1e6, delay: root["base_rtt"] as? Double)
    }

    /// Runs only when the user asks. It takes about 20 seconds and moves real data.
    static func run() async -> SpeedTest? {
        await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/networkQuality")
            process.arguments = ["-c"]
            let output = Pipe()
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return parse(data)
        }.value
    }
}

/// Holds the test while pages come and go.
@MainActor @Observable
final class SpeedTester {
    enum State: Equatable {
        case idle, running, failed
        case done(SpeedTest)
    }

    var state = State.idle

    func run() {
        guard state != .running else { return }
        state = .running
        Task { state = await SpeedTest.run().map(State.done) ?? .failed }
    }
}

/// How long the internet takes to answer, from one plain connection. Only measured while its page is open.
enum InternetDelay {
    static func measure() async -> Double? {
        let connection = NWConnection(host: "1.1.1.1", port: 443, using: .tcp)
        defer { connection.cancel() }
        let start = ContinuousClock.now
        let isReady = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                let (states, stream) = AsyncStream.makeStream(of: NWConnection.State.self)
                connection.stateUpdateHandler = { stream.yield($0) }
                connection.start(queue: .global(qos: .userInitiated))
                for await state in states {
                    if case .ready = state { return true }
                    if case .failed = state { return false }
                }
                return false
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(3))
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
        let time = (ContinuousClock.now - start).components
        return isReady ? Double(time.seconds) * 1000 + Double(time.attoseconds) / 1e15 : nil
    }
}

/// Bytes a second read from and written to all disks.
struct DiskActivity: Equatable, Sendable {
    var reading: Double
    var writing: Double
}

struct DiskSampler {
    private var last: (read: UInt64, written: UInt64, time: TimeInterval)?

    mutating func read() -> DiskActivity? {
        let now = ProcessInfo.processInfo.systemUptime, total = Self.totals()
        defer { last = (total.read, total.written, now) }
        // A disk that was removed takes its count with it. Skip that step instead of showing nonsense.
        guard let last, now > last.time, total.read >= last.read, total.written >= last.written else { return nil }
        return DiskActivity(reading: Double(total.read - last.read) / (now - last.time),
                            writing: Double(total.written - last.written) / (now - last.time))
    }

    private static func totals() -> (read: UInt64, written: UInt64) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOBlockStorageDriverClass), &iterator) == KERN_SUCCESS
        else { return (0, 0) }
        defer { IOObjectRelease(iterator) }
        var result: (read: UInt64, written: UInt64) = (0, 0)
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let property = IORegistryEntryCreateCFProperty(service, kIOBlockStorageDriverStatisticsKey as CFString, kCFAllocatorDefault, 0)
            guard let statistics = property?.takeRetainedValue() as? [String: Any] else { continue }
            result.read += (statistics[kIOBlockStorageDriverStatisticsBytesReadKey] as? NSNumber)?.uint64Value ?? 0
            result.written += (statistics[kIOBlockStorageDriverStatisticsBytesWrittenKey] as? NSNumber)?.uint64Value ?? 0
        }
        return result
    }
}
