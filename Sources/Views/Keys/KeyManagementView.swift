import SwiftUI

struct KeyManagementView: View {
    var isInline: Bool = false

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var tm = ThemeManager.shared
    @ObservedObject private var lm = LanguageManager.shared
    @State private var keys: [SSHKeyInfo] = []
    @State private var showingGenerate = false
    @State private var newKeyName = ""
    @State private var newKeyType = "ed25519"
    @State private var newKeyComment = ""
    @State private var newKeyPassphrase = ""
    @State private var generationResult: String?
    @State private var copiedKeyID: String?
    @State private var agentRunning: Bool = false

    private let keyService = SSHKeyService.shared
    private var t: AppTheme { tm.current }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.t("SSH Keys", "SSH 密钥"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(t.foreground)
                Spacer()
                Button { showingGenerate = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                        Text(L10n.t("Generate", "生成密钥")).font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(t.green)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(t.green.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(t.green.opacity(0.25), lineWidth: 0.5))
                }.buttonStyle(.plain)
                if !isInline {
                    Button(L10n.t("Done", "完成")) { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)

            Rectangle().fill(t.secondary.opacity(0.2)).frame(height: 0.5)

            HStack(spacing: 6) {
                Circle()
                    .fill(agentRunning ? t.green : t.secondary.opacity(0.4))
                    .frame(width: 7, height: 7)
                Text(agentRunning ? L10n.t("ssh-agent running", "ssh-agent 运行中") : L10n.t("ssh-agent not detected", "未检测到 ssh-agent"))
                    .font(.system(size: 10.5))
                    .foregroundColor(agentRunning ? t.green : t.secondary)
                Spacer()
                if agentRunning {
                    let loadedCount = keys.filter(\.isLoadedInAgent).count
                    Text(lm.isChinese ? "已加载 \(loadedCount) 个" : "\(loadedCount) loaded")
                        .font(.system(size: 10.5))
                        .foregroundColor(t.secondary.opacity(0.7))
                    if loadedCount > 0 {
                        Button {
                            Task {
                                await Task.detached(priority: .userInitiated) {
                                    _ = SSHKeyService.shared.removeAllKeysFromAgent()
                                }.value
                                await refreshKeys()
                            }
                        } label: {
                            Text(L10n.t("Remove All", "全部移除"))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(t.pink)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 4).fill(t.pink.opacity(0.1)))
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(.horizontal, 16).padding(.vertical, 6)

            Rectangle().fill(t.secondary.opacity(0.2)).frame(height: 0.5)

            if keys.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(keys) { key in keyCard(key) }
                    }.padding(16)
                }
            }

            Rectangle().fill(t.secondary.opacity(0.2)).frame(height: 0.5)
            HStack {
                Image(systemName: "folder").font(.system(size: 11)).foregroundColor(t.secondary.opacity(0.6))
                Text("~/.ssh/").font(.system(size: 10.5, design: .monospaced)).foregroundColor(t.secondary.opacity(0.6))
                Spacer()
                if agentRunning {
                    let agentCount = keys.filter(\.isLoadedInAgent).count
                    Text(lm.isChinese ? "\(agentCount) 个在 agent /" : "\(agentCount) in agent /")
                        .font(.system(size: 10.5)).foregroundColor(t.secondary.opacity(0.7))
                }
                Text(lm.isChinese ? "共 \(keys.count) 个密钥" : "\(keys.count) key\(keys.count == 1 ? "" : "s")")
                    .font(.system(size: 10.5)).foregroundColor(t.secondary.opacity(0.7))
            }.padding(.horizontal, 16).padding(.vertical, 6)
        }
        .background(t.background)
        .task { await refreshKeys() }
        .sheet(isPresented: $showingGenerate) { generateKeySheet }
        .alert(L10n.t("Key Generated", "密钥生成结果"), isPresented: .init(
            get: { generationResult != nil }, set: { if !$0 { generationResult = nil } }
        )) { Button(L10n.t("OK", "好")) { generationResult = nil } } message: { Text(generationResult ?? "") }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(t.accent.opacity(0.08)).frame(width: 64, height: 64)
                Image(systemName: "key.fill").font(.system(size: 28)).foregroundColor(t.accent.opacity(0.5))
            }
            Text(L10n.t("No SSH keys found", "未找到 SSH 密钥")).font(.system(size: 15, weight: .semibold)).foregroundColor(t.foreground.opacity(0.7))
            Text(L10n.t("Keys in ~/.ssh/ will appear here", "~/.ssh/ 目录下的密钥会显示在这里")).font(.system(size: 12)).foregroundColor(t.secondary)
            Button { showingGenerate = true } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                    Text(L10n.t("Generate New Key", "生成新密钥")).font(.system(size: 12.5, weight: .medium))
                }
                .foregroundColor(t.green)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 7).fill(t.green.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(t.green.opacity(0.3), lineWidth: 0.5))
            }.buttonStyle(.plain).padding(.top, 4)
            Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Key Card

    func keyCard(_ key: SSHKeyInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(t.pink.opacity(0.12)).frame(width: 34, height: 34)
                    Image(systemName: "key.fill").font(.system(size: 13, weight: .medium)).foregroundColor(t.pink)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(key.name).font(.system(size: 12.5, weight: .semibold)).foregroundColor(t.foreground)
                    if !key.comment.isEmpty {
                        Text(key.comment).font(.system(size: 10.5)).foregroundColor(t.secondary).lineLimit(1)
                    }
                }
                Spacer()
                Text(key.keyType.uppercased())
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(t.cyan)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Capsule().fill(t.cyan.opacity(0.1)))
                    .overlay(Capsule().strokeBorder(t.cyan.opacity(0.2), lineWidth: 0.5))
                if agentRunning {
                    if key.isLoadedInAgent {
                        Text(L10n.t("In Agent", "已加载"))
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundColor(t.green)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Capsule().fill(t.green.opacity(0.1)))
                            .overlay(Capsule().strokeBorder(t.green.opacity(0.2), lineWidth: 0.5))
                        Button {
                            let path = key.privateKeyPath
                            Task {
                                await Task.detached(priority: .userInitiated) {
                                    _ = SSHKeyService.shared.removeKeyFromAgent(keyPath: path)
                                }.value
                                await refreshKeys()
                            }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 14))
                                .foregroundColor(t.pink.opacity(0.7))
                        }.buttonStyle(.plain).help(L10n.t("Remove from agent", "从 agent 移除"))
                    } else {
                        Button {
                            let path = key.privateKeyPath
                            Task {
                                await Task.detached(priority: .userInitiated) {
                                    _ = SSHKeyService.shared.addKeyToAgent(keyPath: path)
                                }.value
                                await refreshKeys()
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "plus.circle").font(.system(size: 10))
                                Text(L10n.t("Add to Agent", "加入 Agent")).font(.system(size: 10, weight: .medium))
                            }
                            .foregroundColor(t.orange)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(t.orange.opacity(0.1)))
                        }.buttonStyle(.plain)
                    }
                }
                if key.hasPublicKey {
                    Button {
                        if keyService.copyPublicKey(key) {
                            copiedKeyID = key.id
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if copiedKeyID == key.id { copiedKeyID = nil } }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: copiedKeyID == key.id ? "checkmark" : "doc.on.doc").font(.system(size: 10))
                            Text(copiedKeyID == key.id ? L10n.t("Copied!", "已复制！") : L10n.t("Copy Pub", "复制公钥")).font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundColor(copiedKeyID == key.id ? t.green : t.accent)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 5).fill(
                            copiedKeyID == key.id ? t.green.opacity(0.12) : t.accent.opacity(0.1)))
                    }.buttonStyle(.plain)
                }
            }
            if !key.fingerprint.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "number").font(.system(size: 9, weight: .medium)).foregroundColor(t.secondary.opacity(0.5))
                    Text(key.fingerprint).font(.system(size: 10, design: .monospaced)).foregroundColor(t.secondary)
                        .textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "folder").font(.system(size: 9, weight: .medium)).foregroundColor(t.secondary.opacity(0.4))
                Text(key.privateKeyPath).font(.system(size: 10, design: .monospaced))
                    .foregroundColor(t.secondary.opacity(0.5)).lineLimit(1).truncationMode(.middle)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 9).fill(t.surface.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(t.secondary.opacity(0.15), lineWidth: 0.5))
    }

    // MARK: - Generate Sheet

    var generateKeySheet: some View {
        VStack(spacing: 0) {
            HStack { Text(L10n.t("Generate SSH Key", "生成 SSH 密钥")).font(.headline); Spacer() }.padding()
            Divider()
            Form {
                TextField(L10n.t("Key Name", "密钥文件名"), text: $newKeyName).help(L10n.t("Filename for the key (e.g., id_ed25519_work)", "密钥文件名（例如：id_ed25519_work）"))
                Picker(L10n.t("Key Type", "密钥类型"), selection: $newKeyType) {
                    Text(L10n.t("Ed25519 (Recommended)", "Ed25519（推荐）")).tag("ed25519")
                    Text(L10n.t("RSA (4096-bit)", "RSA（4096 位）")).tag("rsa")
                    Text("ECDSA").tag("ecdsa")
                }
                TextField(L10n.t("Comment", "备注"), text: $newKeyComment).help(L10n.t("Optional label for the key", "可选备注"))
                SecureField(L10n.t("Passphrase", "密钥密码"), text: $newKeyPassphrase).help(L10n.t("Leave empty for no passphrase", "留空表示无密码"))
            }.formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(L10n.t("Cancel", "取消")) { showingGenerate = false }.keyboardShortcut(.cancelAction)
                Button(L10n.t("Generate", "生成")) { generateKey() }.keyboardShortcut(.defaultAction)
                    .disabled(!isValidKeyName(newKeyName))
            }.padding()
        }.frame(width: 400, height: 320)
    }

    private func generateKey() {
        let name = newKeyName.trimmingCharacters(in: .whitespaces)
        let type = newKeyType
        let comment = newKeyComment
        let passphrase = newKeyPassphrase
        newKeyName = ""; newKeyComment = ""; newKeyPassphrase = ""
        showingGenerate = false

        Task {
            let success = await Task.detached(priority: .userInitiated) {
                SSHKeyService.shared.generateKey(name: name, type: type, comment: comment, passphrase: passphrase)
            }.value
            generationResult = success
                ? (lm.isChinese ? "密钥「\(name)」已成功生成。" : "Key \"\(name)\" generated successfully.")
                : (lm.isChinese ? "生成密钥失败，可能已存在同名密钥。" : "Failed to generate key. A key with this name may already exist.")
            await refreshKeys()
        }
    }

    private func isValidKeyName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return !trimmed.isEmpty
            && !trimmed.hasPrefix(".")
            && !trimmed.contains("/")
            && trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) })
    }

    private func refreshKeys() async {
        let result = await Task.detached(priority: .userInitiated) {
            (SSHKeyService.shared.isAgentRunning(), SSHKeyService.shared.listKeys())
        }.value
        agentRunning = result.0
        keys = result.1
    }
}
