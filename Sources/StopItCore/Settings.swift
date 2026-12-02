import Foundation

/// The whole app in one control: nothing, everything, or a hand-picked set.
public enum AppMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case stopAll
    case custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .off: return "Off"
        case .stopAll: return "Stop all"
        case .custom: return "Custom"
        }
    }

    public var summary: String {
        switch self {
        case .off: return "Everything is allowed to run."
        case .stopAll: return "Every service STOPit can stop is kept stopped."
        case .custom: return "Only the services you switch on are kept stopped."
        }
    }

    public var symbol: String {
        switch self {
        case .off: return "power"
        case .stopAll: return "stop.circle"
        case .custom: return "switch.2"
        }
    }
}

public struct StopItSettings: Codable, Equatable, Sendable {
    public var appMode: AppMode
    /// Whether enforcement runs all day or only inside the window.
    public var schedule: RunMode
    public var window: ScheduleWindow
    public var powerCondition: PowerCondition
    /// Seconds between kill sweeps.
    public var sweepInterval: Double
    /// Feature IDs the user wants kept stopped, used in `.custom` mode.
    public var blockedFeatureIDs: Set<String>
    public var pauseUntil: Date?

    public init(
        appMode: AppMode = .off,
        schedule: RunMode = .scheduled,
        window: ScheduleWindow = ScheduleWindow(),
        powerCondition: PowerCondition = .chargingOnly,
        sweepInterval: Double = 10,
        blockedFeatureIDs: Set<String> = FeatureCatalog.recommended,
        pauseUntil: Date? = nil
    ) {
        self.appMode = appMode
        self.schedule = schedule
        self.window = window
        self.powerCondition = powerCondition
        self.sweepInterval = sweepInterval
        self.blockedFeatureIDs = blockedFeatureIDs
        self.pauseUntil = pauseUntil
    }

    /// The concrete processes to keep stopped, derived from the mode.
    public var blockedRuleIDs: Set<String> {
        switch appMode {
        case .off:
            return []
        case .stopAll:
            return ServiceCatalog.stoppableRuleIDs
        case .custom:
            return FeatureCatalog.ruleIDs(for: blockedFeatureIDs)
        }
    }

    public var isEnabled: Bool { appMode != .off }

    public var policy: EnforcementPolicy {
        EnforcementPolicy(
            isEnabled: isEnabled,
            mode: schedule,
            window: window,
            powerCondition: powerCondition,
            pauseUntil: pauseUntil
        )
    }

    private enum CodingKeys: String, CodingKey {
        case appMode
        case schedule
        case window
        case powerCondition
        case sweepInterval
        case blockedFeatureIDs
        case pauseUntil
    }

    /// v1 stored `guardEnabled`, `mode` and `enabledRuleIDs`; map it onto the new model.
    private enum LegacyKeys: String, CodingKey {
        case guardEnabled
        case mode
        case enabledRuleIDs
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        let fallback = StopItSettings()

        if let stored = try container.decodeIfPresent(AppMode.self, forKey: .appMode) {
            appMode = stored
        } else if let legacyOn = try legacy.decodeIfPresent(Bool.self, forKey: .guardEnabled) {
            appMode = legacyOn ? .custom : .off
        } else {
            appMode = fallback.appMode
        }

        if let stored = try container.decodeIfPresent(RunMode.self, forKey: .schedule) {
            schedule = stored
        } else if let legacySchedule = try legacy.decodeIfPresent(RunMode.self, forKey: .mode) {
            schedule = legacySchedule
        } else {
            schedule = fallback.schedule
        }

        window = try container.decodeIfPresent(ScheduleWindow.self, forKey: .window) ?? fallback.window
        powerCondition = try container.decodeIfPresent(PowerCondition.self, forKey: .powerCondition) ?? fallback.powerCondition
        sweepInterval = try container.decodeIfPresent(Double.self, forKey: .sweepInterval) ?? fallback.sweepInterval
        pauseUntil = try container.decodeIfPresent(Date.self, forKey: .pauseUntil)

        if let stored = try container.decodeIfPresent(Set<String>.self, forKey: .blockedFeatureIDs) {
            blockedFeatureIDs = stored
        } else if let legacyRules = try legacy.decodeIfPresent(Set<String>.self, forKey: .enabledRuleIDs) {
            blockedFeatureIDs = FeatureCatalog.featureIDs(forRuleIDs: legacyRules)
        } else {
            blockedFeatureIDs = fallback.blockedFeatureIDs
        }
    }
}

public enum SettingsStore {
    public static let key = "stopit.settings.v2"
    private static let legacyKey = "stopit.settings.v1"

    public static func load(from defaults: UserDefaults = .standard) -> StopItSettings {
        for candidate in [key, legacyKey] {
            guard let data = defaults.data(forKey: candidate) else { continue }
            if let settings = try? JSONDecoder().decode(StopItSettings.self, from: data) {
                return settings
            }
        }
        return StopItSettings()
    }

    public static func save(_ settings: StopItSettings, to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
        defaults.removeObject(forKey: legacyKey)
    }
}
