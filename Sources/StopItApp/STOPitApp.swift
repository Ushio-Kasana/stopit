import SwiftUI

@main
struct STOPitApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("STOPit", id: "main") {
            ContentView()
                .environmentObject(model)
        }
        .defaultSize(width: 660, height: 780)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra {
            MenuBarPanel()
                .environmentObject(model)
        } label: {
            Image(systemName: model.settings.appMode == .off ? "bolt.slash" : "bolt.slash.fill")
        }
        .menuBarExtraStyle(.window)
    }
}
