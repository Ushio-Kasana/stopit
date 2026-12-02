import StopItCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    StatusCard()
                    ScheduleCard()
                    RulesCard()
                    ActivityCard()
                    footer
                }
                .padding(18)
            }
        }
        .frame(minWidth: 620, minHeight: 640)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(.orange)
        .task { model.start() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 1.0, green: 0.55, blue: 0.25), Color(red: 0.92, green: 0.25, blue: 0.20)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "bolt.slash.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text("STOPit")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("Background service guard for macOS")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Toggle("Guard", isOn: Binding(get: { model.settings.guardEnabled }, set: { model.setGuard($0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.large)
                Text(model.settings.guardEnabled ? "ARMED" : "OFF")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(model.settings.guardEnabled ? .orange : .secondary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Toggle(
                    "Launch STOPit at login",
                    isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) })
                )
                .toggleStyle(.checkbox)
                .font(.system(size: 11))

                Spacer()

                Text("v1.0.0 · MIT")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

            if let error = model.launchAtLoginError {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
            }

            Text("STOPit only signals processes owned by your user account, never system daemons. Quitting the app stops all enforcement.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }
}

// MARK: - Status

private struct StatusCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card(title: "Status", systemImage: "shield.lefthalf.filled") {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(model.isGuardingNow ? Color.orange : Color.secondary.opacity(0.4))
                            .frame(width: 8, height: 8)
                        Text(model.statusTitle)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                    }
                    Text(model.statusDetail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(model.state.terminatedCount)")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("stops this session")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 6) {
                Chip(symbol: model.state.power.symbol, text: model.state.power.label)
                Chip(symbol: "square.stack.3d.up", text: "\(model.settings.enabledRuleIDs.count) armed")
                if model.state.isSweeping {
                    Chip(symbol: "arrow.triangle.2.circlepath", text: "sweeping", tint: .orange)
                }
                if model.coolingDownCount > 0 {
                    Chip(symbol: "pause.circle", text: "\(model.coolingDownCount) backing off", tint: .secondary)
                }

                Spacer()

                if case .paused = model.state.decision {
                    Button("Resume now") { model.resume() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
    }
}

// MARK: - Schedule

private struct ScheduleCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card(title: "When to run", systemImage: "clock.badge.checkmark") {
            SettingRow("Mode") {
                Picker("", selection: $model.settings.mode) {
                    ForEach(RunMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)
            }

            if model.settings.mode == .scheduled {
                SettingRow("Window") {
                    DatePicker("", selection: startBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                        .frame(width: 96)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    DatePicker("", selection: endBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.stepperField)
                        .frame(width: 96)
                    Text(model.settings.window.isAllDay ? "all day" : "crosses midnight")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }

            SettingRow("Power") {
                Picker("", selection: $model.settings.powerCondition) {
                    ForEach(PowerCondition.allCases) { condition in
                        Text(condition.title).tag(condition)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 200)
            }

            SettingRow("Sweep") {
                Stepper(value: $model.settings.sweepInterval, in: 5...120, step: 5) {
                    Text("re-check every \(Int(model.settings.sweepInterval.rounded())) seconds")
                        .font(.system(size: 11))
                }
                .frame(width: 250)
            }

            Text("Services that macOS relaunches are stopped again on the next sweep.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
    }

    private var startBinding: Binding<Date> {
        Binding(
            get: { AppModel.date(minutes: model.settings.window.startMinute) },
            set: { model.settings.window.startMinute = AppModel.minutes(from: $0) }
        )
    }

    private var endBinding: Binding<Date> {
        Binding(
            get: { AppModel.date(minutes: model.settings.window.endMinute) },
            set: { model.settings.window.endMinute = AppModel.minutes(from: $0) }
        )
    }
}
