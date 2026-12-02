import StopItCore
import SwiftUI

struct RulesCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card(
            title: "Services",
            systemImage: "list.bullet.rectangle",
            subtitle: "\(model.settings.enabledRuleIDs.count) of \(model.rules.count)"
        ) {
            HStack(spacing: 6) {
                ForEach(RulePreset.allCases) { preset in
                    Button {
                        model.applyPreset(preset)
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(preset.title).font(.system(size: 11, weight: .semibold))
                            Text(preset.detail)
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                    }
                    .buttonStyle(.plain)
                    .help(preset.detail)
                }
            }
            .padding(.bottom, 2)

            ForEach(ServiceCategory.allCases) { category in
                let rules = model.rules.filter { $0.category == category }
                if !rules.isEmpty {
                    categorySection(category: category, rules: rules)
                }
            }
        }
    }

    private func categorySection(category: ServiceCategory, rules: [ServiceRule]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: category.symbol)
                    .font(.system(size: 9, weight: .semibold))
                Text(category.title.uppercased())
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.4)
                Spacer()
                Text(category.summary)
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .padding(.top, 8)

            ForEach(rules) { rule in
                ruleRow(rule)
            }
        }
    }

    private func ruleRow(_ rule: ServiceRule) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 8) {
                Toggle("", isOn: binding(for: rule))
                    .toggleStyle(.checkbox)
                    .labelsHidden()

                Text(rule.displayName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(model.settings.enabledRuleIDs.contains(rule.id) ? .primary : .secondary)

                if rule.systemOwned {
                    LockBadge()
                }
                if let count = model.activeHitCounts[rule.id] {
                    LiveBadge(count: count)
                }
                if let remaining = model.cooldownRemaining(for: rule) {
                    Chip(
                        symbol: "pause.circle.fill",
                        text: "backoff \(max(1, Int((remaining / 60).rounded(.up))))m",
                        tint: .secondary
                    )
                    .help("macOS relaunches this service instantly, so STOPit stops fighting it for a few minutes. Fighting it costs more CPU than leaving it running.")
                }
                if let kills = model.state.killCounts[rule.id], kills > 0 {
                    Chip(symbol: "bolt.slash.fill", text: "\(kills)× stopped", tint: .orange)
                }

                Spacer(minLength: 6)

                Text(rule.executables.first ?? "")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }

            if model.settings.enabledRuleIDs.contains(rule.id) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.detail)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    if let caution = rule.caution {
                        Text(caution)
                            .font(.system(size: 10))
                            .foregroundStyle(.orange.opacity(0.9))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 22)
            }
        }
        .padding(.vertical, 3)
    }

    private func binding(for rule: ServiceRule) -> Binding<Bool> {
        Binding(
            get: { model.settings.enabledRuleIDs.contains(rule.id) },
            set: { model.setRule(rule, enabled: $0) }
        )
    }
}
