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

        state.power = power
        state.decision = decision
        state.isArmed = settings.guardEnabled
        state.enabledRuleCount = settings.enabledRuleIDs.count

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
        sweep()
    }

    private func sweep() {
        isSweeping = true
        state.isSweeping = true

        let activeRules = rules.filter { settings.enabledRuleIDs.contains($0.id) }

        Task.detached(priority: .utility) { [weak self] in
            let result = Sweeper.run(rules: activeRules)
            await self?.finishSweep(result)
        }
    }

    private func finishSweep(_ result: SweepResult) {
        isSweeping = false
        apply(result)
    }

    private func apply(_ result: SweepResult) {
        var newEntries = result.log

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
