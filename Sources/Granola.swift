import AppKit

/// Starts notes through Granola's own links.
enum Granola {
    static let bundleID = "com.granola.app"

    static var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil }

    /// Granola matches the meeting by calendar id and start time, reuses its note if there is one, and transcribes.
    static func startNotes(for meeting: Meeting) {
        let start = ISO8601DateFormatter().string(from: meeting.start)
        let event: [String: Any] = ["iCalUID": meeting.uid, "start": ["dateTime": start]]
        guard let data = try? JSONSerialization.data(withJSONObject: event, options: [.sortedKeys, .withoutEscapingSlashes]) else { return }
        open("put-document", ["event": String(decoding: data, as: UTF8.self)])
    }

    static func startBlankNote() {
        open("new-document", ["auto_transcribe": "1"])
    }

    static func url(_ action: String, _ parameters: [String: String]) -> URL? {
        let query = parameters.merging(["creation_source": "headstart"]) { a, _ in a }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\(encode($0.value))" }
            .joined(separator: "&")
        return URL(string: "granola://\(action)?\(query)")
    }

    private static func open(_ action: String, _ parameters: [String: String]) {
        guard let url = url(action, parameters),
              let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else { return log("Granola is not installed") }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration) { _, error in
            if let error { log("could not open Granola: \(error)") }
        }
    }

    /// Granola decodes each value twice, so a literal percent sign has to be encoded twice.
    private static func encode(_ value: String) -> String {
        let once = value.replacingOccurrences(of: "%", with: "%25")
        return once.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? once
    }
}
