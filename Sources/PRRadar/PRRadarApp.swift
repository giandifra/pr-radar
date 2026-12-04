import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hide Dock icon so the app lives purely in the macOS menu bar.
        NSApp.setActivationPolicy(.accessory)
    }
}

@main
struct PRRadarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store: PRStore
    @StateObject private var updateStore = UpdateStore()

    init() {
        let settings = SettingsStore()
        _store = StateObject(wrappedValue: PRStore(settings: settings))
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: store, settings: store.settings, updateStore: updateStore)
        } label: {
            MenuBarLabelView(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}
