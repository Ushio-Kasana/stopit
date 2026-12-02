import Darwin
import Foundation

/// A snapshot of one running process, gathered with libproc/sysctl (no subprocesses).
public struct RunningProcess: Identifiable, Hashable, Sendable {
    public let pid: pid_t
    public let name: String
    public let path: String
    public let uid: uid_t

    public var id: pid_t { pid }

    public init(pid: pid_t, name: String, path: String, uid: uid_t) {
        self.pid = pid
        self.name = name
        self.path = path
        self.uid = uid
    }
}

public enum ProcessScanner {

    /// Every process we can see. `sysctl(KERN_PROC_ALL)` supplies pid and owner uid
    /// for *all* processes, including root-owned ones, which `proc_pidinfo` refuses
    /// to describe for unprivileged callers.
    ///
    /// Pass `candidateNames` to skip resolving the executable path for processes
    /// whose short kernel name cannot possibly match. That turns a sweep from one
    /// `proc_pidpath` call per process into a handful, which keeps the guard's own
    /// CPU cost near zero on a busy Mac.
    public static func all(candidateNames: Set<String>? = nil) -> [RunningProcess] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }

        let stride = MemoryLayout<kinfo_proc>.stride
        // Slack for processes that appear between the two sysctl calls.
        var entries = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 32)
        guard sysctl(&mib, 4, &entries, &size, nil, 0) == 0 else { return [] }

        let count = min(size / stride, entries.count)
        let candidates = candidateNames.map { Set($0.map { $0.lowercased() }) }
        var result: [RunningProcess] = []
        result.reserveCapacity(count)

        for entry in entries.prefix(count) {
            let pid = entry.kp_proc.p_pid
            guard pid > 1 else { continue }

            let comm = commString(entry)
            if let candidates {
                let lowered = comm.lowercased()
                // p_comm is truncated to ~16 characters, so a long executable name
                // still prefixes its short kernel name, and vice versa.
                guard !lowered.isEmpty,
                      candidates.contains(where: { $0.hasPrefix(lowered) || lowered.hasPrefix($0) })
                else { continue }
            }

            let uid = uid_t(entry.kp_eproc.e_ucred.cr_uid)
            guard let process = makeProcess(pid: pid, uid: uid, fallbackName: comm) else {
                continue
            }
            result.append(process)
        }
        return result
    }

    public static func info(for pid: pid_t) -> RunningProcess? {
        guard pid > 1, let uid = processUid(pid) else { return nil }
        return makeProcess(pid: pid, uid: uid, fallbackName: "")
    }

    /// Owner of a process we are allowed to inspect. Returns nil when the kernel
    /// refuses (typically a process owned by another user), which callers treat
    /// as "not ours to signal".
    public static func processUid(_ pid: pid_t) -> uid_t? {
        var bsd = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, size) == size else { return nil }
        return uid_t(bsd.pbi_uid)
    }

    private static func makeProcess(pid: pid_t, uid: uid_t, fallbackName: String) -> RunningProcess? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let pathLength = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        let path = pathLength > 0 ? String(cString: buffer) : ""

        var name = (path as NSString).lastPathComponent
        if name.isEmpty { name = fallbackName }
        guard !name.isEmpty else { return nil }

        return RunningProcess(pid: pid, name: name, path: path, uid: uid)
    }

    private static func commString(_ entry: kinfo_proc) -> String {
        var copy = entry
        return withUnsafeBytes(of: &copy.kp_proc.p_comm) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }
}
