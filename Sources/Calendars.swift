import EventKit

struct CalendarChoice: Identifiable, Equatable {
    /// "Account/Calendar", the form used in the settings file.
    let id: String
    let name: String
    let account: String
}

/// Reads meetings from the macOS calendar store (whatever accounts are added in System Settings).
final class Calendars {
    private let store = EKEventStore()
    private var lastRefresh = Date.distantPast
    private var lastSummary: [String] = []

    var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    var undecided: Bool { EKEventStore.authorizationStatus(for: .event) == .notDetermined }

    /// Every calendar that could hold the user's meetings.
    var choices: [CalendarChoice] {
        guard allowed else { return [] }
        return usable(ignoring: [])
            .map { CalendarChoice(id: Self.id($0), name: $0.title, account: $0.source.title) }
            .sorted { ($0.account, $0.name) < ($1.account, $1.name) }
    }

    /// Accounts such as Google or Exchange, by the name they have in System Settings.
    var connectedAccounts: [String] {
        guard allowed else { return [] }
        return store.sources
            .filter { ($0.sourceType == .calDAV || $0.sourceType == .exchange) && $0.title != "iCloud" && !$0.calendars(for: .event).isEmpty }
            .map(\.title)
            .sorted()
    }

    /// Shown at the end of setup, so people can see that it found the right calendar.
    func nextMeeting(skipping words: [String], ignoring ignored: [String]) -> String? {
        let now = Date()
        return events(from: now, to: now + 14 * 86400, ignoring: ignored)
            .filter { $0.startDate > now && Self.reasonToSkip($0, words: words) == nil }
            .min { $0.startDate < $1.startDate }
            .map { "\($0.title ?? "Untitled meeting"), \($0.startDate.formatted(.dateTime.weekday(.wide).hour().minute()))" }
    }

    private func events(from: Date, to: Date, ignoring ignored: [String]) -> [EKEvent] {
        let calendars = usable(ignoring: ignored)
        guard allowed, !calendars.isEmpty else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: calendars))
    }

    func requestAccess(_ done: @escaping (Bool) -> Void) {
        store.requestFullAccessToEvents { granted, error in
            if let error { log("calendar access error: \(error)") }
            DispatchQueue.main.async {
                self.store.reset()
                done(granted)
            }
        }
    }

    /// Forces a sync on the next read, for example after the Mac wakes up.
    func refreshSoon() { lastRefresh = .distantPast }

    /// `quiet` holds the times of events left out by a skip word, so calls during them are not asked about.
    func meetings(from: Date, to: Date, skipping words: [String], ignoring ignored: [String]) -> (meetings: [Meeting], quiet: [Meeting]) {
        guard allowed else { return ([], []) }
        if Date() - lastRefresh > 300 {
            lastRefresh = Date()
            store.refreshSourcesIfNecessary()
        }
        var seen = Set<String>()
        let events = events(from: from, to: to, ignoring: ignored)
        logIfChanged(events, skipping: words)
        let meetings = events
            .filter { Self.reasonToSkip($0, words: words) == nil }
            .compactMap(Self.meeting)
            .filter { seen.insert($0.key).inserted }
            .sorted { $0.start < $1.start }
        return (meetings, events.filter { Self.reasonToSkip($0, words: words) == Self.skipWord }.compactMap(Self.meeting))
    }

    private static let skipWord = "skip word"

    private static func meeting(_ event: EKEvent) -> Meeting? {
        guard let uid = event.calendarItemExternalIdentifier else { return nil }
        let me = event.attendees?.first { $0.isCurrentUser }
        // No entry for me means it is my own event, which counts as accepted.
        let accepted = me == nil || me?.participantStatus == .accepted
        return Meeting(uid: uid, title: event.title ?? "Untitled meeting", start: event.startDate, end: event.endDate,
                       rank: (accepted ? 2 : 0) + (hasCallLink(event) ? 1 : 0))
    }

    private func usable(ignoring ignored: [String]) -> [EKCalendar] {
        store.calendars(for: .event).filter { calendar in
            // Your own calendars can always be edited, so read-only ones are holidays or someone else's.
            calendar.type != .birthday && calendar.type != .subscription && calendar.allowsContentModifications
                && !ignored.contains(Self.id(calendar))
        }
    }

    private static func id(_ calendar: EKCalendar) -> String { "\(calendar.source.title)/\(calendar.title)" }

    /// Says what was found and why it was kept or left out, so a missed meeting can be explained afterwards.
    private func logIfChanged(_ events: [EKEvent], skipping words: [String]) {
        let summary = events.filter { $0.endDate > Date() }.map { event in
            let time = event.startDate.formatted(.dateTime.weekday(.abbreviated).hour().minute())
            return "\(time) \(event.title ?? "Untitled") [\(Self.reasonToSkip(event, words: words) ?? "will start notes")]"
        }
        guard summary != lastSummary else { return }
        lastSummary = summary
        log("next 24 hours: \(summary.isEmpty ? "nothing" : summary.joined(separator: "; "))")
    }

    private static func reasonToSkip(_ event: EKEvent, words: [String]) -> String? {
        if event.isAllDay { return "all day" }
        if event.status == .canceled { return "cancelled" }
        let title = event.title ?? ""
        if words.contains(where: { !$0.isEmpty && title.localizedCaseInsensitiveContains($0) }) { return skipWord }

        let attendees = event.attendees ?? []
        if attendees.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) { return "declined" }
        let isMeeting = attendees.contains { !$0.isCurrentUser && $0.participantType != .room && $0.participantType != .resource }
            || hasCallLink(event)
        return isMeeting ? nil : "no guests or call link"
    }

    private static func hasCallLink(_ event: EKEvent) -> Bool {
        let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(separator: " ")
        return text.range(of: #"meet\.google\.com/|zoom\.us/|teams\.(microsoft|live)\.com/|webex\.com/|whereby\.com/"#,
                          options: [.regularExpression, .caseInsensitive]) != nil
    }
}
