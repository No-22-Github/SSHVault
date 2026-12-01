import SwiftUI

struct SettingsView: View {
    var isInline: Bool = false

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var tm = ThemeManager.shared
    @ObservedObject private var lm = LanguageManager.shared
    @ObservedObject private var prefs = TerminalPreferences.shared
    @ObservedObject private var menuBar = MenuBarManager.shared

    private var t: AppTheme { tm.current }

    private let themeColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.t("Settings", "设置"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(t.foreground)
                Spacer()
                if !isInline {
                    Button(L10n.t("Done", "完成")) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Rectangle().fill(t.secondary.opacity(0.2)).frame(height: 0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    displaySection
                    terminalSection
                    availabilitySection
                    themeSection
                }
                .padding(16)
            }
        }
        .background(t.background)
        .frame(
            minWidth: isInline ? nil : 480,
            idealWidth: isInline ? nil : 480,
            minHeight: isInline ? nil : 440,
            idealHeight: isInline ? nil : 440
        )
    }

    // MARK: - Theme Section

    private var themeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(L10n.t("THEME", "主题"))

            LazyVGrid(columns: themeColumns, spacing: 6) {
                ForEach(AppTheme.all) { theme in
                    themeCard(theme)
                }
            }
        }
    }

    private func themeCard(_ theme: AppTheme) -> some View {
        let isSelected = tm.current.id == theme.id
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                tm.select(theme)
            }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 0) {
                    theme.background
                    theme.accent
                    theme.cyan
                    theme.green
                }
                .frame(height: 14)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                .padding(.horizontal, 6)

                Text(theme.name)
                    .font(.system(size: 9.5, weight: isSelected ? .bold : .medium))
                    .foregroundColor(t.foreground)
                    .lineLimit(1)
            }
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(isSelected ? t.accent.opacity(0.12) : t.surface.opacity(0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(
                        isSelected ? t.accent.opacity(0.6) : t.secondary.opacity(0.15),
                        lineWidth: isSelected ? 1.5 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Display Section

    private var displaySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(L10n.t("DISPLAY", "显示与语言"))

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L10n.t("Language", "界面语言"))
                        .font(.system(size: 12))
                        .foregroundColor(t.secondary)
                        .frame(width: 100, alignment: .trailing)
                    Picker("", selection: $lm.language) {
                        ForEach(AppLanguage.allCases, id: \.self) { lang in
                            Text(lang.pickerLabel).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 200)
                }

                Toggle(L10n.t("Mask IP / hostname on host tiles", "在主机卡片上隐藏 IP / 主机名"), isOn: $prefs.maskHostIP)
                    .font(.system(size: 12))
                    .foregroundColor(t.foreground)
                    .toggleStyle(.switch)

                Toggle(L10n.t("Show icon in Dock", "在 Dock 栏显示图标"), isOn: $menuBar.showInDock)
                    .font(.system(size: 12))
                    .foregroundColor(t.foreground)
                    .toggleStyle(.switch)

                Toggle(L10n.t("Launch at login", "开机自启动"), isOn: $menuBar.launchAtLogin)
                    .font(.system(size: 12))
                    .foregroundColor(t.foreground)
                    .toggleStyle(.switch)

                Toggle(L10n.t("Hide window on auto-launch", "自启动时不显示主窗口"), isOn: $menuBar.hideWindowOnAutoLaunch)
                    .font(.system(size: 12))
                    .foregroundColor(menuBar.launchAtLogin ? t.foreground : t.secondary)
                    .toggleStyle(.switch)
                    .padding(.leading, 18)
                    .disabled(!menuBar.launchAtLogin)

                if let err = menuBar.launchAtLoginError {
                    Text(err)
                        .font(.system(size: 10.5))
                        .foregroundColor(t.red)
                }

                Text(L10n.t(
                    "When Dock icon is off, closing the window keeps SSHVault running in the top menu bar (click to quick connect or open window).",
                    "关闭 Dock 图标后，关闭主窗口时 SSHVault 仅保留在顶部菜单栏运行（左键或右键均可快速连接或打开主窗口）。"
                ))
                .font(.system(size: 10.5))
                .foregroundColor(t.secondary)
            }
            .onAppear {
                menuBar.refreshLaunchAtLoginStatus()
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 9).fill(t.surface.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(t.secondary.opacity(0.15), lineWidth: 0.5))
        }
    }

    // MARK: - Terminal Section

    private var terminalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(L10n.t("DEFAULT TERMINAL", "默认终端"))

            VStack(spacing: 8) {
                HStack {
                    Text(L10n.t("Terminal App", "终端应用"))
                        .font(.system(size: 12))
                        .foregroundColor(t.secondary)
                        .frame(width: 100, alignment: .trailing)
                    Picker("", selection: $prefs.defaultTerminal) {
                        ForEach(TerminalApp.allCases, id: \.self) { app in
                            Text(app.displayName).tag(app)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 200)
                }

                if prefs.defaultTerminal == .custom {
                    HStack {
                        Text(L10n.t("App Path", "应用路径"))
                            .font(.system(size: 12))
                            .foregroundColor(t.secondary)
                            .frame(width: 100, alignment: .trailing)
                        TextField("/Applications/MyTerm.app", text: $prefs.customTerminalPath)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                        Button(L10n.t("Browse...", "浏览...")) { browseForApp() }
                            .font(.system(size: 12))
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 9).fill(t.surface.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(t.secondary.opacity(0.15), lineWidth: 0.5))
        }
    }

    // MARK: - Availability Section

    private var availabilitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(L10n.t("AVAILABILITY", "终端检测"))

            VStack(spacing: 6) {
                ForEach(TerminalApp.allCases.filter { $0 != .custom }, id: \.self) { app in
                    HStack(spacing: 8) {
                        Image(systemName: app.isInstalled ? "checkmark.circle.fill" : "xmark.circle")
                            .font(.system(size: 12))
                            .foregroundColor(app.isInstalled ? t.green : t.secondary.opacity(0.4))
                        Text(app.displayName)
                            .font(.system(size: 12))
                            .foregroundColor(app.isInstalled ? t.foreground : t.secondary)
                        Spacer()
                        if app.isInstalled {
                            Text(L10n.t("Installed", "已安装"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(t.green.opacity(0.7))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(app.isInstalled ? t.green.opacity(0.04) : .clear)
                    )
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 9).fill(t.surface.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(t.secondary.opacity(0.15), lineWidth: 0.5))
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(t.secondary)
                .tracking(0.6)
            Rectangle()
                .fill(t.secondary.opacity(0.2))
                .frame(height: 0.5)
        }
    }

    private func browseForApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url {
            prefs.customTerminalPath = url.path
        }
    }
}
