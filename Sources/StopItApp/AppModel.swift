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

    let features: [ServiceFeature] = FeatureCatalog.all
    let enforcer: Enforcer

    private var started = false

    init() {
        let loaded = SettingsStore.load()
        settings = loaded
        enforcer = Enforcer(settings: loaded)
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

    // MARK: - Mode

    func setMode(_ mode: AppMode) {
        settings.appMode = mode
        if mode == .off {
            settings.pauseUntil = nil
        }
        enforcer.resetAdminWarnings()
    }

    /// Ticking a feature means "keep this stopped".
    func setBlocked(_ feature: ServiceFeature, _ blocked: Bool) {
        if blocked {
            settings.blockedFeatureIDs.insert(feature.id)
        } else {
            settings.blockedFeatureIDs.remove(feature.id)
        }
        settings.appMode = .custom
        enforcer.resetAdminWarnings()
    }

    func applyRecommended() {
        settings.blockedFeatureIDs = FeatureCatalog.recommended
        settings.appMode = .custom
        enforcer.resetAdminWarnings()
    }

    func allowEverything() {
        settings.blockedFeatureIDs = []
        settings.appMode = .custom
    }

    func pause(hours: Double) {
        settings.pauseUntil = Date().addingTimeInterval(hours * 3600)
    }

    func resume() {
        settings.pauseUntil = nil
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = LaunchAtLogin.set(enabled)
        launchAtLogin = LaunchAtLogin.isEnabled
    }

    // MARK: - Feature state

    func isBlocked(_ feature: ServiceFeature) -> Bool {
        switch settings.appMode {
        case .off:
            return false
        case .stopAll:
            return true
        case .custom:
            return settings.blockedFeatureIDs.contains(feature.id)
        }
    }

    var blockedFeatureCount: Int {
        switch settings.appMode {
        case .off: return 0
        case .stopAll: return features.count
        case .custom: return settings.blockedFeatureIDs.count
        }
    }

    var blockedRuleCount: Int { settings.blockedRuleIDs.count }

    /// Total restarts STOPit has stopped this session.
    var totalRestarts: Int { state.killCounts.values.reduce(0, +) }

    func restarts(for feature: ServiceFeature) -> Int {
        feature.ruleIDs.reduce(0) { $0 + (state.killCounts[$1] ?? 0) }
    }

    func liveCount(for feature: ServiceFeature) -> Int {
        state.hits.filter { feature.ruleIDs.contains($0.ruleID) }.count
    }

    func cooldownRemaining(for feature: ServiceFeature) -> TimeInterval? {
        let now = Date()
        let remaining = feature.ruleIDs.compactMap { ruleID -> TimeInterval? in
            guard let until = state.cooldowns[ruleID], until > now else { return nil }
            return until.timeIntervalSince(now)
        }
        return remaining.max()
    }

    var coolingDownCount: Int {
        features.filter { cooldownRemaining(for: $0) != nil }.count
    }

    // MARK: - Presentation

    var isGuardingNow: Bool { state.decision.isEnforcing }

    var statusTitle: String {
        guard settings.appMode != .off else { return "Off — everything is allowed to run" }

        switch state.decision {
        case .enforce:
            return settings.appMode == .stopAll
                ? "Stopping everything it can"
                : "Stopping \(blockedFeatureCount) \(blockedFeatureCount == 1 ? "service" : "services")"
        case .disabled:
            return "Off"
        case .paused(let until):
            return "Paused until \(Self.time.string(from: until))"
        case .outsideSchedule(let next):
            if let next { return "Sleeping until \(Self.time.string(from: next))" }
            return "Outside your schedule"
        case .waitingForPower:
            return "Waiting for the charger"
        }
    }

    var statusDetail: String {
        let interval = Int(settings.sweepInterval.rounded())

        switch settings.appMode {
        case .off:
            return "Pick Stop all, or Custom and switch on the services you do not want running."
        case .stopAll, .custom:
            switch state.decision {
            case .enforce:
                return "\(blockedRuleCount) processes kept stopped, re-checked every \(interval)s as macOS relaunches them."
            case .disabled:
                return "Pick a mode above."
            case .paused:
                return "Enforcement resumes by itself when the pause ends."
            case .outsideSchedule:
                return "Your window runs daily \(settings.window.clockDescription)\(settings.powerCondition == .chargingOnly ? ", while charging" : "")."
            case .waitingForPower:
                return "Plug in, or turn off “Only while charging”."
            }
        }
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
