import SwiftUI
import AppKit

@main
struct SSHVaultApp: App {
    @StateObject private var configService = SSHConfigService.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(configService)
                .frame(minWidth: 850, minHeight: 450)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1050, height: 650)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        MenuBarManager.shared.applyActivationPolicy()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menuBar = MenuBarManager.shared
        let silentLaunch = menuBar.hideWindowOnAutoLaunch && MenuBarManager.wasLaunchedAtLogin()
        menuBar.suppressInitialWindow = silentLaunch
        menuBar.setupStatusItem()

        if silentLaunch {
            for window in NSApp.windows where window.canBecomeMain {
                menuBar.registerMainWindow(window)
                window.orderOut(nil)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                if menuBar.suppressInitialWindow {
                    for window in NSApp.windows where window.canBecomeMain {
                        menuBar.registerMainWindow(window)
                        window.orderOut(nil)
                    }
                }
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
                    menuBar.registerMainWindow(window)
                }
                menuBar.showMainWindow()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            MenuBarManager.shared.showMainWindow()
        }
        return true
    }
}
