import StopItCore
import SwiftUI

struct FeaturesCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card(title: "What to stop", systemImage: "switch.2", subtitle: subtitle) {
            Text(instructions)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(model.features) { feature in
                    featureRow(feature)
                    if feature.id != model.features.last?.id {
                        Divider().opacity(0.35)
                    }
                }
            }
            .padding(.top, 2)

            if model.settings.appMode == .custom {
                HStack(spacing: 8) {
                    Button("Recommended") { model.applyRecommended() }
                        .controlSize(.small)
                    Button("Allow everything") { model.allowEverything() }
                        .controlSize(.small)

                    Spacer()

                    Text("\(model.blockedFeatureCount) of \(model.features.count) stopped")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                .padding(.top, 6)
            }

            Text("mds, mds_stores and fileproviderd run as system processes — STOPit shows them but cannot stop them without admin rights.")
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
    }

    private var subtitle: String {
        switch model.settings.appMode {
        case .off: return "all allowed"
        case .stopAll: return "everything stoppable"
        case .custom: return "\(model.blockedFeatureCount) of \(model.features.count) stopped"
        }
    }

    private var instructions: String {
        switch model.settings.appMode {
        case .off:
            return "Nothing is stopped right now. Choose “Stop all”, or “Custom” and switch on what you do not want running."
        case .stopAll:
            return "Everything STOPit can stop is kept stopped. Choose “Custom” above to pick individual services."
        case .custom:
            return "Switch a service on to keep it from running. Off means it is allowed to run, with everything it needs."
        }
    }

    private func featureRow(_ feature: ServiceFeature) -> some View {
        let blocked = model.isBlocked(feature)
        let editable = model.settings.appMode == .custom

        return HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: Binding(
                get: { blocked },
                set: { model.setBlocked(feature, $0) }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()
            .tint(.orange)
            .disabled(!editable)
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: feature.symbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(blocked ? .orange : .secondary)
                        .frame(width: 14)
                    Text(feature.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(blocked ? .primary : .secondary)
                    if model.liveCount(for: feature) > 0 {
                        LiveBadge(count: model.liveCount(for: feature))
                    }
                    if let remaining = model.cooldownRemaining(for: feature) {
                        Chip(
                            symbol: "pause.circle.fill",
                            text: "backoff \(max(1, Int((remaining / 60).rounded(.up))))m"
                        )
                        .help("macOS relaunches this instantly, so STOPit stops fighting it for a few minutes. Fighting it costs more CPU than leaving it alone.")
                    }
                }

                Text(feature.summary)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if blocked {
                    Text(feature.impact)
                        .font(.system(size: 10))
                        .foregroundStyle(.orange.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 0) {
                let count = model.restarts(for: feature)
                if count > 0 {
                    Text("\(count)×")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("restarts")
                        .font(.system(size: 8.5))
                        .foregroundStyle(.tertiary)
                } else {
                    Text(blocked ? "Stopped" : "Allowed")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(blocked ? .orange : .secondary)
                }
            }
            .frame(width: 58, alignment: .trailing)
            .help("How many times macOS started this service again and STOPit stopped it.")
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }
}
