import AppKit
import ServiceManagement
import SwiftUI
import os

private let menuBarLogger = Logger(subsystem: "com.lzdevs.sshvault", category: "menubar")

/// Manages the macOS menu bar icon, hierarchical quick-connect menu, Dock visibility, and Launch at Login.
final class MenuBarManager: NSObject, ObservableObject {
    static let shared = MenuBarManager()

    private static let hideDockWhenClosedKey = "hideDockWhenClosed"
    private static let hideWindowOnAutoLaunchKey = "hideWindowOnAutoLaunch"

    /// When true, closing the main window hides the Dock icon (menu bar icon remains);
    /// reopening the main window restores the Dock icon automatically.
    @Published var hideDockWhenClosed: Bool {
        didSet {
            UserDefaults.standard.set(hideDockWhenClosed, forKey: Self.hideDockWhenClosedKey)
            syncActivationPolicyForCurrentWindowState()
        }
    }

    @Published var launchAtLogin: Bool {
        didSet {
            guard !isSyncingLaunchAtLogin else { return }
            updateLaunchAtLogin(launchAtLogin)
        }
    }

    @Published var hideWindowOnAutoLaunch: Bool {
        didSet {
            UserDefaults.standard.set(hideWindowOnAutoLaunch, forKey: Self.hideWindowOnAutoLaunchKey)
        }
    }

    @Published var launchAtLoginError: String?

    /// When true (during silent auto-launch), newly created main windows are hidden instead of shown.
    var suppressInitialWindow = false

    private var isSyncingLaunchAtLogin = false
    private var statusItem: NSStatusItem?
    private weak var mainWindow: NSWindow?

    private override init() {
        if UserDefaults.standard.object(forKey: Self.hideDockWhenClosedKey) == nil {
            self.hideDockWhenClosed = true
        } else {
            self.hideDockWhenClosed = UserDefaults.standard.bool(forKey: Self.hideDockWhenClosedKey)
        }
        if UserDefaults.standard.object(forKey: Self.hideWindowOnAutoLaunchKey) == nil {
            self.hideWindowOnAutoLaunch = true
        } else {
            self.hideWindowOnAutoLaunch = UserDefaults.standard.bool(forKey: Self.hideWindowOnAutoLaunchKey)
        }
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        super.init()
    }

    func refreshLaunchAtLoginStatus() {
        let enabled = (SMAppService.mainApp.status == .enabled)
        if launchAtLogin != enabled {
            isSyncingLaunchAtLogin = true
            launchAtLogin = enabled
            isSyncingLaunchAtLogin = false
        }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            menuBarLogger.error("Failed to update Launch at Login: \(error.localizedDescription, privacy: .public)")
            launchAtLoginError = error.localizedDescription
            // Revert toggle to actual system state
            refreshLaunchAtLoginStatus()
        }
    }

    /// Returns true if the app was launched automatically at macOS login (or with --background).
    static func wasLaunchedAtLogin() -> Bool {
        if CommandLine.arguments.contains("--background") {
            return true
        }
        guard let event = NSAppleEventManager.shared().currentAppleEvent else {
            return false
        }
        return event.eventID == kAEOpenApplication
            && event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    // MARK: - Setup

    func setupStatusItem() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = Self.makeVerticalKeyIcon()
            button.toolTip = L10n.t("SSHVault — Click to Quick Connect", "SSHVault — 点击快速连接服务器")
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
    }

    /// Draws a crisp, monochrome vertical key template icon tailored for the macOS menu bar.
    private static func makeVerticalKeyIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()

            // Key bow (top ring with hollow center)
            let bowPath = NSBezierPath()
            bowPath.windingRule = .evenOdd
            bowPath.appendOval(in: NSRect(x: 4.8, y: 9.2, width: 8.4, height: 8.4))
            bowPath.appendOval(in: NSRect(x: 7.0, y: 11.4, width: 4.0, height: 4.0))
            bowPath.fill()

            // Vertical shaft
            let shaft = NSBezierPath(
                roundedRect: NSRect(x: 7.9, y: 1.4, width: 2.2, height: 8.6),
                xRadius: 1.1,
                yRadius: 1.1
            )
            shaft.fill()

            // Lower tooth (slightly longer)
            let tooth1 = NSBezierPath(
                roundedRect: NSRect(x: 9.4, y: 2.2, width: 3.8, height: 1.9),
                xRadius: 0.9,
                yRadius: 0.9
            )
            tooth1.fill()

            // Upper tooth (slightly shorter)
            let tooth2 = NSBezierPath(
                roundedRect: NSRect(x: 9.4, y: 5.1, width: 3.0, height: 1.9),
                xRadius: 0.9,
                yRadius: 0.9
            )
            tooth2.fill()

            return true
        }
        image.isTemplate = true
        return image
    }

    func registerMainWindow(_ window: NSWindow) {
        if mainWindow !== window {
            mainWindow = window
            window.delegate = self
        }
        if suppressInitialWindow {
            window.orderOut(nil)
        }
    }

    func applyInitialActivationPolicy(silentLaunch: Bool) {
        if silentLaunch && hideDockWhenClosed {
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
        }
    }

    func syncActivationPolicyForCurrentWindowState() {
        let hasVisibleMainWindow = (mainWindow?.isVisible == true)
            || NSApp.windows.contains(where: { $0.canBecomeMain && $0.isVisible })
        if hasVisibleMainWindow || !hideDockWhenClosed {
            if NSApp.activationPolicy() != .regular {
                NSApp.setActivationPolicy(.regular)
            }
        } else {
            if NSApp.activationPolicy() != .accessory {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    func showMainWindow() {
        suppressInitialWindow = false
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        DispatchQueue.main.async { [weak self] in
            if #available(macOS 14.0, *) {
                NSApp.activate()
            } else {
                NSApp.activate(ignoringOtherApps: true)
            }
            if let window = self?.mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain }) {
                if window.isMiniaturized {
                    window.deminiaturize(nil)
                }
                window.makeKeyAndOrderFront(nil)
            }
        }
    }

    // MARK: - Click Handling

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        showContextMenu()
    }

    private func showContextMenu() {
        guard let statusItem, let button = statusItem.button else { return }
        let menu = buildMenu()
        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: - Hierarchical Menu Construction

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let configService = SSHConfigService.shared
        let sortRaw = UserDefaults.standard.string(forKey: "hostSortOrder") ?? HostSortOrder.defaultOrder.rawValue
        let sortOrder = HostSortOrder(rawValue: sortRaw) ?? .defaultOrder
        let sortedHosts = configService.sortHosts(configService.hosts, by: sortOrder)

        let normalGroups = configService.groups.filter { !$0.isHiddenGroup }
        let hiddenGroups = configService.groups.filter { $0.isHiddenGroup }
        let allGroupedAliases = Set(configService.groups.flatMap(\.hostIDs))
        let ungroupedHosts = sortedHosts.filter { !allGroupedAliases.contains($0.host) }

        var hasAnyHostItem = false

        // 1. Normal groups as submenus
        for group in normalGroups {
            let hostsInGroup = sortedHosts.filter { group.hostIDs.contains($0.host) }
            let groupItem = makeGroupSubmenuItem(
                title: "\(group.name) (\(hostsInGroup.count))",
                symbolName: "folder",
                hosts: hostsInGroup
            )
            menu.addItem(groupItem)
            hasAnyHostItem = true
        }

        // 2. Ungrouped hosts
        if !ungroupedHosts.isEmpty {
            if configService.groups.isEmpty {
                for host in ungroupedHosts {
                    menu.addItem(makeHostMenuItem(host))
                }
            } else {
                let ungroupedItem = makeGroupSubmenuItem(
                    title: "\(L10n.t("Ungrouped", "未分组")) (\(ungroupedHosts.count))",
                    symbolName: "tray",
                    hosts: ungroupedHosts
                )
                menu.addItem(ungroupedItem)
            }
            hasAnyHostItem = true
        }

        // 3. Hidden groups (only if they contain hosts)
        let nonEmptyHidden = hiddenGroups.filter { group in
            sortedHosts.contains { group.hostIDs.contains($0.host) }
        }
        if !nonEmptyHidden.isEmpty {
            if hasAnyHostItem {
                menu.addItem(.separator())
            }
            for group in nonEmptyHidden {
                let hostsInGroup = sortedHosts.filter { group.hostIDs.contains($0.host) }
                let groupItem = makeGroupSubmenuItem(
                    title: "\(group.name) (\(hostsInGroup.count))",
                    symbolName: "eye.slash",
                    hosts: hostsInGroup
                )
                menu.addItem(groupItem)
                hasAnyHostItem = true
            }
        }

        if !hasAnyHostItem {
            let emptyItem = NSMenuItem(
                title: L10n.t("No Hosts", "暂无主机"),
                action: nil,
                keyEquivalent: ""
            )
            emptyItem.isEnabled = false
            menu.addItem(emptyItem)
        }

        // 4. App actions
        menu.addItem(.separator())

        let openItem = NSMenuItem(
            title: L10n.t("Open Main Window", "打开主窗口"),
            action: #selector(openMainWindowAction),
            keyEquivalent: ""
        )
        openItem.target = self
        openItem.image = symbolImage("macwindow")
        menu.addItem(openItem)

        let quitItem = NSMenuItem(
            title: L10n.t("Quit SSHVault", "退出 SSHVault"),
            action: #selector(quitAppAction),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    private func makeGroupSubmenuItem(title: String, symbolName: String, hosts: [SSHHost]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.image = symbolImage(symbolName)

        let submenu = NSMenu()
        if hosts.isEmpty {
            let empty = NSMenuItem(
                title: L10n.t("Empty", "空分组"),
                action: nil,
                keyEquivalent: ""
            )
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            for host in hosts {
                submenu.addItem(makeHostMenuItem(host))
            }
        }
        item.submenu = submenu
        return item
    }

    private func makeHostMenuItem(_ host: SSHHost) -> NSMenuItem {
        let item = NSMenuItem(
            title: host.displayName,
            action: host.isWildcard ? nil : #selector(connectHostAction(_:)),
            keyEquivalent: ""
        )
        item.target = self
        item.representedObject = host
        item.isEnabled = !host.isWildcard

        let iconName = host.isWildcard ? "asterisk" : (host.icon.isEmpty ? "server.rack" : host.icon)
        item.image = symbolImage(iconName)

        if !host.hostName.isEmpty {
            let displayHost = TerminalPreferences.shared.maskHostIP ? "***.***.***.***" : host.hostName
            var detail = host.user.isEmpty ? displayHost : "\(host.user)@\(displayHost)"
            if let port = host.port, port != TerminalService.defaultSSHPort {
                detail += ":\(port)"
            }
            item.toolTip = detail
        }

        return item
    }

    private func symbolImage(_ name: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }

    // MARK: - Menu Actions

    @objc private func connectHostAction(_ sender: NSMenuItem) {
        guard let host = sender.representedObject as? SSHHost else { return }
        SSHConfigService.shared.recordHostUsed(host)
        TerminalService.connect(to: host)
    }

    @objc private func openMainWindowAction() {
        showMainWindow()
    }

    @objc private func quitAppAction() {
        NSApp.terminate(nil)
    }
}

// MARK: - NSWindowDelegate

extension MenuBarManager: NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        if hideDockWhenClosed {
            DispatchQueue.main.async {
                NSApp.setActivationPolicy(.accessory)
            }
        }
        return false
    }
}
