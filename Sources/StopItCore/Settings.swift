import Foundation

public struct StopItSettings: Codable, Equatable, Sendable {
    public var guardEnabled: Bool
    public var mode: RunMode
    public var window: ScheduleWindow
    public var powerCondition: PowerCondition
    /// Seconds between kill sweeps. Processes that launchd restarts are re-killed here.
    public var sweepInterval: Double
    public var enabledRuleIDs: Set<String>
    public var pauseUntil: Date?

    public init(
        guardEnabled: Bool = false,
        mode: RunMode = .scheduled,
        window: ScheduleWindow = ScheduleWindow(),
        powerCondition: PowerCondition = .chargingOnly,
        sweepInterval: Double = 10,
        enabledRuleIDs: Set<String> = ServiceCatalog.defaultEnabledRuleIDs,
        pauseUntil: Date? = nil
    ) {
        self.guardEnabled = guardEnabled
        self.mode = mode
        self.window = window
        self.powerCondition = powerCondition
        self.sweepInterval = sweepInterval
        self.enabledRuleIDs = enabledRuleIDs
        self.pauseUntil = pauseUntil
    }

    public var policy: EnforcementPolicy {
        EnforcementPolicy(
            isEnabled: guardEnabled,
            mode: mode,
            window: window,
            powerCondition: powerCondition,
            pauseUntil: pauseUntil
        )
    }

    private enum CodingKeys: String, CodingKey {
        case guardEnabled, mode, window, powerCondition, sweepInterval, enabledRuleIDs, pauseUntil
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = StopItSettings()
        guardEnabled = try container.decodeIfPresent(Bool.self, forKey: .guardEnabled) ?? fallback.guardEnabled
        mode = try container.decodeIfPresent(RunMode.self, forKey: .mode) ?? fallback.mode
        window = try container.decodeIfPresent(ScheduleWindow.self, forKey: .window) ?? fallback.window
        powerCondition = try container.decodeIfPresent(PowerCondition.self, forKey: .powerCondition) ?? fallback.powerCondition
        sweepInterval = try container.decodeIfPresent(Double.self, forKey: .sweepInterval) ?? fallback.sweepInterval
        enabledRuleIDs = try container.decodeIfPresent(Set<String>.self, forKey: .enabledRuleIDs) ?? fallback.enabledRuleIDs
        pauseUntil = try container.decodeIfPresent(Date.self, forKey: .pauseUntil)
    }
}

public enum SettingsStore {
    public static let key = "stopit.settings.v1"

    public static func load(from defaults: UserDefaults = .standard) -> StopItSettings {
        guard let data = defaults.data(forKey: key) else { return StopItSettings() }
        do {
            return try JSONDecoder().decode(StopItSettings.self, from: data)
        } catch {
            return StopItSettings()
        }
    }

    public static func save(_ settings: StopItSettings, to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }
}
