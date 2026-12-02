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
                    WhenCard()
                    FeaturesCard()
                    ActivityCard()
                    footer
                }
                .padding(18)
            }
        }
        .frame(minWidth: 640, minHeight: 620)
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
                Image(systemName: model.settings.appMode == .off ? "bolt.slash" : "bolt.slash.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text("STOPit")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("Keep Apple background services stopped")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("", selection: Binding(get: { model.settings.appMode }, set: { model.setMode($0) })) {
                ForEach(AppMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 250)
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

                Text("v1.1.0 · MIT")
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
        Card(title: "Status", systemImage: "shield.lefthalf.filled", subtitle: model.settings.appMode.summary) {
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
                    Text("\(model.totalRestarts)")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("restarts stopped")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                }
                .help("Each time macOS tried to run one of the stopped services again, STOPit stopped it.")
            }

            HStack(spacing: 6) {
                Chip(symbol: model.state.power.symbol, text: model.state.power.label)
                Chip(symbol: "square.stack.3d.up", text: "\(model.blockedRuleCount) processes")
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

// MARK: - When

private struct WhenCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card(title: "When", systemImage: "clock.badge.checkmark") {
            SettingRow("Runs") {
                Picker("", selection: $model.settings.schedule) {
                    ForEach(RunMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 190)
            }

            if model.settings.schedule == .scheduled {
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

            HStack(spacing: 16) {
                Toggle(
                    "Only while charging",
                    isOn: Binding(
                        get: { model.settings.powerCondition == .chargingOnly },
                        set: { model.settings.powerCondition = $0 ? .chargingOnly : .any }
                    )
                )
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))

                Stepper(value: $model.settings.sweepInterval, in: 5...120, step: 5) {
                    Text("check every \(Int(model.settings.sweepInterval.rounded()))s")
                        .font(.system(size: 11))
                }
            }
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
