import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var tm = ThemeManager.shared
    @ObservedObject private var lm = LanguageManager.shared

    private var t: AppTheme { tm.current }
    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    var body: some View {
        VStack(spacing: 16) {
            Spacer().frame(height: 8)

            Image(systemName: "server.rack")
                .font(.system(size: 44, weight: .thin))
                .foregroundColor(t.accent)

            Text("SSHVault")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(t.foreground)

            Text(lm.isChinese ? "版本 \(version)" : "Version \(version)")
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(t.secondary)

            Text(L10n.t(
                "A lightweight macOS SSH connection manager.\nManage hosts, keys, and SFTP connections.",
                "轻量级 macOS SSH 连接管理器。\n轻松管理主机配置、SSH 密钥与 SFTP 连接。"
            ))
                .font(.system(size: 12))
                .foregroundColor(t.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            Divider().padding(.horizontal, 30)

            VStack(spacing: 8) {
                linkRow(label: "GitHub", url: "https://github.com/LZDevs/SSHVault", icon: "chevron.left.forwardslash.chevron.right")
                linkRow(label: L10n.t("Releases", "发布版本"), url: "https://github.com/LZDevs/SSHVault/releases", icon: "arrow.down.circle")
                linkRow(label: L10n.t("Report Issue", "反馈问题"), url: "https://github.com/LZDevs/SSHVault/issues", icon: "exclamationmark.bubble")
            }

            Divider().padding(.horizontal, 30)

            Text("Made by LZDevs")
                .font(.system(size: 11))
                .foregroundColor(t.secondary.opacity(0.6))

            Button(L10n.t("Close", "关闭")) { dismiss() }
                .adaptiveActionButtonStyle(prominent: true)
                .keyboardShortcut(.cancelAction)

            Spacer().frame(height: 8)
        }
        .frame(width: 300)
        .padding(.vertical, 8)
    }

    private func linkRow(label: String, url: String, icon: String) -> some View {
        Button {
            if let url = URL(string: url) {
                NSWorkspace.shared.open(url)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .frame(width: 16)
                    .foregroundColor(t.accent)
                Text(label)
                    .font(.system(size: 12))
                    .foregroundColor(t.foreground)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9))
                    .foregroundColor(t.secondary.opacity(0.5))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(t.surface.opacity(0.5)))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 30)
    }
}
