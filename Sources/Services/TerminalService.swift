import AppKit
import Foundation
import os

private let logger = Logger(subsystem: "com.lzdevs.sshvault", category: "terminal")

/// Launches SSH connections in configurable terminal applications
struct TerminalService {
    private static let prefs = TerminalPreferences.shared

    static let defaultSSHPort = 22

    /// Shell-escape a string for safe use in sh -c
    private static func shellEscape(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Expand ~ to the full home directory path
    private static func expandTilde(_ path: String) -> String {
        if path.hasPrefix("~/") {
            return FileManager.default.homeDirectoryForCurrentUser.path + String(path.dropFirst(1))
        }
        return path
    }

    /// Resolve the effective target hostname for ssh/sftp commands
    private static func resolvedTarget(for host: SSHHost) -> String? {
        guard !host.isWildcard else { return nil }
        let effectiveHost = host.hostName.isEmpty ? host.host : host.hostName
        guard !effectiveHost.isEmpty else { return nil }
        if !host.user.isEmpty {
            return "\(host.user)@\(effectiveHost)"
        }
        return effectiveHost
    }

    /// Launch an SSH connection using the resolved terminal for this host
    static func connect(to host: SSHHost) {
        guard let target = resolvedTarget(for: host) else {
            logger.warning("Cannot connect to host without a valid target: \(host.displayName, privacy: .private)")
            return
        }

        var cmd = "ssh"
        if !host.identityFile.isEmpty {
            cmd += " -i \(shellEscape(expandTilde(host.identityFile)))"
        }
        if let port = host.port, port != Self.defaultSSHPort {
            cmd += " -p \(port)"
        }
        if host.forwardAgent {
            cmd += " -A"
        }
        if !host.proxyJump.isEmpty {
            cmd += " -J \(shellEscape(host.proxyJump))"
        }
        cmd += " \(shellEscape(target))"

        if host.sshInitPath && !host.sftpPath.isEmpty {
            cmd += " -t \(shellEscape("cd \(shellEscape(host.sftpPath)) && exec $SHELL -l"))"
        }

        let terminal = prefs.resolvedTerminal(for: host.host)
        let customPath = prefs.resolvedCustomPath(for: host.host)
        launchTerminal(shellCommand: cmd, using: terminal, customAppPath: customPath)
    }

    /// Open an SFTP connection in the system's preferred SFTP app via URL scheme.
    /// Uses the SSH config alias so apps like Transmit can match it against
    /// ~/.ssh/config and inherit identity files, proxy settings, etc.
    static func openSFTP(to host: SSHHost) {
        guard !host.isWildcard, !host.host.isEmpty else { return }
        var components = URLComponents()
        components.scheme = "sftp"
        components.host = host.host
        if !host.sftpPath.isEmpty {
            components.path = host.sftpPath.hasPrefix("/") ? host.sftpPath : "/\(host.sftpPath)"
        }
        guard let url = components.url else {
            logger.warning("Failed to build SFTP URL for \(host.displayName, privacy: .private)")
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// Launch an interactive SFTP session to the host
    static func sftpBrowse(to host: SSHHost) {
        guard let target = resolvedTarget(for: host) else { return }

        var cmd = "sftp"
        if !host.identityFile.isEmpty {
            cmd += " -i \(shellEscape(expandTilde(host.identityFile)))"
        }
        if let port = host.port, port != Self.defaultSSHPort {
            cmd += " -P \(port)"
        }
        if !host.proxyJump.isEmpty {
            cmd += " -J \(shellEscape(host.proxyJump))"
        }
        cmd += " \(shellEscape(target))"

        let terminal = prefs.resolvedTerminal(for: host.host)
        let customPath = prefs.resolvedCustomPath(for: host.host)
        launchTerminal(shellCommand: cmd, using: terminal, customAppPath: customPath)
    }

    /// Run ssh-copy-id to push a public key to the host
    static func copyKeyToHost(_ host: SSHHost, keyPath: String) {
        guard let target = resolvedTarget(for: host) else { return }

        let fullPath = expandTilde(keyPath)
        var cmd = "ssh-copy-id"
        cmd += " -i \(shellEscape(fullPath))"
        if let port = host.port, port != Self.defaultSSHPort {
            cmd += " -p \(port)"
        }
        cmd += " \(shellEscape(target))"

        let terminal = prefs.resolvedTerminal(for: host.host)
        let customPath = prefs.resolvedCustomPath(for: host.host)
        launchTerminal(shellCommand: cmd, using: terminal, customAppPath: customPath)
    }

    /// Launch a shell command in the specified terminal app
    private static func launchTerminal(shellCommand: String, using terminal: TerminalApp, customAppPath: String = "") {
        switch terminal {
        case .ghostty:
            let binPath = TerminalApp.ghostty.appPath + "/Contents/MacOS/ghostty"
            guard FileManager.default.fileExists(atPath: binPath) else {
                logger.warning("Ghostty not installed; falling back to Terminal.app")
                launchTerminal(shellCommand: shellCommand, using: .terminal)
                return
            }
            launchGhostty(shellCommand: shellCommand, fallbackBinPath: binPath)
        case .terminal:
            launchViaAppleScript(
                script: "tell application \"Terminal\"\nactivate\ndo script \"\(escapeAppleScript(shellCommand))\"\nend tell",
                appName: "Terminal"
            )
        case .iterm2:
            guard TerminalApp.iterm2.isInstalled else {
                logger.warning("iTerm2 not installed; falling back to Terminal.app")
                launchTerminal(shellCommand: shellCommand, using: .terminal)
                return
            }
            launchViaAppleScript(
                script: "tell application \"iTerm2\"\nactivate\ncreate window with default profile command \"\(escapeAppleScript(shellCommand))\"\nend tell",
                appName: "iTerm2"
            )
        case .custom:
            guard !customAppPath.isEmpty, customAppPath.hasSuffix(".app") else {
                logger.warning("Custom terminal path invalid; falling back to Terminal.app")
                launchTerminal(shellCommand: shellCommand, using: .terminal)
                return
            }
            let appName = URL(fileURLWithPath: customAppPath).deletingPathExtension().lastPathComponent
            let binPath = customAppPath + "/Contents/MacOS/\(appName)"
            guard FileManager.default.fileExists(atPath: binPath) else {
                logger.warning("Custom terminal binary not found; falling back to Terminal.app")
                launchTerminal(shellCommand: shellCommand, using: .terminal)
                return
            }
            launchDirectBinary(binPath: binPath, shellCommand: shellCommand)
        }
    }

    /// Launch a command in Ghostty: opens a new tab in the existing front window via AppleScript
    /// (Ghostty 1.3+), falling back to direct binary launch if AppleScript is unavailable.
    private static func launchGhostty(shellCommand: String, fallbackBinPath: String) {
        let wrappedCommand = "/bin/sh -c \(shellEscape(shellCommand))"
        let escapedCmd = escapeAppleScript(wrappedCommand)
        let script = """
        tell application "Ghostty"
            activate
            set cfg to new surface configuration
            set command of cfg to "\(escapedCmd)"
            set environment variables of cfg to {"TERM=xterm-256color"}
            if (count of windows) > 0 then
                new tab in front window with configuration cfg
            else
                new window with configuration cfg
            end if
        end tell
        """

        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus != 0 {
                    logger.warning("Ghostty AppleScript failed (status \(process.terminationStatus)); falling back to direct binary")
                    launchDirectBinary(
                        binPath: fallbackBinPath,
                        shellCommand: "TERM=xterm-256color " + shellCommand
                    )
                }
            } catch {
                logger.error("Failed to run Ghostty AppleScript: \(error.localizedDescription, privacy: .public)")
                launchDirectBinary(
                    binPath: fallbackBinPath,
                    shellCommand: "TERM=xterm-256color " + shellCommand
                )
            }
        }
    }

    /// Launch a terminal via direct binary execution (Ghostty-style: binary -e /bin/sh -c "cmd")
    private static func launchDirectBinary(binPath: String, shellCommand: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binPath)
        process.arguments = ["-e", "/bin/sh", "-c", shellCommand]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            logger.error("Failed to launch terminal: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Launch a terminal via AppleScript (Terminal.app, iTerm2)
    private static func launchViaAppleScript(script: String, appName: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            logger.error("Failed to launch \(appName, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Escape a string for safe embedding in AppleScript double-quoted strings
    private static func escapeAppleScript(_ s: String) -> String {
        // Strip control characters that could break out of AppleScript strings
        let cleaned = s.unicodeScalars.filter { $0.value >= 32 || $0 == "\t" }
            .map { String($0) }.joined()
        return cleaned
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
