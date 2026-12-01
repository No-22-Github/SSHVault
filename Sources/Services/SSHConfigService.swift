import Foundation
import SwiftUI
import os

private let logger = Logger(subsystem: "com.lzdevs.sshvault", category: "config")

enum HostSortOrder: String, CaseIterable, Identifiable {
    case defaultOrder = "default"
    case lastUsed = "lastUsed"
    case nameAsc = "nameAsc"
    case nameDesc = "nameDesc"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .defaultOrder: return L10n.t("Default Order", "默认顺序")
        case .lastUsed:     return L10n.t("Last Used", "最近使用")
        case .nameAsc:      return L10n.t("Name (A–Z)", "名称 (A–Z)")
        case .nameDesc:     return L10n.t("Name (Z–A)", "名称 (Z–A)")
        }
    }

    var icon: String {
        switch self {
        case .defaultOrder: return "list.bullet"
        case .lastUsed:     return "clock"
        case .nameAsc:      return "textformat.abc"
        case .nameDesc:     return "textformat.abc"
        }
    }
}

/// Manages reading and writing ~/.ssh/config
final class SSHConfigService: ObservableObject {
    static let shared = SSHConfigService()

    @Published var hosts: [SSHHost] = []
    @Published var groups: [HostGroup] = []
    @Published var lastUsedDates: [String: Date] = [:]

    private let configURL: URL
    private let lastUsedURL: URL
    private let fm = FileManager.default
    private var configPreamble: String = ""

    init() {
        let sshDir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".ssh", isDirectory: true)
        self.configURL = sshDir.appendingPathComponent("config")
        self.lastUsedURL = HostGroup.supportDir.appendingPathComponent("host_last_used.json")

        // Ensure ~/.ssh/ exists
        if !fm.fileExists(atPath: sshDir.path) {
            try? fm.createDirectory(at: sshDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }

        load()
        groups = HostGroup.loadAll()
        lastUsedDates = Self.loadLastUsedDates(from: lastUsedURL)
        ensureDefaultHiddenGroup()
    }

    private func ensureDefaultHiddenGroup() {
        let key = "didCreateDefaultHiddenGroup"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        if !groups.contains(where: { $0.isHiddenGroup }) {
            let hidden = HostGroup(
                name: L10n.t("Hidden", "隐藏"),
                hostIDs: [],
                isCollapsed: true,
                isHiddenGroup: true
            )
            groups.append(hidden)
            saveGroups()
        }
        UserDefaults.standard.set(true, forKey: key)
    }

    // MARK: - Load

    func load() {
        guard fm.fileExists(atPath: configURL.path),
              let content = try? String(contentsOf: configURL, encoding: .utf8) else {
            configPreamble = ""
            hosts = []
            return
        }
        let parsed = SSHConfig.parseWithPreamble(content: content)
        configPreamble = parsed.preamble
        hosts = parsed.hosts
    }

    // MARK: - Save

    func save() {
        createBackup()

        let content = SSHConfig.serialize(hosts: hosts, preamble: configPreamble)
        let sshDir = configURL.deletingLastPathComponent()

        // Atomic write: write to temp, then swap atomically
        let tempURL = sshDir.appendingPathComponent("config.tmp")
        do {
            try content.write(to: tempURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tempURL.path)
            if fm.fileExists(atPath: configURL.path) {
                _ = try fm.replaceItemAt(configURL, withItemAt: tempURL)
            } else {
                try fm.moveItem(at: tempURL, to: configURL)
            }
        } catch {
            logger.error("Failed to save SSH config: \(error.localizedDescription, privacy: .private)")
            // Clean up temp file if it still exists
            try? fm.removeItem(at: tempURL)
        }
    }

    private func createBackup() {
        let backupURL = configURL.deletingLastPathComponent().appendingPathComponent("config.bak")
        if fm.fileExists(atPath: configURL.path) {
            try? fm.removeItem(at: backupURL)
            try? fm.copyItem(at: configURL, to: backupURL)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backupURL.path)
        }
    }

    // MARK: - CRUD

    func addHost(_ host: SSHHost) {
        hosts.append(SSHConfig.sanitizeHost(host))
        save()
    }

    func addHosts(_ newHosts: [SSHHost]) {
        guard !newHosts.isEmpty else { return }
        hosts.append(contentsOf: newHosts.map { SSHConfig.sanitizeHost($0) })
        save()
    }

    func updateHost(_ host: SSHHost) {
        if let index = hosts.firstIndex(where: { $0.id == host.id }) {
            let oldAlias = hosts[index].host
            let sanitized = SSHConfig.sanitizeHost(host)
            hosts[index] = sanitized
            if oldAlias != sanitized.host {
                var groupsChanged = false
                for i in groups.indices {
                    if let pos = groups[i].hostIDs.firstIndex(of: oldAlias) {
                        groups[i].hostIDs[pos] = sanitized.host
                        groupsChanged = true
                    }
                }
                if groupsChanged {
                    saveGroups()
                }
                if let lastUsed = lastUsedDates.removeValue(forKey: oldAlias) {
                    lastUsedDates[sanitized.host] = lastUsed
                    saveLastUsedDates()
                }
            }
            save()
        }
    }

    func deleteHost(_ host: SSHHost) {
        hosts.removeAll { $0.id == host.id }
        // Remove from groups too
        for i in groups.indices {
            groups[i].hostIDs.removeAll { $0 == host.host }
        }
        if lastUsedDates.removeValue(forKey: host.host) != nil {
            saveLastUsedDates()
        }
        save()
        saveGroups()
    }

    // MARK: - Usage Tracking & Sorting

    func recordHostUsed(_ host: SSHHost) {
        guard !host.host.isEmpty else { return }
        lastUsedDates[host.host] = Date()
        saveLastUsedDates()
    }

    func sortHosts(_ list: [SSHHost], by order: HostSortOrder) -> [SSHHost] {
        switch order {
        case .defaultOrder:
            return list
        case .lastUsed:
            let indexed = Array(list.enumerated())
            return indexed.sorted { lhs, rhs in
                let lDate = lastUsedDates[lhs.element.host]
                let rDate = lastUsedDates[rhs.element.host]
                switch (lDate, rDate) {
                case let (l?, r?):
                    if l != r { return l > r }
                    return lhs.offset < rhs.offset
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    return lhs.offset < rhs.offset
                }
            }.map(\.element)
        case .nameAsc:
            return list.sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            }
        case .nameDesc:
            return list.sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedDescending
            }
        }
    }

    private static func loadLastUsedDates(from url: URL) -> [String: Date] {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: Date].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private func saveLastUsedDates() {
        guard let data = try? JSONEncoder().encode(lastUsedDates) else { return }
        do {
            try data.write(to: lastUsedURL, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: lastUsedURL.path)
        } catch {
            logger.error("Failed to save last-used dates: \(error.localizedDescription, privacy: .private)")
        }
    }

    // MARK: - Groups

    func addGroup(_ group: HostGroup) {
        groups.append(group)
        saveGroups()
    }

    func renameGroup(_ group: HostGroup, to name: String) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[idx].name = name
        saveGroups()
    }

    func deleteGroup(_ group: HostGroup) {
        groups.removeAll { $0.id == group.id }
        saveGroups()
    }

    func moveGroupUp(_ group: HostGroup) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }), idx > 0 else { return }
        groups.swapAt(idx, idx - 1)
        saveGroups()
    }

    func moveGroupDown(_ group: HostGroup) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }), idx < groups.count - 1 else { return }
        groups.swapAt(idx, idx + 1)
        saveGroups()
    }

    func toggleGroupCollapsed(_ group: HostGroup) {
        guard let idx = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[idx].isCollapsed.toggle()
        saveGroups()
    }

    func saveGroups() {
        HostGroup.saveAll(groups)
    }

    // MARK: - Import/Export

    func exportConfig(hosts hostsToExport: [SSHHost]? = nil) -> String {
        let toExport = hostsToExport ?? hosts
        return SSHConfig.serialize(hosts: toExport)
    }

    func importConfig(from content: String, replace: Bool = false) {
        var imported = SSHConfig.parse(content: content)
        // Sanitize imported hosts
        for i in imported.indices {
            imported[i] = SSHConfig.sanitizeHost(imported[i])
        }
        if replace {
            hosts = imported
        } else {
            // Merge: add new hosts, skip duplicates by alias
            let existingAliases = Set(hosts.map { $0.host })
            for host in imported {
                if !existingAliases.contains(host.host) {
                    hosts.append(host)
                }
            }
        }
        save()
    }
}
