import Foundation

/// Detects services that macOS relaunches faster than they can be useful, and
/// puts them on a cooldown instead of fighting launchd in a tight loop.
///
/// Repeatedly killing a job that launchd restarts immediately is worse than
/// leaving it alone: every restart re-runs expensive setup work (re-opening the
/// Photos database, rebuilding a Spotlight index shard, re-loading speech
/// models), which is exactly what makes the Mac feel sluggish while the guard
/// is on.
public struct FlapGuard: Sendable {
    public static let defaultWindow: TimeInterval = 60
    public static let defaultLimit = 5
    public static let defaultCooldown: TimeInterval = 180

    public let window: TimeInterval
    public let limit: Int
    public let cooldown: TimeInterval

    private var history: [String: [Date]] = [:]
    public private(set) var cooldowns: [String: Date] = [:]

    public init(
        window: TimeInterval = FlapGuard.defaultWindow,
        limit: Int = FlapGuard.defaultLimit,
        cooldown: TimeInterval = FlapGuard.defaultCooldown
    ) {
        self.window = window
        self.limit = limit
        self.cooldown = cooldown
    }

    /// Drops expired cooldowns and old kill timestamps.
    public mutating func prune(now: Date = Date()) {
        cooldowns = cooldowns.filter { $0.value > now }
        for (ruleID, times) in history {
            let recent = times.filter { now.timeIntervalSince($0) <= window }
            history[ruleID] = recent.isEmpty ? nil : recent
        }
    }

    /// Records kills for this sweep and returns the rules that just entered cooldown.
    @discardableResult
    public mutating func record(kills ruleIDs: [String], now: Date = Date()) -> [String] {
        prune(now: now)

        var newlyCooled: [String] = []
        for ruleID in Set(ruleIDs) {
            history[ruleID, default: []].append(now)
            if (history[ruleID]?.count ?? 0) >= limit, cooldowns[ruleID] == nil {
                cooldowns[ruleID] = now.addingTimeInterval(cooldown)
                newlyCooled.append(ruleID)
            }
        }
        return newlyCooled
    }

    /// Rules that must not be killed right now.
    public func skipSet(at now: Date = Date()) -> Set<String> {
        Set(cooldowns.filter { $0.value > now }.keys)
    }

    public func remaining(for ruleID: String, at now: Date = Date()) -> TimeInterval? {
        guard let until = cooldowns[ruleID], until > now else { return nil }
        return until.timeIntervalSince(now)
    }
}
