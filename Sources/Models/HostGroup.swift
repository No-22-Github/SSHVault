import Foundation
import os

private let logger = Logger(subsystem: "com.lzdevs.sshvault", category: "groups")

struct HostGroup: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var hostIDs: [String] // host aliases belonging to this group
    var isCollapsed: Bool
    var isHiddenGroup: Bool

    init(
        id: UUID = UUID(),
        name: String = "",
        hostIDs: [String] = [],
        isCollapsed: Bool = false,
        isHiddenGroup: Bool = false
    ) {
        self.id = id
        self.name = name
        self.hostIDs = hostIDs
        self.isCollapsed = isCollapsed
        self.isHiddenGroup = isHiddenGroup
    }

    enum CodingKeys: String, CodingKey {
        case id, name, hostIDs, isCollapsed, isHiddenGroup
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        hostIDs = try container.decode([String].self, forKey: .hostIDs)
        isCollapsed = try container.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
        isHiddenGroup = try container.decodeIfPresent(Bool.self, forKey: .isHiddenGroup) ?? false
    }

    static let supportDir: URL = {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            fatalError("Application Support directory unavailable")
        }
        let url = base.appendingPathComponent("SSHVault", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        return url
    }()

    static let storageURL = supportDir.appendingPathComponent("groups.json")

    static func loadAll() -> [HostGroup] {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let groups = try? JSONDecoder().decode([HostGroup].self, from: data) else {
            return []
        }
        return groups
    }

    static func saveAll(_ groups: [HostGroup]) {
        guard let data = try? JSONEncoder().encode(groups) else { return }
        do {
            try data.write(to: storageURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: storageURL.path)
        } catch {
            logger.error("Failed to save groups: \(error.localizedDescription, privacy: .private)")
        }
    }
}
