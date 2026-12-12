import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (`swift run`) rather than a .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Files/folders dropped on the Dock icon or opened via "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { ScanModel.shared.scanNow(urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            if ScanModel.shared.phase.isActive { ScanModel.shared.cancel() }
            UpdateModel.shared.cancel()
        }
        return .terminateNow
    }
}

@main
struct ClamAVGUIApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(AppGlass.preferenceKey) private var glassAppearance = GlassPreference.system.rawValue

    var body: some Scene {
        Window("ClamAV GUI", id: "main") {
            ContentView()
                .preferredColorScheme(GlassPreference(rawValue: glassAppearance)?.colorScheme)
        }
        .defaultSize(width: 820, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Files or Folders…") { ContentView.chooseTargets() }
                .keyboardShortcut("o")
            }
            CommandMenu("Scan") {
                Button("Start Scan") { ScanModel.shared.start() }
                .keyboardShortcut("r")
                Button("Stop Scan") { ScanModel.shared.cancel() }
                .keyboardShortcut(".")
                Divider()
                Button("Update Virus Signatures") { UpdateModel.shared.update() }
                .keyboardShortcut("u", modifiers: [.command, .shift])
                Divider()
                Button("Show Quarantine Folder") {
                    let dir = ScanModel.quarantineDirectory
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(dir)
                }
                Button("Show Scan Reports") {
                    let dir = ScanModel.reportsDirectory
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(dir)
                }
            }
        }

        Settings {
            SettingsView()
                .preferredColorScheme(GlassPreference(rawValue: glassAppearance)?.colorScheme)
        }
    }
}
