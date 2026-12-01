import SwiftUI
import UniformTypeIdentifiers

enum NavSection: Hashable {
    case hosts, keys, settings
}

struct ContentView: View {
    @EnvironmentObject var configService: SSHConfigService
    @ObservedObject private var tm = ThemeManager.shared
    @ObservedObject private var lm = LanguageManager.shared
    @State private var selectedNav: NavSection = .hosts
    @State private var editingHost: SSHHost?
    @State private var showingAddHost = false
    @State private var searchText = ""
    @State private var addHostGroupID: UUID?
    @State private var showingImport = false
    @State private var importGroupID: UUID?
    @State private var showingExport = false
    @State private var showingTermiusImport = false
    @State private var showingAbout = false
    @State private var exportDocument: SSHConfigDocument?
    @Namespace private var railNamespace

    private var t: AppTheme { tm.current }
    private var showRightPanel: Bool { editingHost != nil || showingAddHost }

    var body: some View {
        VStack(spacing: 0) {
            // Custom seamless titlebar strip matching active theme background
            ZStack {
                Text("SSHVault")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(t.foreground.opacity(0.8))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 28)
            .background(t.background)

            HStack(spacing: 0) {
                iconRail
                Rectangle().fill(t.secondary.opacity(0.15)).frame(width: 0.5)
                centerPanel.frame(minWidth: 280).layoutPriority(1)
                if showRightPanel {
                    Rectangle().fill(t.secondary.opacity(0.15)).frame(width: 0.5)
                    rightPanel.frame(width: 380)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .background(t.background.ignoresSafeArea())
        .adaptiveWindowBackground(t.background)
        .background(WindowTitlebarStyler(color: t.background))
        .preferredColorScheme(t.isDark ? .dark : .light)
        .animation(.easeInOut(duration: 0.2), value: showRightPanel)
        .animation(.easeInOut(duration: 0.2), value: editingHost?.id)
        .onChange(of: configService.hosts) { updatedHosts in
            if let editing = editingHost, !updatedHosts.contains(where: { $0.id == editing.id }) {
                editingHost = nil
            }
        }
        .sheet(isPresented: $showingTermiusImport) { TermiusImportView() }
        .sheet(isPresented: $showingAbout) { AboutView() }
        .fileImporter(isPresented: $showingImport, allowedContentTypes: [.plainText, .data], allowsMultipleSelection: false) { handleImport($0) }
        .fileExporter(isPresented: $showingExport, document: exportDocument ?? SSHConfigDocument(content: ""), contentType: .plainText, defaultFilename: "ssh_config") { _ in exportDocument = nil }
    }

    // MARK: - Icon Rail

    private var iconRail: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 12)
            AdaptiveGlassContainer(spacing: 4) {
                VStack(spacing: 4) {
                    railButton(.hosts, icon: "server.rack", label: L10n.t("Hosts", "主机"))
                    railButton(.keys, icon: "key.fill", label: L10n.t("Keys", "密钥"))
                    railButton(.settings, icon: "gearshape", label: L10n.t("Settings", "设置"))
                }
            }
            Spacer()
            VStack(spacing: 6) {
                Rectangle().fill(t.secondary.opacity(0.15)).frame(width: 24, height: 0.5)
                Menu {
                    if configService.groups.isEmpty {
                        Button { importGroupID = nil; showingImport = true } label: { Label(L10n.t("Import Config...", "导入配置..."), systemImage: "square.and.arrow.down") }
                    } else {
                        Menu {
                            Button { importGroupID = nil; showingImport = true } label: { Text(L10n.t("No Group", "不分组")) }
                            Divider()
                            ForEach(configService.groups) { group in
                                Button { importGroupID = group.id; showingImport = true } label: { Text(group.name) }
                            }
                        } label: { Label(L10n.t("Import Config...", "导入配置..."), systemImage: "square.and.arrow.down") }
                    }
                    Button { showingTermiusImport = true } label: { Label(L10n.t("Import from Termius...", "从 Termius 导入..."), systemImage: "link") }
                    Button { exportDocument = SSHConfigDocument(content: configService.exportConfig()); showingExport = true } label: { Label(L10n.t("Export Config...", "导出配置..."), systemImage: "square.and.arrow.up") }
                    Divider()
                    Button { configService.load() } label: { Label(L10n.t("Reload Config", "重新加载配置"), systemImage: "arrow.clockwise") }
                    Divider()
                    Button { showingAbout = true } label: { Label(L10n.t("About SSHVault", "关于 SSHVault"), systemImage: "info.circle") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17))
                        .foregroundColor(t.secondary)
                        .frame(width: 50, height: 34)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton).frame(width: 50)
                .help(L10n.t("Import, export & more", "导入、导出及更多"))
            }
            Spacer().frame(height: 10)
        }
        .frame(width: 58)
        .background(t.sidebar, ignoresSafeAreaEdges: [])
    }

    private func railButton(_ section: NavSection, icon: String, label: String) -> some View {
        let isActive = selectedNav == section
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.76)) {
                selectedNav = section
            }
        } label: {
            railButtonContent(icon: icon, label: label, isActive: isActive)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func railButtonContent(icon: String, label: String, isActive: Bool) -> some View {
        let base = VStack(spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: isActive ? .semibold : .regular))
                .frame(width: 28, height: 21)
            Text(label)
                .font(.system(size: 9.5, weight: isActive ? .semibold : .regular))
        }
        .foregroundColor(isActive ? t.accent : t.secondary)
        .frame(width: 48, height: 42)
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

        if #available(macOS 26.0, *) {
            if isActive {
                base
                    .glassEffect(
                        .regular.tint(t.accent.opacity(0.22)).interactive(),
                        in: .rect(cornerRadius: 11)
                    )
                    .glassEffectID("railSelection", in: railNamespace)
            } else {
                base
            }
        } else {
            base
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isActive ? t.accent.opacity(0.15) : Color.clear)
                )
        }
    }

    // MARK: - Center / Right

    @ViewBuilder
    private var centerPanel: some View {
        switch selectedNav {
        case .hosts:
            SidebarView(searchText: $searchText, showingAddHost: $showingAddHost, addHostGroupID: $addHostGroupID,
                         onEdit: { showingAddHost = false; editingHost = $0 },
                         onConnect: { host in
                             configService.recordHostUsed(host)
                             TerminalService.connect(to: host)
                         })
        case .keys: KeyManagementView(isInline: true)
        case .settings: SettingsView(isInline: true)
        }
    }

    @ViewBuilder
    private var rightPanel: some View {
        Group {
            if showingAddHost {
                HostFormView(mode: .add, groups: configService.groups, initialGroupID: addHostGroupID) { host, groupID in
                    configService.addHost(host)
                    assignHost(host, toGroup: groupID)
                    addHostGroupID = nil
                    showingAddHost = false
                } onCancel: {
                    addHostGroupID = nil
                    showingAddHost = false
                }
                .id(addHostGroupID)
            } else if let host = editingHost {
                let currentGroupID = configService.groups.first { $0.hostIDs.contains(host.host) }?.id
                HostFormView(mode: .edit(host), groups: configService.groups, initialGroupID: currentGroupID) { updatedHost, groupID in
                    configService.updateHost(updatedHost)
                    assignHost(updatedHost, toGroup: groupID)
                    editingHost = nil
                } onCancel: {
                    editingHost = nil
                }
                .id(host.id)
            }
        }
        .background(t.background)
    }

    private func assignHost(_ host: SSHHost, toGroup groupID: UUID?) {
        // Remove from all groups first
        for i in configService.groups.indices {
            configService.groups[i].hostIDs.removeAll { $0 == host.host }
        }
        // Add to selected group if any
        if let groupID, let idx = configService.groups.firstIndex(where: { $0.id == groupID }) {
            configService.groups[idx].hostIDs.append(host.host)
        }
        configService.saveGroups()
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }
        if let content = try? String(contentsOf: url, encoding: .utf8) {
            let existingAliases = Set(configService.hosts.map { $0.host })
            configService.importConfig(from: content, replace: false)
            // Assign newly imported hosts to selected group
            if let groupID = importGroupID,
               let idx = configService.groups.firstIndex(where: { $0.id == groupID }) {
                for host in configService.hosts where !existingAliases.contains(host.host) {
                    if !configService.groups[idx].hostIDs.contains(host.host) {
                        configService.groups[idx].hostIDs.append(host.host)
                    }
                }
                configService.saveGroups()
            }
            importGroupID = nil
        }
    }
}

// MARK: - Window Titlebar Styler

private struct WindowTitlebarStyler: NSViewRepresentable {
    let color: Color

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            apply(to: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            apply(to: nsView.window)
        }
    }

    private func apply(to window: NSWindow?) {
        guard let window else { return }
        MenuBarManager.shared.registerMainWindow(window)
        if !window.styleMask.contains(.fullSizeContentView) {
            window.styleMask.insert(.fullSizeContentView)
        }
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = NSColor(color)
    }
}

// MARK: - File Document

struct SSHConfigDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var content: String
    init(content: String) { self.content = content }
    init(configuration: ReadConfiguration) throws {
        content = configuration.file.regularFileContents.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: content.data(using: .utf8) ?? Data())
    }
}
