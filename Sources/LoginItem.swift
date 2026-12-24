import Foundation

/// Opens the app at login through a launch agent, which also brings it back if it ever crashes.
enum LoginItem {
    private static let label = Bundle.main.bundleIdentifier ?? "local.headstart"
    private static let file = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents/\(label).plist")

    static var isOn: Bool { FileManager.default.fileExists(atPath: file.path) }

    static func set(_ on: Bool) {
        guard on else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        guard let program = Bundle.main.executablePath else { return }
        let agent: [String: Any] = [
            "Label": label,
            "ProgramArguments": [program],
            "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false],
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua",
        ]
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: agent, format: .xml, options: 0).write(to: file)
        } catch { log("could not turn on opening at login: \(error)") }
    }

    /// Keeps the agent pointing at the app if it was moved.
    static func refresh() { if isOn { set(true) } }
}
