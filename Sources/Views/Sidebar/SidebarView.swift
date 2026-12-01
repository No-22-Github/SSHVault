import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var configService: SSHConfigService
    @ObservedObject private var tm = ThemeManager.shared
    @ObservedObject private var lm = LanguageManager.shared
    @Binding var searchText: String
    @Binding var showingAddHost: Bool
    @Binding var addHostGroupID: UUID?
    var onEdit: ((SSHHost) -> Void)?
    var onConnect: ((SSHHost) -> Void)?

    @State private var showingAddGroup = false
    @State private var newGroupName = ""
    @State private var hostToDelete: SSHHost?
    @State private var showDeleteConfirm = false
    @State private var groupToRename: HostGroup?
    @State private var renameGroupName = ""
    @State private var groupToDelete: HostGroup?
    @State private var showDeleteGroupConfirm = false
    @State private var targetedGroupID: UUID?
    @State private var isTargetingUngrouped = false
    @AppStorage("ungroupedSectionCollapsed") private var ungroupedCollapsed = false
    @AppStorage("hostSortOrder") private var sortOrderRaw: String = HostSortOrder.defaultOrder.rawValue
    @FocusState private var isSearchFocused: Bool

    private var t: AppTheme { tm.current }
    private var sortOrder: HostSortOrder { HostSortOrder(rawValue: sortOrderRaw) ?? .defaultOrder }

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var filteredHosts: [SSHHost] {
        let matched: [SSHHost]
        if searchText.isEmpty {
            matched = configService.hosts
        } else {
            let query = searchText.lowercased()
            matched = configService.hosts.filter {
                $0.host.lowercased().contains(query) ||
                $0.label.lowercased().contains(query) ||
                $0.hostName.lowercased().contains(query) ||
                $0.user.lowercased().contains(query) ||
                $0.comment.lowercased().contains(query)
            }
        }
        return configService.sortHosts(matched, by: sortOrder)
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 6)

            Rectangle().fill(t.secondary.opacity(0.2)).frame(height: 0.5).padding(.top, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if filteredHosts.isEmpty && !searchText.isEmpty {
                        emptySearchState
                    } else {
                        let normalGroups = configService.groups.filter { !$0.isHiddenGroup }
                        let hiddenGroups = configService.groups.filter { $0.isHiddenGroup }
                        if !normalGroups.isEmpty { groupListView(normalGroups) }
                        ungroupedSection
                        if !hiddenGroups.isEmpty { groupListView(hiddenGroups) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 16)
            }

            Rectangle().fill(t.secondary.opacity(0.2)).frame(height: 0.5)
            HStack {
                Button { showingAddGroup = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.badge.plus").font(.system(size: 12))
                        Text(L10n.t("New Group", "新建分组")).font(.system(size: 11))
                    }
                    .foregroundColor(t.secondary)
                }
                .buttonStyle(.plain)
                Spacer()
                Text(lm.isChinese ? "\(configService.hosts.count) 台主机" : "\(configService.hosts.count) host\(configService.hosts.count == 1 ? "" : "s")")
                    .font(.system(size: 10.5))
                    .foregroundColor(t.secondary.opacity(0.7))
                Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(t.secondary.opacity(0.4))
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
        }
        .background(t.background)
        .alert(L10n.t("New Group", "新建分组"), isPresented: $showingAddGroup) {
            TextField(L10n.t("Group name", "分组名称"), text: $newGroupName)
            Button(L10n.t("Cancel", "取消"), role: .cancel) { newGroupName = "" }
            Button(L10n.t("Create", "创建")) {
                if !newGroupName.isEmpty {
                    configService.addGroup(HostGroup(name: newGroupName))
                    newGroupName = ""
                }
            }
        }
        .alert(L10n.t("Rename Group", "重命名分组"), isPresented: .init(
            get: { groupToRename != nil },
            set: { if !$0 { groupToRename = nil } }
        )) {
            TextField(L10n.t("Group name", "分组名称"), text: $renameGroupName)
            Button(L10n.t("Cancel", "取消"), role: .cancel) { groupToRename = nil }
            Button(L10n.t("Rename", "重命名")) {
                if let group = groupToRename, !renameGroupName.isEmpty {
                    configService.renameGroup(group, to: renameGroupName)
                }
                groupToRename = nil
            }
        }
        .alert(L10n.t("Delete Group?", "删除分组？"), isPresented: $showDeleteGroupConfirm) {
            Button(L10n.t("Cancel", "取消"), role: .cancel) {}
            Button(L10n.t("Delete", "删除"), role: .destructive) {
                if let group = groupToDelete { configService.deleteGroup(group) }
            }
        } message: {
            if let group = groupToDelete {
                Text(lm.isChinese
                     ? "确定要删除分组「\(group.name)」吗？其中的主机将变为未分组。"
                     : "Are you sure you want to delete \"\(group.name)\"? Hosts in this group will become ungrouped.")
            }
        }
        .alert(L10n.t("Delete Host?", "删除主机？"), isPresented: $showDeleteConfirm) {
            Button(L10n.t("Cancel", "取消"), role: .cancel) {}
            Button(L10n.t("Delete", "删除"), role: .destructive) {
                if let host = hostToDelete { configService.deleteHost(host) }
            }
        } message: {
            if let host = hostToDelete {
                Text(lm.isChinese
                     ? "确定要删除主机「\(host.displayName)」吗？这会同步更新你的 SSH 配置文件。"
                     : "Are you sure you want to delete \"\(host.displayName)\"? This will update your SSH config file.")
            }
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        AdaptiveGlassContainer(spacing: 8) {
            HStack(spacing: 8) {
                Button { showingAddHost = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(t.accent)
                        .frame(width: 30, height: 30)
                        .glassCircleControl(
                            tint: t.accent.opacity(0.18),
                            fallbackFill: t.accent.opacity(0.15)
                        )
                }
                .buttonStyle(.plain)
                .help(L10n.t("Add Host", "添加主机"))

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(t.secondary)
                        .font(.system(size: 12, weight: .medium))
                    TextField(L10n.t("Search hosts... (⌘F)", "搜索主机... (⌘F)"), text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundColor(t.foreground)
                        .focused($isSearchFocused)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(t.secondary).font(.system(size: 11))
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .glassCapsuleControl(
                    fallbackFill: t.surface.opacity(0.5),
                    fallbackStroke: t.secondary.opacity(0.2)
                )

                sortMenuButton
            }
        }
        .background(
            Button("") { isSearchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
        )
    }

    private var sortMenuButton: some View {
        let isCustomSort = sortOrder != .defaultOrder
        return Menu {
            ForEach(HostSortOrder.allCases) { order in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        sortOrderRaw = order.rawValue
                    }
                } label: {
                    if sortOrder == order {
                        Label(order.title, systemImage: "checkmark")
                    } else {
                        Text(order.title)
                    }
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(isCustomSort ? t.accent : t.secondary)
                .frame(width: 30, height: 30)
                .glassCircleControl(
                    tint: isCustomSort ? t.accent.opacity(0.18) : nil,
                    fallbackFill: isCustomSort ? t.accent.opacity(0.15) : t.surface.opacity(0.5),
                    fallbackStroke: isCustomSort ? t.accent.opacity(0.45) : t.secondary.opacity(0.2)
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(lm.isChinese ? "排序方式：\(sortOrder.title)" : "Sort: \(sortOrder.title)")
    }

    private var emptySearchState: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 40)
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .light)).foregroundColor(t.secondary.opacity(0.5))
            Text(lm.isChinese ? "未找到「\(searchText)」相关主机" : "No results for \"\(searchText)\"")
                .font(.system(size: 13, weight: .medium)).foregroundColor(t.secondary)
            Spacer(minLength: 40)
        }.frame(maxWidth: .infinity)
    }

    // MARK: - Sections

    @ViewBuilder
    private func groupListView(_ groups: [HostGroup]) -> some View {
        ForEach(groups) { group in
            let groupHosts = filteredHosts.filter { group.hostIDs.contains($0.host) }
            let isExpanded = !group.isCollapsed || !searchText.isEmpty
            let isTargeted = targetedGroupID == group.id
            if !groupHosts.isEmpty || searchText.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader(
                        group.name,
                        count: groupHosts.count,
                        isCollapsed: !isExpanded,
                        isHiddenGroup: group.isHiddenGroup,
                        isTargeted: isTargeted,
                        group: group,
                        onToggle: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                configService.toggleGroupCollapsed(group)
                            }
                        }
                    )
                    .contentShape(Rectangle())
                    .contextMenu {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                configService.toggleGroupCollapsed(group)
                            }
                        } label: {
                            Label(
                                group.isCollapsed ? L10n.t("Expand", "展开") : L10n.t("Collapse", "折叠"),
                                systemImage: group.isCollapsed ? "chevron.down" : "chevron.right"
                            )
                        }
                        Divider()
                        Button { renameGroupName = group.name; groupToRename = group } label: {
                            Label(L10n.t("Rename", "重命名"), systemImage: "pencil")
                        }
                        Divider()
                        Button { configService.moveGroupUp(group) } label: {
                            Label(L10n.t("Move Up", "上移"), systemImage: "arrow.up")
                        }
                        .disabled(configService.groups.first?.id == group.id)
                        Button { configService.moveGroupDown(group) } label: {
                            Label(L10n.t("Move Down", "下移"), systemImage: "arrow.down")
                        }
                        .disabled(configService.groups.last?.id == group.id)
                        Divider()
                        Button(role: .destructive) {
                            groupToDelete = group; showDeleteGroupConfirm = true
                        } label: {
                            Label(L10n.t("Delete Group", "删除分组"), systemImage: "trash")
                        }
                    }

                    if isExpanded {
                        if groupHosts.isEmpty {
                            Text(group.isHiddenGroup
                                 ? L10n.t("Drag hosts here to hide them", "将主机卡片拖到这里即可隐藏")
                                 : L10n.t("Drag hosts here", "将主机卡片拖到这里"))
                                .font(.system(size: 11))
                                .foregroundColor(t.secondary.opacity(0.55))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(
                                            isTargeted ? t.accent.opacity(0.7) : t.secondary.opacity(0.2),
                                            style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                                        )
                                )
                        } else {
                            LazyVGrid(columns: columns, spacing: 8) {
                                ForEach(groupHosts) { host in hostTile(host) }
                            }
                        }
                    }
                }
                .padding(isExpanded ? 4 : 0)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isTargeted ? t.accent.opacity(0.10) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(isTargeted ? t.accent.opacity(0.65) : Color.clear, lineWidth: 1.5)
                )
                .contentShape(Rectangle())
                .dropDestination(for: String.self) { aliases, _ in
                    targetedGroupID = nil
                    return dropHosts(aliases, into: group)
                } isTargeted: { targeting in
                    withAnimation(.easeInOut(duration: 0.12)) {
                        targetedGroupID = targeting ? group.id : (targetedGroupID == group.id ? nil : targetedGroupID)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var ungroupedSection: some View {
        let hosts = ungroupedHosts
        let isExpanded = !ungroupedCollapsed || !searchText.isEmpty
        if !hosts.isEmpty || configService.groups.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if !configService.groups.isEmpty || !hosts.isEmpty {
                    sectionHeader(
                        configService.groups.isEmpty ? L10n.t("Hosts", "主机") : L10n.t("Ungrouped", "未分组"),
                        count: hosts.count,
                        isCollapsed: !isExpanded,
                        isTargeted: isTargetingUngrouped,
                        onToggle: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                ungroupedCollapsed.toggle()
                            }
                        }
                    )
                }
                if isExpanded {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(hosts) { host in hostTile(host) }
                    }
                }
            }
            .padding(isExpanded ? 4 : 0)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isTargetingUngrouped ? t.accent.opacity(0.10) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isTargetingUngrouped ? t.accent.opacity(0.65) : Color.clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
            .dropDestination(for: String.self) { aliases, _ in
                isTargetingUngrouped = false
                for alias in aliases {
                    guard let h = configService.hosts.first(where: { $0.host == alias }) else { continue }
                    removeHostFromGroups(h)
                }
                return !aliases.isEmpty
            } isTargeted: { targeting in
                withAnimation(.easeInOut(duration: 0.12)) {
                    isTargetingUngrouped = targeting
                }
            }
        }
    }

    private func sectionHeader(
        _ title: String,
        count: Int,
        isCollapsed: Bool,
        isHiddenGroup: Bool = false,
        isTargeted: Bool = false,
        group: HostGroup? = nil,
        onToggle: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(isTargeted ? t.accent : t.secondary.opacity(0.8))
                .frame(width: 10)
            if isHiddenGroup {
                Image(systemName: "eye.slash")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(isTargeted ? t.accent : t.secondary.opacity(0.8))
            }
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(isTargeted ? t.accent : t.secondary)
                .tracking(0.6)
            Text("\(count)")
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundColor(isTargeted ? t.accent : t.secondary.opacity(0.65))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Capsule().fill(t.secondary.opacity(0.12)))

            if isCollapsed {
                Spacer()
                if isTargeted {
                    Text(L10n.t("Drop to move here", "松手移入"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(t.accent)
                }
            } else {
                Rectangle()
                    .fill(isTargeted ? t.accent.opacity(0.45) : t.secondary.opacity(0.2))
                    .frame(height: 0.5)
            }

            if let group {
                Button {
                    addHostGroupID = group.id
                    showingAddHost = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(t.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help(lm.isChinese ? "添加主机到 \(group.name)" : "Add host to \(group.name)")
            }
        }
        .padding(.horizontal, isCollapsed ? 10 : 2)
        .frame(maxWidth: .infinity, minHeight: isCollapsed ? 34 : 24)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isCollapsed ? t.surface.opacity(isTargeted ? 0.5 : 0.35) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(
                    isCollapsed ? (isTargeted ? Color.clear : t.secondary.opacity(0.18)) : Color.clear,
                    lineWidth: 0.5
                )
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }

    // MARK: - Host Tile

    private func hostTile(_ host: SSHHost) -> some View {
        HostRowView(host: host, onEdit: { onEdit?(host) }, onConnect: { onConnect?(host) })
            .onDrag {
                NSItemProvider(object: host.host as NSString)
            } preview: {
                dragPreview(for: host)
            }
            .contextMenu {
                Button { onConnect?(host) } label: { Label(L10n.t("Connect", "连接"), systemImage: "terminal") }
                if !host.isWildcard {
                    Button {
                        configService.recordHostUsed(host)
                        TerminalService.openSFTP(to: host)
                    } label: {
                        Label("SFTP", systemImage: "folder.badge.gearshape")
                    }
                }
                Button { onEdit?(host) } label: { Label(L10n.t("Edit", "编辑"), systemImage: "pencil") }
                if !host.identityFile.isEmpty && !host.isWildcard {
                    Button { TerminalService.copyKeyToHost(host, keyPath: host.identityFile) } label: {
                        Label(L10n.t("Copy Public Key to Server", "部署公钥到服务器"), systemImage: "paperplane.fill")
                    }
                }
                Divider()
                if !configService.groups.isEmpty {
                    Menu(L10n.t("Move to Group", "移动到分组")) {
                        ForEach(configService.groups) { g in Button(g.name) { moveHost(host, to: g) } }
                        Divider()
                        Button(L10n.t("Remove from Group", "移出分组")) { removeHostFromGroups(host) }
                    }
                }
                Divider()
                Button(role: .destructive) { hostToDelete = host; showDeleteConfirm = true } label: {
                    Label(L10n.t("Delete", "删除"), systemImage: "trash")
                }
            }
    }

    private func dragPreview(for host: SSHHost) -> some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(host.isWildcard ? t.orange.opacity(0.18) : t.accent.opacity(0.18))
                    .frame(width: 24, height: 24)
                Image(systemName: host.isWildcard ? "asterisk" : (host.icon.isEmpty ? "server.rack" : host.icon))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(host.isWildcard ? t.orange : t.accent)
            }
            Text(host.displayName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(t.foreground)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(t.background)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(t.accent.opacity(0.55), lineWidth: 1)
        )
    }

    // MARK: - Helpers

    private var ungroupedHosts: [SSHHost] {
        if configService.groups.isEmpty { return filteredHosts }
        let allGrouped = Set(configService.groups.flatMap { $0.hostIDs })
        return filteredHosts.filter { !allGrouped.contains($0.host) }
    }

    func moveHost(_ host: SSHHost, to group: HostGroup) {
        for i in configService.groups.indices { configService.groups[i].hostIDs.removeAll { $0 == host.host } }
        if let idx = configService.groups.firstIndex(where: { $0.id == group.id }) {
            configService.groups[idx].hostIDs.append(host.host)
        }
        configService.saveGroups()
    }

    func dropHosts(_ aliases: [String], into group: HostGroup) -> Bool {
        for a in aliases { if let h = configService.hosts.first(where: { $0.host == a }) { moveHost(h, to: group) } }
        return !aliases.isEmpty
    }

    func removeHostFromGroups(_ host: SSHHost) {
        for i in configService.groups.indices { configService.groups[i].hostIDs.removeAll { $0 == host.host } }
        configService.saveGroups()
    }
}
