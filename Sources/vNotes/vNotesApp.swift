import SwiftUI
import AppKit
import vNotesKit

@main
struct vNotesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var settingsStore = NoteStore()
    @StateObject private var themeStore = ThemeStore.shared

    var body: some Scene {
        WindowGroup(for: URL.self) { $url in
            NoteWindowView(url: url)
                .frame(minWidth: 900, minHeight: 500)
                .themed()
                .applyAppearance(themeStore.appearance)
        }
        .defaultSize(width: 1000, height: 680)
        .commands {
            AppCommands()
            ToolbarCommands()
            InspectorCommands()
        }

        Settings {
            PreferencesView()
                .environmentObject(settingsStore)
                .environmentObject(themeStore)
                .themed()
                .applyAppearance(themeStore.appearance)
        }
        .defaultSize(width: 760, height: 620)
        .windowResizability(.contentMinSize)
    }
}

/// Handles the AppKit-side callbacks that SwiftUI does not cover.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            NoteWindowCoordinator.open(urls)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            NoteWindowCoordinator.saveAll()
        }
        return .terminateNow
    }
}
