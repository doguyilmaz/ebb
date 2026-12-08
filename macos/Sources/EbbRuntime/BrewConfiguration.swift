import Darwin
import Foundation

enum BrewConfiguration {
    static func executable() throws -> String {
        guard let installation = installations().first else { throw BrewError.unavailable }
        return installation.executable
    }
    static func installations() -> [BrewInstallation] {
        let candidates: [BrewInstallation] = runsOnAppleSilicon ? [.appleSilicon, .intel] : [.intel]
        return candidates.filter { installation in
            guard let identity = try? BrewInstallationIdentity.read(installation.executable) else { return false }
            return identity.path.hasPrefix(installation.rawValue + "/")
        }
    }
    static func command(_ executable: String, _ arguments: [String], appleSilicon: Bool = runsOnAppleSilicon) -> (executable: String, arguments: [String]) {
        guard appleSilicon, let installation = BrewInstallation(executable: executable) else { return (executable, arguments) }
        let architecture = installation == .intel ? "-x86_64" : "-arm64"
        return ("/usr/bin/arch", [architecture, executable] + arguments)
    }
    private static var runsOnAppleSilicon: Bool {
        #if arch(arm64)
        true
        #else
        var translated: Int32 = 0
        var length = MemoryLayout<Int32>.size
        return sysctlbyname("sysctl.proc_translated", &translated, &length, nil, 0) == 0 && translated == 1
        #endif
    }
    static func environment(home: String = NSHomeDirectory()) -> [String: String] {
        ["HOME": home, "USER": NSUserName(), "LOGNAME": NSUserName(), "PWD": "/", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8", "TERM": "dumb", "CI": "1", "NONINTERACTIVE": "1", "HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ANALYTICS": "1", "HOMEBREW_NO_INSTALL_CLEANUP": "1", "HOMEBREW_NO_AUTOREMOVE": "1", "HOMEBREW_NO_SUDO": "1", "HOMEBREW_NO_ASK": "1", "HOMEBREW_NO_COLOR": "1", "HOMEBREW_NO_UPGRADE_QUIT_CASKS": "1"]
    }
    static func checkOverrides(executable: String, home: String) throws {
        let prefix = URL(fileURLWithPath: executable).deletingLastPathComponent().deletingLastPathComponent().path
        let expected = environment(home: home)
        let constrained = Set(expected.keys.filter { $0.hasPrefix("HOMEBREW_") })
        for path in ["/etc/homebrew/brew.env", prefix + "/etc/homebrew/brew.env", home + "/.homebrew/brew.env"] {
            guard let content = try readEnvironmentFile(path) else { continue }
            for line in content.split(whereSeparator: \.isNewline) {
                let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let key = String(parts[0]).trimmingCharacters(in: .whitespaces)
                let value = parts.count > 1 ? String(parts[1]) : ""
                if (constrained.contains(key) && value != expected[key]) || ["HOMEBREW_FORCE_API_AUTO_UPDATE", "HOMEBREW_XDG_CONFIG_HOME", "SUDO_ASKPASS"].contains(key) {
                    throw BrewError.configuration(path)
                }
            }
        }
    }
    private static func readEnvironmentFile(_ path: String) throws -> String? {
        let descriptor = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK)
        if descriptor < 0 { if errno == ENOENT { return nil }; throw BrewError.configuration(path) }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_size >= 0, info.st_size <= 65536 else { throw BrewError.configuration(path) }
        var data = Data(), chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = read(descriptor, &chunk, min(chunk.count, 65537 - data.count))
            if count == 0 { break }
            if count < 0 { if errno == EINTR { continue }; throw BrewError.configuration(path) }
            data.append(contentsOf: chunk.prefix(count))
            guard data.count <= 65536 else { throw BrewError.configuration(path) }
        }
        guard let content = String(data: data, encoding: .utf8) else { throw BrewError.configuration(path) }
        return content
    }
}
