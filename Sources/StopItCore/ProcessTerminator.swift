import Darwin
import Foundation

public enum TerminationError: Error, Sendable, Equatable {
    /// The process belongs to another user (usually root) or is off-limits.
    case notPermitted
    /// SIGKILL was delivered but the process is still visible (often a zombie).
    case stillRunning
    /// A signal call failed with this errno.
    case syscall(Int32)

    public var message: String {
        switch self {
        case .notPermitted: return "not permitted"
        case .stillRunning: return "still running"
        case .syscall(let code):
            return String(cString: strerror(code))
        }
    }
}

public struct TerminationOutcome: Sendable, Equatable {
    public let pid: pid_t
    public let error: TerminationError?

    public init(pid: pid_t, error: TerminationError?) {
        self.pid = pid
        self.error = error
    }

    public var didTerminate: Bool { error == nil }
    public var failureReason: String? { error?.message }
}

public enum ProcessTerminator {

    /// Sends SIGTERM, waits briefly for the process to exit, then escalates to SIGKILL.
    /// Only processes owned by the current user are ever signalled.
    @discardableResult
    public static func terminate(pid: pid_t, graceMilliseconds: Int = 400) -> TerminationOutcome {
        guard pid > 1, pid != getpid(), pid != getppid() else {
            return TerminationOutcome(pid: pid, error: .notPermitted)
        }
        guard ProcessScanner.processUid(pid) == getuid() else {
            return TerminationOutcome(pid: pid, error: .notPermitted)
        }

        if kill(pid, SIGTERM) != 0 {
            let code = errno
            if code == ESRCH { return TerminationOutcome(pid: pid, error: nil) }
            return TerminationOutcome(pid: pid, error: code == EPERM ? .notPermitted : .syscall(code))
        }

        let deadline = Date().addingTimeInterval(Double(graceMilliseconds) / 1000)
        while Date() < deadline {
            usleep(40_000)
            if !isAlive(pid) { return TerminationOutcome(pid: pid, error: nil) }
        }

        if kill(pid, SIGKILL) != 0 {
            let code = errno
            if code == ESRCH { return TerminationOutcome(pid: pid, error: nil) }
            return TerminationOutcome(pid: pid, error: code == EPERM ? .notPermitted : .syscall(code))
        }

        usleep(120_000)
        return isAlive(pid)
            ? TerminationOutcome(pid: pid, error: .stillRunning)
            : TerminationOutcome(pid: pid, error: nil)
    }

    public static func isAlive(_ pid: pid_t) -> Bool {
        if kill(pid, 0) == 0 { return true }
        return errno == EPERM
    }

}
