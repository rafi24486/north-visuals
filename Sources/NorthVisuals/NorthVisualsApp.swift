import SwiftUI

@main
struct NorthVisualsApp: App {
    @StateObject private var state = AppState()

    init() {
        SmokeTest.runIfRequested()
    }

    var body: some Scene {
        WindowGroup("North Visuals") {
            RootView()
                .environmentObject(state)
                .environmentObject(state.usage)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1280, minHeight: 820)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1500, height: 960)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Motion Graphic") { state.newProject() }
                    .keyboardShortcut("n")
            }
        }
    }
}
