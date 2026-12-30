import Foundation
import Observation

/// Connects to Claude Code by placing a small script in front of the user's own status line command.
/// The script saves only the two limits and a time. It never sees a password, and nothing leaves the Mac.
struct ClaudeLink {
    enum Problem: Error, Equatable {
        /// The settings file is not plain JSON that can be changed safely.
        case unreadable
        /// Someone changed the status line after we connected. It is theirs now.
        case changedSince
        case cannotWrite
    }

    let settingsFile: URL
    let folder: URL

    static var standard: ClaudeLink {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let config = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].map { URL(filePath: $0) } ?? home.appending(path: ".claude")
        return ClaudeLink(settingsFile: config.appending(path: "settings.json"),
                          folder: URL.applicationSupportDirectory.appending(path: "Brewbar"))
    }

    var script: URL { folder.appending(path: "claude-statusline.sh") }
    var usageFile: URL { folder.appending(path: "claude-usage.json") }
    private var originalCommand: URL { folder.appending(path: "claude-original-command") }
    private var backup: URL { folder.appending(path: "claude-settings-backup.json") }
    /// Single quotes, because "Application Support" has a space in it.
    var command: String { "sh '\(script.path(percentEncoded: false))'" }

    var isClaudeInstalled: Bool { FileManager.default.fileExists(atPath: settingsFile.deletingLastPathComponent().path(percentEncoded: false)) }

    /// Our script exists only after the user pressed Connect. Until then their settings are not even opened.
    var isConnected: Bool {
        FileManager.default.fileExists(atPath: script.path(percentEncoded: false)) && (try? Self.currentCommand(in: text())) == command
    }

    func readUsage() -> ClaudeUsage? { (try? Data(contentsOf: usageFile)).flatMap(ClaudeUsage.parse) }

    private func text() throws -> String {
        guard FileManager.default.fileExists(atPath: settingsFile.path(percentEncoded: false)) else { return "{}\n" }
        guard let text = try? String(contentsOf: settingsFile, encoding: .utf8) else { throw Problem.unreadable }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "{}\n" : text
    }

    // MARK: Connect and disconnect

    func connect() throws {
        let before = try text()
        let original = try Self.currentCommand(in: before)
        if original == command { return }
        let after = try Self.replacingCommand(in: before, with: command)

        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try before.write(to: backup, atomically: true, encoding: .utf8)
            try (original ?? "").write(to: originalCommand, atomically: true, encoding: .utf8)
            try Self.scriptText(folder: folder).write(to: script, atomically: true, encoding: .utf8)
            // The backup and the command may hold private things.
            for file in [backup, originalCommand] { try Self.setMode(0o600, file) }
        } catch { throw Problem.cannotWrite }
        try save(after)
    }

    /// Puts the user's own command back.
    func disconnect() throws {
        let before = try text()
        guard try Self.currentCommand(in: before) == command else { throw Problem.changedSince }
        let original = (try? String(contentsOf: originalCommand, encoding: .utf8)) ?? ""
        try save(original.isEmpty ? Self.removingStatusLine(in: before) : Self.replacingCommand(in: before, with: original))
        for file in [usageFile, script, originalCommand] { try? FileManager.default.removeItem(at: file) }
    }

    /// Follows a link, for people who keep their settings in a dotfiles folder, and keeps the file's permissions.
    private func save(_ text: String) throws {
        let file = settingsFile.resolvingSymlinksInPath(), path = file.path(percentEncoded: false)
        let mode = (try? FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int) ?? 0o600
        do {
            try text.write(to: file, atomically: true, encoding: .utf8)
            try Self.setMode(mode, file)
        } catch { throw Problem.cannotWrite }
    }

    private static func setMode(_ mode: Int, _ file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path(percentEncoded: false))
    }

    // MARK: Changing one value and nothing else

    private static func parse(_ text: String) throws -> NSDictionary {
        guard let root = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? NSDictionary else { throw Problem.unreadable }
        return root
    }

    static func currentCommand(in text: String) throws -> String? {
        (try parse(text)["statusLine"] as? [String: Any])?["command"] as? String
    }

    private static func quoted(_ value: String) throws -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes])
        else { throw Problem.unreadable }
        return String(decoding: data, as: UTF8.self)
    }

    /// Edits the text itself, so key order, spacing and everything else stay as the user left them.
    /// The result is parsed again and must differ in this one value, or nothing is written.
    static func replacingCommand(in text: String, with command: String) throws -> String {
        let root = try parse(text)
        let expected = NSMutableDictionary(dictionary: root)
        let line = NSMutableDictionary(dictionary: root["statusLine"] as? [String: Any] ?? ["type": "command"])
        line["command"] = command
        expected["statusLine"] = line

        var result = text
        if root["statusLine"] != nil {
            guard let key = topLevelRange(of: "statusLine", in: text),
                  let match = text.range(of: #""command"\s*:\s*"(?:[^"\\]|\\.)*""#, options: .regularExpression, range: key.upperBound..<text.endIndex)
            else { throw Problem.unreadable }
            result.replaceSubrange(match, with: "\"command\": \(try quoted(command))")
        } else {
            guard let brace = text.firstIndex(of: "{") else { throw Problem.unreadable }
            let entry = "\n  \"statusLine\": {\n    \"type\": \"command\",\n    \"command\": \(try quoted(command))\n  }" + (root.count == 0 ? "\n" : ",")
            result.insert(contentsOf: entry, at: text.index(after: brace))
        }
        guard try parse(result) == expected else { throw Problem.unreadable }
        return result
    }

    /// Takes out what `replacingCommand` added to a file that had no status line.
    static func removingStatusLine(in text: String) throws -> String {
        let root = try parse(text)
        let expected = NSMutableDictionary(dictionary: root)
        expected.removeObject(forKey: "statusLine")
        guard let key = topLevelRange(of: "statusLine", in: text),
              let entry = text.range(of: #"\s*"statusLine"\s*:\s*\{(?:[^{}"]|"(?:[^"\\]|\\.)*")*\}\s*,?"#, options: .regularExpression),
              entry.contains(key.lowerBound) else { throw Problem.unreadable }
        var result = text
        result.removeSubrange(entry)
        // When it was the last entry, the comma before it goes too.
        if (try? parse(result)) == nil,
           let comma = result.range(of: ",", options: .backwards, range: result.startIndex..<entry.lowerBound) {
            result.removeSubrange(comma)
        }
        guard try parse(result) == expected else { throw Problem.unreadable }
        return result
    }

    /// Finds a key of the outermost object. The same word deeper down, or inside a text, does not count.
    private static func topLevelRange(of key: String, in text: String) -> Range<String.Index>? {
        var depth = 0, index = text.startIndex
        while index < text.endIndex {
            switch text[index] {
            case "{", "[": depth += 1
            case "}", "]": depth -= 1
            case "\"":
                let start = index
                index = text.index(after: index)
                while index < text.endIndex, text[index] != "\"" {
                    if text[index] == "\\" { index = text.index(after: index) }
                    index = text.index(after: index)
                }
                guard index < text.endIndex else { return nil }
                let end = text.index(after: index)
                if depth == 1, text[start..<end] == "\"\(key)\"",
                   text[end...].first(where: { !$0.isWhitespace }) == ":" { return start..<end }
            default: break
            }
            index = text.index(after: index)
        }
        return nil
    }

    // MARK: The script

    static func scriptText(folder: URL) -> String {
        """
        #!/bin/sh
        # Written by Brewbar. Saves how much of your Claude limits is used, then runs your own status line.
        # To remove it, press Disconnect in Brewbar.
        dir='\(folder.path(percentEncoded: false))'
        input=$(cat)
        limits=$(printf '%s' "$input" | tr -d '\\n' | sed -n 's/.*"rate_limits"[: ]*\\({[^{}]*\\({[^{}]*}[^{}]*\\)*}\\).*/\\1/p')
        if [ -n "$limits" ]; then
          printf '{"at":%s,"limits":%s}' "$(date +%s)" "$limits" > "$dir/claude-usage.$$" && mv -f "$dir/claude-usage.$$" "$dir/claude-usage.json"
        fi
        if [ -s "$dir/claude-original-command" ]; then
          printf '%s' "$input" | sh "$dir/claude-original-command"
        fi

        """
    }
}

/// What the page and the reading need to know, kept up to date by the sampler.
@MainActor @Observable
final class ClaudeStatus {
    private(set) var isInstalled = false
    private(set) var isConnected = false
    private(set) var usage: ClaudeUsage?
    private(set) var problem: ClaudeLink.Problem?
    let link: ClaudeLink

    init(link: ClaudeLink = .standard) {
        self.link = link
    }

    /// `everything` also looks at the settings file, which rarely changes.
    func refresh(everything: Bool = true) {
        if everything {
            let installed = link.isClaudeInstalled, connected = link.isConnected
            if installed != isInstalled { isInstalled = installed }
            if connected != isConnected { isConnected = connected }
        }
        let latest = isConnected ? link.readUsage() : nil
        if latest != usage { usage = latest }
    }

    func readHistory(now: Date = Date()) async -> ClaudeHistory? {
        guard isConnected else { return nil }
        let file = link.settingsFile.deletingLastPathComponent().appending(path: "stats-cache.json")
        return await Task.detached { (try? Data(contentsOf: file)).flatMap { ClaudeHistory.parse($0, now: now) } }.value
    }

    func connect() { attempt(link.connect) }
    func disconnect() { attempt(link.disconnect) }

    private func attempt(_ action: () throws -> Void) {
        do {
            try action()
            problem = nil
        } catch {
            problem = error as? ClaudeLink.Problem ?? .cannotWrite
        }
        refresh()
    }

    /// For tests and pictures.
    func show(_ usage: ClaudeUsage?, isConnected: Bool) {
        self.usage = usage
        self.isConnected = isConnected
        isInstalled = true
    }
}
