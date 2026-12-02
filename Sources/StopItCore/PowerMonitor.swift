import Foundation
import IOKit.ps

public enum PowerMonitor {

    /// Reads the current power source through IOKit; no `pmset` subprocess needed.
    public static func current() -> PowerState {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return .unknown
        }
        guard let rawType = IOPSGetProvidingPowerSourceType(snapshot)?.takeRetainedValue() else {
            return .unknown
        }
        switch rawType as String {
        case "AC Power":
            return .onAC
        case "Battery Power":
            return .onBattery
        default:
            return .unknown
        }
    }
}
