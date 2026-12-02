import AppKit
import StopItCore
import SwiftUI

struct MenuBarPanel: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            header
            Divider()

            Picker("", selection: Binding(get: { model.settings.appMode }, set: { model.setMode($0) })) {
                ForEach(AppMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            VStack(alignment: .leading, spacing: 2) {
                Text(model.statusTitle)
                    .font(.system(size: 12, weight: .semibold))
                Text(model.statusDetail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                Chip(symbol: "square.stack.3d.up", text: "\(model.blockedRuleCount) processes")
                Chip(symbol: "bolt.slash", text: "\(model.totalRestarts) restarts stopped", tint: .orange)
            }

            if case .paused = model.state.decision {
                Button("Resume now") { model.resume() }
                    .controlSize(.small)
            } else {
                Button("Pause for 1 hour") { model.pause(hours: 1) }
                    .controlSize(.small)
                    .disabled(model.settings.appMode == .off)
            }

            Divider()

            Button {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Label("Open STOPit", systemImage: "macwindow")
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5))

            Button {
                model.shutdown()
                NSApp.terminate(nil)
            } label: {
                Label("Quit", systemImage: "power")
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5))
            .keyboardShortcut("q")
        }
        .padding(13)
        .frame(width: 310)
        .tint(.orange)
        .task { model.start() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.orange.opacity(0.18))
                Image(systemName: model.settings.appMode == .off ? "bolt.slash" : "bolt.slash.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.orange)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text("STOPit").font(.system(size: 13, weight: .semibold, design: .rounded))
                Text(model.state.power.label).font(.system(size: 9.5)).foregroundStyle(.secondary)
            }

            Spacer()

            Circle()
                .fill(model.isGuardingNow ? Color.orange : Color.secondary.opacity(0.35))
                .frame(width: 7, height: 7)
        }
    }
}
