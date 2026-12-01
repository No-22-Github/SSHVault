import Foundation

/// Parses and writes SSH config files
struct SSHConfig {
    /// Parse an SSH config file into host entries, preserving any top-level preamble
    /// (such as `Include` directives or global options before the first `Host` block).
    static func parseWithPreamble(content: String) -> (preamble: String, hosts: [SSHHost]) {
        var hosts: [SSHHost] = []
        var preambleLines: [String] = []
        var currentHost: SSHHost?
        var pendingComment = ""
        var seenFirstHost = false

        let lines = content.components(separatedBy: .newlines)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Skip empty lines
            if trimmed.isEmpty {
                if !seenFirstHost {
                    if !pendingComment.isEmpty {
                        preambleLines.append(contentsOf: pendingComment.components(separatedBy: "\n"))
                        pendingComment = ""
                    }
                    if !preambleLines.isEmpty {
                        preambleLines.append("")
                    }
                } else if currentHost == nil {
                    pendingComment = ""
                }
                continue
            }

            // Collect comments before a Host block
            if trimmed.hasPrefix("#") {
                if !pendingComment.isEmpty {
                    pendingComment += "\n"
                }
                pendingComment += trimmed
                continue
            }

            // Parse key-value
            let parts = splitDirective(trimmed)
            guard let key = parts.key else { continue }

            if key.lowercased() == "host" {
                seenFirstHost = true
                // Save previous host
                if let host = currentHost {
                    hosts.append(host)
                }
                currentHost = SSHHost(host: sanitizeAlias(parts.value))
                // Extract SSHVault metadata tags from comments
                let commentLines = pendingComment.components(separatedBy: "\n")
                var userComments: [String] = []
                for commentLine in commentLines {
                    if commentLine.hasPrefix("# @label ") {
                        currentHost?.label = String(commentLine.dropFirst("# @label ".count))
                    } else if commentLine.hasPrefix("# @icon ") {
                        currentHost?.icon = String(commentLine.dropFirst("# @icon ".count))
                    } else if commentLine.hasPrefix("# @sftppath ") {
                        currentHost?.sftpPath = String(commentLine.dropFirst("# @sftppath ".count))
                    } else if commentLine.hasPrefix("# @sshinitpath ") {
                        currentHost?.sshInitPath = String(commentLine.dropFirst("# @sshinitpath ".count)) != "no"
                    } else if !commentLine.isEmpty {
                        userComments.append(commentLine)
                    }
                }
                currentHost?.comment = userComments.joined(separator: "\n")
                pendingComment = ""
            } else if var host = currentHost {
                applyDirective(key: key, value: parts.value, to: &host)
                currentHost = host
            } else {
                // Top-level directive before the first Host block (e.g., Include, AddKeysToAgent)
                if !pendingComment.isEmpty {
                    preambleLines.append(contentsOf: pendingComment.components(separatedBy: "\n"))
                    pendingComment = ""
                }
                preambleLines.append(line)
            }
        }

        // Don't forget the last host
        if let host = currentHost {
            hosts.append(host)
        } else if !pendingComment.isEmpty {
            preambleLines.append(contentsOf: pendingComment.components(separatedBy: "\n"))
        }

        // Trim trailing empty lines from preamble
        while preambleLines.last == "" {
            preambleLines.removeLast()
        }

        return (preambleLines.joined(separator: "\n"), hosts)
    }

    /// Parse an SSH config file into host entries
    static func parse(content: String) -> [SSHHost] {
        parseWithPreamble(content: content).hosts
    }

    /// Parse a directive line into key and value.
    /// OpenSSH supports "Key Value", "Key\tValue", "Key=Value", and "Key = Value",
    /// while values themselves may contain "=" (e.g., ProxyCommand, SetEnv).
    private static func splitDirective(_ line: String) -> (key: String?, value: String) {
        let stripped = line.trimmingCharacters(in: .whitespaces)
        guard !stripped.isEmpty else { return (nil, "") }

        // Extract the keyword up to the first whitespace or '='
        var idx = stripped.startIndex
        while idx < stripped.endIndex {
            let ch = stripped[idx]
            if ch == " " || ch == "\t" || ch == "=" {
                break
            }
            idx = stripped.index(after: idx)
        }

        let key = String(stripped[stripped.startIndex..<idx])
        guard !key.isEmpty else { return (nil, "") }

        // Skip whitespace after keyword
        while idx < stripped.endIndex && (stripped[idx] == " " || stripped[idx] == "\t") {
            idx = stripped.index(after: idx)
        }

        // Skip optional single '=' separator and following whitespace
        if idx < stripped.endIndex && stripped[idx] == "=" {
            idx = stripped.index(after: idx)
            while idx < stripped.endIndex && (stripped[idx] == " " || stripped[idx] == "\t") {
                idx = stripped.index(after: idx)
            }
        }

        let value = String(stripped[idx...]).trimmingCharacters(in: .whitespaces)
        return (key, value)
    }

    /// Apply a parsed directive to a host
    private static func applyDirective(key: String, value: String, to host: inout SSHHost) {
        switch key.lowercased() {
        case "hostname":
            host.hostName = value
        case "user":
            host.user = value
        case "port":
            if let p = Int(value), (1...65535).contains(p) {
                host.port = p
            }
        case "identityfile":
            host.identityFile = value
        case "proxyjump":
            host.proxyJump = value
        case "forwardagent":
            host.forwardAgent = value.lowercased() == "yes"
        default:
            host.extraOptions[key] = value
        }
    }

    /// Sanitize a host entry (strip control chars from fields, filter dangerous extraOptions)
    static func sanitizeHost(_ host: SSHHost) -> SSHHost {
        var h = host
        h.host = sanitizeAlias(stripControlChars(h.host))
        h.label = stripControlChars(h.label)
        h.hostName = stripControlChars(h.hostName)
        h.user = stripControlChars(h.user)
        h.identityFile = stripControlChars(h.identityFile)
        h.proxyJump = stripControlChars(h.proxyJump)
        h.icon = stripControlChars(h.icon)
        h.sftpPath = stripControlChars(h.sftpPath)

        // Validate port range
        if let port = h.port, !(1...65535).contains(port) {
            h.port = nil
        }

        // Sanitize extra options: reject keys/values with control characters
        var cleaned: [String: String] = [:]
        for (key, value) in h.extraOptions {
            let cleanKey = stripControlChars(key)
            let cleanValue = stripControlChars(value)
            if !cleanKey.isEmpty {
                cleaned[cleanKey] = cleanValue
            }
        }
        h.extraOptions = cleaned

        return h
    }

    /// Replace spaces in host aliases with underscores.
    /// SSH config treats spaces in Host directives as pattern separators,
    /// which breaks SFTP app matching and is rarely intended.
    static func sanitizeAlias(_ alias: String) -> String {
        alias.replacingOccurrences(of: " ", with: "_")
    }

    private static func stripControlChars(_ s: String) -> String {
        s.unicodeScalars.filter { $0.value >= 32 || $0 == "\t" }
            .map { String($0) }.joined()
    }

    /// Serialize hosts back to SSH config format
    static func serialize(hosts: [SSHHost], preamble: String = "") -> String {
        var lines: [String] = []

        let trimmedPreamble = preamble.trimmingCharacters(in: .newlines)
        if !trimmedPreamble.isEmpty {
            lines.append(trimmedPreamble)
            if !hosts.isEmpty {
                lines.append("")
            }
        }

        for (index, rawHost) in hosts.enumerated() {
            let host = sanitizeHost(rawHost)
            if index > 0 {
                lines.append("")
            }

            // Write SSHVault metadata tags
            if !host.label.isEmpty {
                lines.append("# @label \(host.label)")
            }
            if !host.icon.isEmpty {
                lines.append("# @icon \(host.icon)")
            }
            if !host.sftpPath.isEmpty {
                lines.append("# @sftppath \(host.sftpPath)")
                if !host.sshInitPath {
                    lines.append("# @sshinitpath no")
                }
            }

            // Write comment if present, ensuring every non-empty line is commented
            if !host.comment.isEmpty {
                for commentLine in host.comment.components(separatedBy: .newlines) {
                    let trimmed = commentLine.trimmingCharacters(in: .whitespaces)
                    if trimmed.isEmpty { continue }
                    if trimmed.hasPrefix("#") {
                        lines.append(trimmed)
                    } else {
                        lines.append("# \(trimmed)")
                    }
                }
            }

            lines.append("Host \(host.host)")

            if !host.hostName.isEmpty {
                lines.append("    HostName \(host.hostName)")
            }
            if !host.user.isEmpty {
                lines.append("    User \(host.user)")
            }
            if let port = host.port {
                lines.append("    Port \(port)")
            }
            if !host.identityFile.isEmpty {
                lines.append("    IdentityFile \(host.identityFile)")
            }
            if !host.proxyJump.isEmpty {
                lines.append("    ProxyJump \(host.proxyJump)")
            }
            if host.forwardAgent {
                lines.append("    ForwardAgent yes")
            }

            // Write extra options — reject entries with newlines
            for key in host.extraOptions.keys.sorted() {
                if let value = host.extraOptions[key],
                   !key.contains("\n"), !key.contains("\r"),
                   !value.contains("\n"), !value.contains("\r") {
                    lines.append("    \(key) \(value)")
                }
            }
        }

        // Ensure trailing newline
        lines.append("")
        return lines.joined(separator: "\n")
    }
}
