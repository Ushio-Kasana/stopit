import AppKit
import Combine
import StopItCore
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: StopItSettings {
        didSet {
            guard settings != oldValue else { return }
            persist()
        }
    }

    @Published private(set) var state: EnforcerState = EnforcerState()
    @Published var launchAtLogin: Bool = LaunchAtLogin.isEnabled
    @Published var launchAtLoginError: String?

    let rules: [ServiceRule] = ServiceCatalog.allRules
    let enforcer: Enforcer

    private var started = false

    init() {
        let loaded = SettingsStore.load()
        settings = loaded
        enforcer = Enforcer(settings: loaded, rules: ServiceCatalog.allRules)
        state = enforcer.state
        enforcer.onStateChange = { [weak self] newState in
            self?.state = newState
        }
    }

    func start() {
        guard !started else { return }
        started = true
        enforcer.start()
    }

    func shutdown() {
        enforcer.stop()
    }

    // MARK: - Actions

    func setGuard(_ enabled: Bool) {
        settings.guardEnabled = enabled
        if enabled, settings.pauseUntil != nil {
            settings.pauseUntil = nil
        }
    }

    func pause(hours: Double) {
        settings.pauseUntil = Date().addingTimeInterval(hours * 3600)
    }

    func resume() {
        settings.pauseUntil = nil
    }

    func applyPreset(_ preset: RulePreset) {
        settings.enabledRuleIDs = ServiceCatalog.ruleIDs(for: preset)
        enforcer.resetAdminWarnings()
    }

    func setRule(_ rule: ServiceRule, enabled: Bool) {
        if enabled {
            settings.enabledRuleIDs.insert(rule.id)
        } else {
            settings.enabledRuleIDs.remove(rule.id)
        }
        enforcer.resetAdminWarnings()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = LaunchAtLogin.set(enabled)
        launchAtLogin = LaunchAtLogin.isEnabled
    }

    // MARK: - Presentation

    var statusTitle: String {
        switch state.decision {
        case .enforce:
            return settings.mode == .always ? "Guarding — always on" : "Guarding — inside your window"
        case .disabled:
            return "Guard is off"
        case .paused(let until):
            return "Paused until \(Self.time.string(from: until))"
        case .outsideSchedule(let next):
            if let next {
                return "Sleeping until \(Self.time.string(from: next))"
            }
            return "Outside your schedule"
        case .waitingForPower:
            return "Waiting for the charger"
        }
    }

    var statusDetail: String {
        switch state.decision {
        case .enforce:
            let interval = Int(settings.sweepInterval.rounded())
            return "Stopping \(settings.enabledRuleIDs.count) armed services every \(interval)s as macOS relaunches them."
        case .disabled:
            return "Turn the guard on and STOPit keeps the selected background services down."
        case .paused:
            return "Enforcement resumes by itself when the pause ends."
        case .outsideSchedule:
            return "Your window runs daily \(settings.window.clockDescription)\(settings.powerCondition == .chargingOnly ? ", while charging" : "")."
        case .waitingForPower:
            return "Plug in, or switch the power condition to “Any power source”."
        }
    }

    var isGuardingNow: Bool { state.decision.isEnforcing }

    var activeHitCounts: [String: Int] {
        var counts: [String: Int] = [:]
        for hit in state.hits {
            counts[hit.ruleID, default: 0] += 1
        }
        return counts
    }

    func isRuleLive(_ rule: ServiceRule) -> Bool {
        activeHitCounts[rule.id] != nil
    }

    func cooldownRemaining(for rule: ServiceRule) -> TimeInterval? {
        guard let until = state.cooldowns[rule.id] else { return nil }
        let remaining = until.timeIntervalSinceNow
        return remaining > 0 ? remaining : nil
    }

    var coolingDownCount: Int {
        let now = Date()
        return state.cooldowns.values.filter { $0 > now }.count
    }

    static func date(minutes: Int) -> Date {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = minutes / 60
        components.minute = minutes % 60
        components.second = 0
        return Calendar.current.date(from: components) ?? Date()
    }

    static func minutes(from date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    private func persist() {
        SettingsStore.save(settings)
        enforcer.apply(settings: settings)
    }
}
