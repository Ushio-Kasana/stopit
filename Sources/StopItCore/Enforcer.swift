import Foundation

public struct EnforcerState: Sendable {
    public var isArmed: Bool = false
    public var isSweeping: Bool = false
    public var power: PowerState = .unknown
    public var decision: EnforcementDecision = .disabled
    public var hits: [ServiceHit] = []
    public var terminatedCount: Int = 0
    public var lastSweep: Date?
    public var log: [ActionLogEntry] = []
    public var enabledRuleCount: Int = 0
    /// Cumulative stops per rule this session, so the UI can prove what was killed.
    public var killCounts: [String: Int] = [:]
    /// Rules currently left alone because they respawn instantly.
    public var cooldowns: [String: Date] = [:]

    public init() {}
}

/// Owns the one-second tick: reads power, asks the policy whether to enforce,
/// and runs a sweep on the configured interval when it is allowed to.
@MainActor
public final class Enforcer {
    public var onStateChange: ((EnforcerState) -> Void)?

    public private(set) var state = EnforcerState()

    private var settings: StopItSettings
    private var rules: [ServiceRule]
    private let powerMonitor: () -> PowerState

    private var timer: Timer?
    private var lastSweep: Date?
    private var reportedAdminRules: Set<String> = []
    private var isSweeping = false
    private var flapGuard = FlapGuard()

    public init(
        settings: StopItSettings,
        rules: [ServiceRule] = ServiceCatalog.allRules,
        powerMonitor: @escaping () -> PowerState = { PowerMonitor.current() }
    ) {
        self.settings = settings
        self.rules = rules
        self.powerMonitor = powerMonitor
        self.state.power = powerMonitor()
        self.state.enabledRuleCount = settings.enabledRuleIDs.count
    }

    public func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        lastSweep = nil
        state.isArmed = false
        state.hits = []
        state.decision = .disabled
        publish()
    }

    public func apply(settings: StopItSettings) {
        self.settings = settings
        tick()
    }

    /// Forget which root-owned services we already warned about (used when rules change).
    public func resetAdminWarnings() {
        reportedAdminRules.removeAll()
    }

    private func tick() {
        let now = Date()
        let power = powerMonitor()
        let decision = settings.policy.decision(now: now, power: power)

        flapGuard.prune(now: now)

        state.power = power
        state.decision = decision
        state.isArmed = settings.guardEnabled
        state.enabledRuleCount = settings.enabledRuleIDs.count
        state.cooldowns = flapGuard.cooldowns

        if !decision.isEnforcing {
            state.hits = []
            lastSweep = nil
        }

        publish()

        guard decision.isEnforcing, !isSweeping else { return }

        if let lastSweep, now.timeIntervalSince(lastSweep) < settings.sweepInterval {
            return
        }
        lastSweep = now
        sweep(skipRuleIDs: flapGuard.skipSet(at: now))
    }

    private func sweep(skipRuleIDs: Set<String>) {
        isSweeping = true
        state.isSweeping = true

        let activeRules = rules.filter { settings.enabledRuleIDs.contains($0.id) }

        Task.detached(priority: .utility) { [weak self] in
            let result = Sweeper.run(rules: activeRules, skipRuleIDs: skipRuleIDs)
            await self?.finishSweep(result)
        }
    }

    private func finishSweep(_ result: SweepResult) {
        isSweeping = false
        apply(result)
    }

    private func apply(_ result: SweepResult) {
        var newEntries = result.log
        let now = Date()

        let terminatedRuleIDs = result.hits.filter { $0.status == .terminated }.map(\.ruleID)
        for ruleID in terminatedRuleIDs {
            state.killCounts[ruleID, default: 0] += 1
        }

        for ruleID in flapGuard.record(kills: terminatedRuleIDs, now: now) {
            let name = rules.first { $0.id == ruleID }?.displayName ?? ruleID
            let minutes = Int((flapGuard.cooldown / 60).rounded())
            newEntries.append(
                ActionLogEntry(
                    kind: .notice,
                    message: "\(name) respawns immediately — leaving it alone for \(minutes) min so it can finish"
                )
            )
        }
        state.cooldowns = flapGuard.cooldowns

        for hit in result.hits where hit.status == .systemProcess {
            guard !reportedAdminRules.contains(hit.ruleID) else { continue }
            reportedAdminRules.insert(hit.ruleID)
            newEntries.append(
                ActionLogEntry(
                    kind: .notice,
                    message: "\(hit.processName) runs under a system account — STOPit only stops processes you own"
                )
            )
        }

        state.hits = result.hits
        state.terminatedCount += result.terminatedCount
        state.lastSweep = Date()
        state.isSweeping = false
        state.log = Array((newEntries + state.log).prefix(150))
        publish()
    }

    private func publish() {
        onStateChange?(state)
    }
}
