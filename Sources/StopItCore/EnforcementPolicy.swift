import Foundation

public enum RunMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case always
    case scheduled

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .always: return "Always"
        case .scheduled: return "Overnight"
        }
    }
}

public enum PowerCondition: String, Codable, CaseIterable, Identifiable, Sendable {
    case any
    case chargingOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .any: return "Any power source"
        case .chargingOnly: return "Only while charging"
        }
    }
}

public enum PowerState: String, Sendable, Equatable {
    case onAC
    case onBattery
    case unknown

    public var label: String {
        switch self {
        case .onAC: return "On power adapter"
        case .onBattery: return "On battery"
        case .unknown: return "Power state unknown"
        }
    }

    public var symbol: String {
        switch self {
        case .onAC: return "powerplug.fill"
        case .onBattery: return "battery.50"
        case .unknown: return "questionmark.circle"
        }
    }
}

/// A daily window, expressed in minutes since midnight. Handles windows that
/// cross midnight (23:00 → 07:00), which is the usual overnight case.
public struct ScheduleWindow: Codable, Equatable, Sendable {
    public var startMinute: Int {
        didSet { startMinute = Self.clamp(startMinute) }
    }
    public var endMinute: Int {
        didSet { endMinute = Self.clamp(endMinute) }
    }

    public init(startMinute: Int = 23 * 60, endMinute: Int = 7 * 60) {
        self.startMinute = Self.clamp(startMinute)
        self.endMinute = Self.clamp(endMinute)
    }

    public var isAllDay: Bool { startMinute == endMinute }

    public var clockDescription: String {
        "\(Self.label(for: startMinute)) → \(Self.label(for: endMinute))"
    }

    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        if isAllDay { return true }
        let minute = Self.minuteOfDay(date, calendar: calendar)
        if startMinute < endMinute {
            return minute >= startMinute && minute < endMinute
        }
        // Overnight: 23:00 → 07:00 matches 23:xx and 00:xx…06:xx.
        return minute >= startMinute || minute < endMinute
    }

    public func nextStart(after date: Date, calendar: Calendar = .current) -> Date? {
        if isAllDay { return nil }
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = startMinute / 60
        components.minute = startMinute % 60
        components.second = 0
        guard let today = calendar.date(from: components) else { return nil }
        if today > date { return today }
        return calendar.date(byAdding: .day, value: 1, to: today)
    }

    public static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    public static func label(for minute: Int) -> String {
        String(format: "%02d:%02d", clamp(minute) / 60, clamp(minute) % 60)
    }

    private static func clamp(_ minute: Int) -> Int {
        min(max(minute, 0), 24 * 60 - 1)
    }
}

public enum EnforcementDecision: Equatable, Sendable {
    case enforce
    case disabled
    case paused(until: Date)
    case outsideSchedule(nextStart: Date?)
    case waitingForPower

    public var isEnforcing: Bool { self == .enforce }

    public var headline: String {
        switch self {
        case .enforce: return "Guarding"
        case .disabled: return "Guard is off"
        case .paused: return "Paused"
        case .outsideSchedule: return "Outside your schedule"
        case .waitingForPower: return "Waiting for the charger"
        }
    }
}

/// Pure decision logic: settings in, should-we-kill-now out.
public struct EnforcementPolicy: Sendable {
    public let isEnabled: Bool
    public let mode: RunMode
    public let window: ScheduleWindow
    public let powerCondition: PowerCondition
    public let pauseUntil: Date?

    public init(
        isEnabled: Bool,
        mode: RunMode,
        window: ScheduleWindow,
        powerCondition: PowerCondition,
        pauseUntil: Date? = nil
    ) {
        self.isEnabled = isEnabled
        self.mode = mode
        self.window = window
        self.powerCondition = powerCondition
        self.pauseUntil = pauseUntil
    }

    public func decision(
        now: Date = Date(),
        power: PowerState,
        calendar: Calendar = .current
    ) -> EnforcementDecision {
        guard isEnabled else { return .disabled }

        if let pauseUntil, pauseUntil > now {
            return .paused(until: pauseUntil)
        }

        if mode == .scheduled, !window.contains(now, calendar: calendar) {
            return .outsideSchedule(nextStart: window.nextStart(after: now, calendar: calendar))
        }

        if powerCondition == .chargingOnly, power != .onAC {
            return .waitingForPower
        }

        return .enforce
    }
}
