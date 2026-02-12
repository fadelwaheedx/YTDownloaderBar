import Foundation

struct LaunchPerformanceSnapshot {
    let targetMilliseconds: Double
    let measuredMilliseconds: Double?

    var isWithinTarget: Bool? {
        guard let measuredMilliseconds else { return nil }
        return measuredMilliseconds <= targetMilliseconds
    }

    var summary: String {
        guard let measuredMilliseconds else {
            return "Launch metric pending (target < \(Int(targetMilliseconds))ms)"
        }
        let status = isWithinTarget == true ? "within target" : "above target"
        return String(
            format: "Launch to menu bar ready: %.1fms (%@, target < %.0fms)",
            measuredMilliseconds,
            status,
            targetMilliseconds
        )
    }
}

final class LaunchPerformanceTracker {
    static let shared = LaunchPerformanceTracker()

    private let lock = NSLock()
    private let processStartUptime: TimeInterval
    private var statusBarReadyMilliseconds: Double?
    private let targetMilliseconds: Double

    init(
        processStartUptime: TimeInterval = ProcessInfo.processInfo.systemUptime,
        targetMilliseconds: Double = 400
    ) {
        self.processStartUptime = processStartUptime
        self.targetMilliseconds = targetMilliseconds
    }

    func markStatusBarReady(nowUptime: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        let measured = max(0, (nowUptime - processStartUptime) * 1000)
        lock.lock()
        defer { lock.unlock() }
        // Keep the first observed value as the cold-launch metric.
        if statusBarReadyMilliseconds == nil {
            statusBarReadyMilliseconds = measured
        }
    }

    func snapshot() -> LaunchPerformanceSnapshot {
        lock.lock()
        let measured = statusBarReadyMilliseconds
        lock.unlock()
        return LaunchPerformanceSnapshot(
            targetMilliseconds: targetMilliseconds,
            measuredMilliseconds: measured
        )
    }
}
