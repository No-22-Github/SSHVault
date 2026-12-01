import SwiftUI

struct SettingsView: View {
    var isInline: Bool = false

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var tm = ThemeManager.shared
    @ObservedObject private var lm = LanguageManager.shared
    @ObservedObject private var prefs = TerminalPreferences.shared
    @ObservedObject private var menuBar = MenuBarManager.shared

    @State private var isThemeExpanded = false

    private var t: AppTheme { tm.current }

    private let themeColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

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
                        .adaptiveActionButtonStyle(prominent: true)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Rectangle().fill(t.secondary.opacity(0.18)).frame(height: 0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    appearanceSection
                    windowAndStartupSection
                    terminalSection
                }
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
            }
        }
        .background(t.background)
        .tint(t.accent)
        .frame(
            minWidth: isInline ? nil : 520,
            idealWidth: isInline ? nil : 520,
            minHeight: isInline ? nil : 460,
            idealHeight: isInline ? nil : 460
        )
        .onAppear {
            menuBar.refreshLaunchAtLoginStatus()
        }
    }

    // MARK: - Appearance & Theme

    private var appearanceSection: some View {
        settingsGroup(L10n.t("APPEARANCE", "外观与显示")) {
            settingsRow(
                title: L10n.t("Language", "界面语言")
            ) {
                Picker("", selection: $lm.language) {
                    ForEach(AppLanguage.allCases, id: \.self) { lang in
                        Text(lang.pickerLabel).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }

            rowDivider

            VStack(spacing: 0) {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        isThemeExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t("Theme", "配色主题"))
                                .font(.system(size: 13))
                                .foregroundColor(t.foreground)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            themeSwatch(t)
                                .frame(width: 52, height: 14)
                            Text(t.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(t.secondary)
                            Image(systemName: isThemeExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(t.secondary.opacity(0.8))
                                .frame(width: 12)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isThemeExpanded {
                    rowDivider
                    LazyVGrid(columns: themeColumns, spacing: 8) {
                        ForEach(AppTheme.all) { theme in
                            themeCard(theme)
                        }
                    }
                    .padding(12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            rowDivider

            settingsRow(
                title: L10n.t("Mask IP / Hostname", "隐藏主机 IP / 主机名"),
                subtitle: L10n.t("Blur host addresses on tiles and menu bar tooltips", "在主机卡片与菜单栏提示中脱敏显示地址")
            ) {
                Toggle("", isOn: $prefs.maskHostIP)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
    }

    // MARK: - Window & Startup

    private var windowAndStartupSection: some View {
        settingsGroup(L10n.t("WINDOW & STARTUP", "窗口与启动")) {
            settingsRow(
                title: L10n.t("Hide Dock Icon When Closed", "关闭窗口后隐藏 Dock 图标"),
                subtitle: L10n.t("Keep only the menu bar icon after closing; Dock icon returns when reopened", "关闭主窗口后仅保留菜单栏图标，重新打开窗口时自动恢复 Dock 图标")
            ) {
                Toggle("", isOn: $menuBar.hideDockWhenClosed)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            rowDivider

            settingsRow(
                title: L10n.t("Launch at Login", "开机自启动"),
                subtitle: menuBar.launchAtLoginError
            ) {
                Toggle("", isOn: $menuBar.launchAtLogin)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            rowDivider

            settingsRow(
                title: L10n.t("Hide Window on Auto-Launch", "自启动时不显示主窗口"),
                subtitle: L10n.t("Start silently in the menu bar when logging into macOS", "开机自启动时静默驻留顶部菜单栏"),
                isDisabled: !menuBar.launchAtLogin
            ) {
                Toggle("", isOn: $menuBar.hideWindowOnAutoLaunch)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!menuBar.launchAtLogin)
            }
        }
    }

    // MARK: - Terminal

    private var terminalSection: some View {
        settingsGroup(L10n.t("TERMINAL", "终端")) {
            settingsRow(
                title: L10n.t("Default Terminal", "默认终端")
            ) {
                Picker("", selection: $prefs.defaultTerminal) {
                    ForEach(TerminalApp.allCases, id: \.self) { app in
                        Text(app.displayName).tag(app)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }

            if prefs.defaultTerminal == .custom {
                rowDivider
                settingsRow(
                    title: L10n.t("App Path", "应用路径")
                ) {
                    HStack(spacing: 8) {
                        TextField("/Applications/MyTerm.app", text: $prefs.customTerminalPath)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                            .frame(width: 220)
                        Button(L10n.t("Browse...", "浏览...")) { browseForApp() }
                            .adaptiveActionButtonStyle(prominent: false)
                            .controlSize(.small)
                    }
                }
            }

            rowDivider

            settingsRow(
                title: L10n.t("Detected Terminals", "已检测终端")
            ) {
                HStack(spacing: 8) {
                    ForEach(TerminalApp.allCases.filter { $0 != .custom }, id: \.self) { app in
                        HStack(spacing: 4) {
                            Image(systemName: app.isInstalled ? "checkmark.circle.fill" : "minus.circle")
                                .font(.system(size: 11))
                                .foregroundColor(app.isInstalled ? t.green : t.secondary.opacity(0.45))
                            Text(app.displayName)
                                .font(.system(size: 11.5, weight: app.isInstalled ? .medium : .regular))
                                .foregroundColor(app.isInstalled ? t.foreground : t.secondary.opacity(0.6))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(app.isInstalled ? t.green.opacity(0.10) : t.secondary.opacity(0.08))
                        )
                    }
                }
            }
        }
    }

    // MARK: - Theme Card & Swatch

    private func themeSwatch(_ theme: AppTheme) -> some View {
        HStack(spacing: 0) {
            theme.background
            theme.accent
            theme.cyan
            theme.green
        }
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(t.secondary.opacity(0.25), lineWidth: 0.5)
        )
    }

    private func themeCard(_ theme: AppTheme) -> some View {
        let isSelected = tm.current.id == theme.id
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                tm.select(theme)
            }
        } label: {
            VStack(spacing: 4) {
                themeSwatch(theme)
                    .frame(height: 15)
                    .padding(.horizontal, 6)

                Text(theme.name)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? t.accent : t.foreground)
                    .lineLimit(1)
            }
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? t.accent.opacity(0.14) : t.background.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isSelected ? t.accent.opacity(0.75) : t.secondary.opacity(0.18),
                        lineWidth: isSelected ? 1.5 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Native Settings Primitives

    private func settingsGroup<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(t.secondary)
                .tracking(0.5)
                .padding(.leading, 4)

            VStack(spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(t.surface.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(t.secondary.opacity(0.16), lineWidth: 0.5)
            )
        }
    }

    private func settingsRow<Control: View>(
        title: String,
        subtitle: String? = nil,
        isDisabled: Bool = false,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundColor(isDisabled ? t.secondary.opacity(0.6) : t.foreground)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(t.secondary.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(t.secondary.opacity(0.14))
            .frame(height: 0.5)
            .padding(.leading, 14)
    }

    // MARK: - Helpers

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
