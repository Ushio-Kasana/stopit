import Darwin
import Foundation

public struct ServiceHit: Identifiable, Hashable, Sendable {
    public enum Status: String, Hashable, Sendable {
        case terminated
        case failed
        /// Owned by root or a system account (`_spotlight`, `_windowserver`, …).
        case systemProcess
    }

    public let ruleID: String
    public let ruleName: String
    public let processName: String
    public let pid: pid_t
    public let path: String
    public let status: Status

    public var id: String { "\(ruleID)-\(pid)" }

    public init(
        ruleID: String,
        ruleName: String,
        processName: String,
        pid: pid_t,
        path: String,
        status: Status
    ) {
        self.ruleID = ruleID
        self.ruleName = ruleName
        self.processName = processName
        self.pid = pid
        self.path = path
        self.status = status
    }
}

public struct ActionLogEntry: Identifiable, Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case terminated
        case failed
        case notice
    }

    public let id: UUID
    public let date: Date
    public let kind: Kind
    public let message: String

    public init(id: UUID = UUID(), date: Date = Date(), kind: Kind, message: String) {
        self.id = id
        self.date = date
        self.kind = kind
        self.message = message
    }
}

public struct SweepResult: Sendable {
    public var hits: [ServiceHit] = []
    public var terminatedCount: Int = 0
    public var log: [ActionLogEntry] = []

    public init() {}
}

public enum Sweeper {

    /// One pass over the process table: find enabled services that are running,
    /// kill the ones owned by the current user, report the system-owned ones.
    ///
    /// `skipRuleIDs` holds rules on flap cooldown: their services are left alone
    /// so launchd can settle instead of being restarted over and over.
    public static func run(
        rules: [ServiceRule],
        skipRuleIDs: Set<String> = [],
        graceMilliseconds: Int = 250,
        staggerMicroseconds: UInt32 = 20_000
    ) -> SweepResult {
        var result = SweepResult()
        let active = rules.filter { !skipRuleIDs.contains($0.id) }
        guard !active.isEmpty else { return result }

        var lookup: [String: ServiceRule] = [:]
        for rule in active {
            for executable in rule.executables {
                lookup[executable.lowercased()] = rule
            }
        }

        let protected = ServiceCatalog.protectedNames
        let me = getpid()
        let parent = getppid()
        let myUid = getuid()

        // Hard cap per sweep so a pathological match list cannot spin forever.
        let maxAttempts = 48
        var attempts = 0

        let processes = ProcessScanner.all(candidateNames: Set(lookup.keys))
        for process in processes.sorted(by: { $0.pid < $1.pid }) {
            let key = process.name.lowercased()
            guard let rule = lookup[key], !protected.contains(key) else { continue }
            guard process.pid != me, process.pid != parent else { continue }

            if process.uid != myUid {
                result.hits.append(
                    ServiceHit(
                        ruleID: rule.id,
                        ruleName: rule.displayName,
                        processName: process.name,
                        pid: process.pid,
                        path: process.path,
                        status: .systemProcess
                    )
                )
                continue
            }

            guard attempts < maxAttempts else { continue }
            attempts += 1
            if attempts > 1 { usleep(staggerMicroseconds) }

            let outcome = ProcessTerminator.terminate(pid: process.pid, graceMilliseconds: graceMilliseconds)
            if outcome.didTerminate {
                result.terminatedCount += 1
                result.hits.append(
                    ServiceHit(
                        ruleID: rule.id,
                        ruleName: rule.displayName,
                        processName: process.name,
                        pid: process.pid,
                        path: process.path,
                        status: .terminated
                    )
                )
                result.log.append(
                    ActionLogEntry(kind: .terminated, message: "Stopped \(process.name) (pid \(process.pid))")
                )
            } else {
                result.hits.append(
                    ServiceHit(
                        ruleID: rule.id,
                        ruleName: rule.displayName,
                        processName: process.name,
                        pid: process.pid,
                        path: process.path,
                        status: .failed
                    )
                )
                result.log.append(
                    ActionLogEntry(
                        kind: .failed,
                        message: "Could not stop \(process.name) (pid \(process.pid)) — \(outcome.failureReason ?? "unknown")"
                    )
                )
            }
        }

        return result
    }
}
