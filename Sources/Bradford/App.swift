import SwiftUI

@main
struct BradfordApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Bradford", id: "main") {
            MainView()
                .environmentObject(AppState.shared)
                .environmentObject(Store.shared)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 680)

        Settings {
            SettingsView().frame(width: 460, height: 380).dropdownHost()
                .environmentObject(AppState.shared).preferredColorScheme(.dark)
        }

        MenuBarExtra("Bradford", systemImage: "waveform") { MenuContent() }
    }
}

private struct MenuContent: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Bradford") { openWindow(id: "main"); NSApp.activate() }
        Button("Start or stop dictation") { AppState.shared.toggleDictation() }
        Button("Start or stop captions") { AppState.shared.toggleCaptions() }
        SettingsLink { Text("Settings…") }
        Divider()
        Button("Quit Bradford") { NSApp.terminate(nil) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayController?
    private var captions: CaptionController?
    private var hotkeys: Hotkeys?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !SelfTest.files.isEmpty {
            Task.detached { await SelfTest.run(); exit(0) }
            return
        }
        let state = AppState.shared
        overlay = OverlayController(state: state)
        captions = CaptionController(state: state)
        hotkeys = Hotkeys(
            dictate: { state.toggleDictation() },
            captions: { state.toggleCaptions() }
        )
        state.prepareModel()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { Store.shared.saveNow() }
}
