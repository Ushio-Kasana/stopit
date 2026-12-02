import StopItCore
import SwiftUI

struct ActivityCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card(
            title: "Activity",
            systemImage: "waveform.path.ecg",
            subtitle: model.state.lastSweep.map { "swept \(relative($0))" }
        ) {
            if model.state.hits.isEmpty {
                Text(model.isGuardingNow ? "Nothing matched in the last sweep." : "Nothing stopped — the guard is idle.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(model.state.hits.prefix(10)) { hit in
                        HStack(spacing: 7) {
                            Image(systemName: icon(for: hit.status))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(color(for: hit.status))
                                .frame(width: 12)
                            Text(hit.processName)
                                .font(.system(size: 11, design: .monospaced))
                            Text("pid \(hit.pid)")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Text(label(for: hit.status))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(color(for: hit.status))
                        }
                    }
                }
            }

            if !model.state.log.isEmpty {
                Divider().padding(.vertical, 2)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(model.state.log.prefix(6))) { entry in
                        HStack(alignment: .top, spacing: 7) {
                            Text(entry.date, style: .time)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                            Text(entry.message)
                                .font(.system(size: 10))
                                .foregroundStyle(entry.kind == .failed ? .red : .secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private func icon(for status: ServiceHit.Status) -> String {
        switch status {
        case .terminated: return "xmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .systemProcess: return "lock.fill"
        }
    }

    private func color(for status: ServiceHit.Status) -> Color {
        switch status {
        case .terminated: return .orange
        case .failed: return .red
        case .systemProcess: return .secondary
        }
    }

    private func label(for status: ServiceHit.Status) -> String {
        switch status {
        case .terminated: return "stopped"
        case .failed: return "failed"
        case .systemProcess: return "system"
        }
    }

    private func relative(_ date: Date) -> String {
        let seconds = Int(Date().timeIntervalSince(date))
        if seconds < 2 { return "just now" }
        if seconds < 60 { return "\(seconds)s ago" }
        return "\(seconds / 60)m ago"
    }
}
