import SwiftUI

struct TermiusImportView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var configService: SSHConfigService
    @ObservedObject private var tm = ThemeManager.shared
    @ObservedObject private var lm = LanguageManager.shared

    @State private var linkText = ""
    @State private var importedCount = 0
    @State private var didImport = false
    @State private var selectedGroupID: UUID?

    private var t: AppTheme { tm.current }

    var body: some View {
        VStack(spacing: 0) {
            // Title bar
            HStack {
                Text(L10n.t("Import from Termius", "从 Termius 导入"))
                    .font(.title2)
                    .fontWeight(.bold)
                Spacer()
                Button(L10n.t("Cancel", "取消")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.t("Paste one or more Termius sharing links (one per line):", "粘贴一个或多个 Termius 分享链接（每行一个）："))
                    .font(.subheadline)
                    .foregroundColor(t.secondary)

                TextEditor(text: $linkText)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 120, maxHeight: 200)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(t.secondary.opacity(0.3))
                    )

                if !configService.groups.isEmpty {
                    HStack {
                        Text(L10n.t("Add to group:", "添加到分组："))
                            .font(.subheadline)
                            .foregroundColor(t.secondary)
                        Picker("", selection: $selectedGroupID) {
                            Text(L10n.t("None", "无")).tag(UUID?.none)
                            ForEach(configService.groups) { group in
                                Text(group.name).tag(UUID?.some(group.id))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                }

                if didImport {
                    HStack(spacing: 6) {
                        Image(systemName: importedCount > 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundColor(importedCount > 0 ? t.green : t.orange)
                        Text(importedCount > 0
                            ? (lm.isChinese ? "已导入 \(importedCount) 台主机。" : "Imported \(importedCount) host\(importedCount == 1 ? "" : "s").")
                            : L10n.t("No valid Termius links found.", "未找到有效的 Termius 链接。"))
                            .font(.subheadline)
                            .foregroundColor(importedCount > 0 ? t.green : t.orange)
                    }
                }
            }
            .padding(24)

            Divider()

            HStack {
                Spacer()
                if didImport && importedCount > 0 {
                    Button(L10n.t("Done", "完成")) { dismiss() }
                        .keyboardShortcut(.defaultAction)
                        .adaptiveActionButtonStyle(prominent: true)
                } else {
                    Button(L10n.t("Cancel", "取消")) { dismiss() }
                        .adaptiveActionButtonStyle(prominent: false)
                    Button(L10n.t("Import", "导入")) { performImport() }
                        .keyboardShortcut(.defaultAction)
                        .adaptiveActionButtonStyle(prominent: true)
                        .disabled(linkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding()
        }
        .frame(width: 500)
    }

    // MARK: - OS → Icon mapping

    private static let osIconMap: [String: String] = [
        "debian": "terminal",
        "ubuntu": "terminal",
        "centos": "terminal",
        "fedora": "terminal",
        "linux": "terminal",
        "windows": "desktopcomputer",
        "macos": "laptopcomputer",
        "darwin": "laptopcomputer",
    ]

    // MARK: - Import

    private func performImport() {
        let lines = linkText.components(separatedBy: .newlines)
        var importedHosts: [SSHHost] = []

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let host = parseTermiusLink(trimmed) {
                importedHosts.append(host)
            }
        }

        if !importedHosts.isEmpty {
            configService.addHosts(importedHosts)
        }

        // Assign imported hosts to selected group
        if let groupID = selectedGroupID,
           let idx = configService.groups.firstIndex(where: { $0.id == groupID }) {
            for host in importedHosts {
                if !configService.groups[idx].hostIDs.contains(host.host) {
                    configService.groups[idx].hostIDs.append(host.host)
                }
            }
            configService.saveGroups()
        }

        importedCount = importedHosts.count
        didImport = true
    }

    private func parseTermiusLink(_ urlString: String) -> SSHHost? {
        guard let url = URL(string: urlString),
              let fragment = url.fragment, !fragment.isEmpty else {
            return nil
        }

        var params: [String: String] = [:]
        for pair in fragment.components(separatedBy: "&") {
            let kv = pair.components(separatedBy: "=")
            guard kv.count == 2 else { continue }
            let key = kv[0].removingPercentEncoding ?? kv[0]
            let value = kv[1].removingPercentEncoding ?? kv[1]
            params[key.lowercased()] = value
        }

        guard let ip = params["ip"], !ip.isEmpty else { return nil }

        let parsedPort: Int? = params["port"].flatMap { Int($0) }
        let port: Int? = parsedPort.flatMap { (1...65535).contains($0) ? $0 : nil }
        let label = params["label"] ?? ""
        let user = params["username"] ?? ""
        let os = params["os"]?.lowercased() ?? ""
        let icon = Self.osIconMap[os] ?? ""

        let alias = label.isEmpty
            ? SSHConfig.sanitizeAlias(ip)
            : SSHConfig.sanitizeAlias(label)

        return SSHConfig.sanitizeHost(SSHHost(
            host: alias,
            label: label,
            hostName: ip,
            user: user,
            port: port,
            icon: icon
        ))
    }
}
