import Foundation

/// User settings, kept in a plain JSON file and re-read on every pass.
struct Config: Codable, Equatable {
    var minutesBefore: Double = 2
    /// Meetings whose title contains any of these are left alone (case does not matter).
    var skipTitlesContaining: [String] = []
    /// Calendars to leave out, as "Account/Calendar", such as ones a colleague shares with you.
    var ignoreCalendars: [String] = []
    /// Ask to start notes when a call is happening that no meeting explains.
    var askOnUnscheduledCalls = true
    /// Apps that use the microphone without being a call, such as dictation tools (bundle id prefixes).
    var ignoreMicrophoneApps: [String] = ["com.anthropic.", "com.electron.wispr-flow", "com.superduper.superwhisper", "com.raycast."]

    init() {}

    /// Every setting is optional in the file, so one that is missing just keeps its default.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        minutesBefore = try values.decodeIfPresent(Double.self, forKey: .minutesBefore) ?? minutesBefore
        skipTitlesContaining = try values.decodeIfPresent([String].self, forKey: .skipTitlesContaining) ?? skipTitlesContaining
        ignoreCalendars = try values.decodeIfPresent([String].self, forKey: .ignoreCalendars) ?? ignoreCalendars
        askOnUnscheduledCalls = try values.decodeIfPresent(Bool.self, forKey: .askOnUnscheduledCalls) ?? askOnUnscheduledCalls
        ignoreMicrophoneApps = try values.decodeIfPresent([String].self, forKey: .ignoreMicrophoneApps) ?? ignoreMicrophoneApps
    }

    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/headstart")
    static let file = folder.appendingPathComponent("config.json")

    /// Falls back to the last good settings, so a typo in the file never stops meetings from being caught.
    static func load(fallback: Config) -> Config {
        guard let data = try? Data(contentsOf: file) else {
            let config = Config()
            config.save()
            return config
        }
        do { return try JSONDecoder().decode(Config.self, from: data) } catch {
            log("config.json could not be read, keeping the previous settings: \(error)")
            return fallback
        }
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        try? encoder.encode(self).write(to: Self.file)
    }
}

/// Held for the life of the process, so opening the app twice never starts notes twice.
enum SingleInstance {
    static func acquire() -> Bool {
        try? FileManager.default.createDirectory(at: Config.folder, withIntermediateDirectories: true)
        let file = open(Config.folder.appendingPathComponent("lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        return file < 0 || flock(file, LOCK_EX | LOCK_NB) == 0
    }
}

/// Appends to ~/Library/Logs/Headstart.log, which never leaves this Mac.
func log(_ message: String) {
    let stamp = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withInternetDateTime])
    LogFile.append("\(stamp) \(message)\n")
}

enum LogFile {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Headstart.log")
    private static let maxBytes = 1_000_000

    static func append(_ line: String) {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size > maxBytes { try? FileManager.default.removeItem(at: url) }
        if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
        guard let file = try? FileHandle(forWritingTo: url) else { return }
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: Data(line.utf8))
    }
}
