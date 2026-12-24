import Foundation

/// A calendar event worth taking notes for.
struct Meeting: Equatable {
    let uid: String
    let title: String
    let start: Date
    let end: Date
    /// Settles which one to take when two share a slot: accepted beats unanswered, a call link beats none.
    var rank = 0

    /// Recurring meetings share a uid, so the start time is part of the identity.
    var key: String { "\(uid)|\(Int(start.timeIntervalSince1970))" }
}

/// What the Mac is doing right now.
struct World {
    var now: Date
    var granolaRecording: Bool
    /// When the current call began (another app holding the microphone), or nil if there is no call.
    var callSince: Date?
    var screenLocked: Bool
}

/// Pure decisions, so they can be tested without a calendar, a microphone or Granola.
enum Rules {
    static let earlyJoin: TimeInterval = 10 * 60
    static let lateStart: TimeInterval = 10 * 60
    static let sameSlot: TimeInterval = 5 * 60

    /// The meeting to start notes for now, if any.
    static func meetingToStart(_ meetings: [Meeting], handled: Set<String>, world: World, lead: TimeInterval) -> Meeting? {
        meetings
            .filter { !handled.contains($0.key) && world.now >= $0.start - lead && world.now < $0.end }
            .sorted { ($0.start, $0.rank) > ($1.start, $1.rank) }
            .first { shouldStart($0, among: meetings, world: world) }
            .map { first in sameSlotBest(first, meetings, handled: handled, world: world, lead: lead) }
    }

    private static func sameSlotBest(_ first: Meeting, _ meetings: [Meeting], handled: Set<String>, world: World, lead: TimeInterval) -> Meeting {
        meetings
            .filter { !handled.contains($0.key) && abs($0.start - first.start) <= sameSlot && world.now >= $0.start - lead && world.now < $0.end }
            .max { $0.rank < $1.rank }
            .flatMap { $0.rank > first.rank ? $0 : nil } ?? first
    }

    /// Starting one meeting settles everything in the same slot or before it, so notes never flip back.
    static func settled(by meeting: Meeting, in meetings: [Meeting]) -> [String] {
        meetings.filter { $0.start <= meeting.start + sameSlot }.map(\.key)
    }

    private static func shouldStart(_ meeting: Meeting, among meetings: [Meeting], world: World) -> Bool {
        if world.granolaRecording {
            // Never pull notes away from a call that is running over. Wait for it to end.
            guard let since = world.callSince else { return world.now >= meeting.start }
            return call(since, belongsTo: meeting, among: meetings)
        }
        if let since = world.callSince {
            return world.now >= meeting.start || call(since, belongsTo: meeting, among: meetings)
        }
        // Nobody is on a call: do not record an empty room, or a meeting that was skipped.
        return !world.screenLocked && world.now < meeting.start + lateStart
    }

    private static func call(_ since: Date, belongsTo meeting: Meeting, among meetings: [Meeting]) -> Bool {
        guard since >= meeting.start - earlyJoin else { return false }
        return !meetings.contains {
            $0 != meeting && $0.start < meeting.start && since >= $0.start - earlyJoin && since < $0.end - sameSlot
        }
    }
}

/// Watches one meeting after its notes were started, and decides when something is wrong.
struct Watch {
    enum Verdict: Equatable { case fine, retry, alertNeverStarted, alertStopped }

    static let startGrace: TimeInterval = 40
    static let callGrace: TimeInterval = 15
    static let maxAttempts = 3

    var meeting: Meeting
    /// A call that was not on the calendar. It has no end time, so it lasts as long as the call does.
    var unscheduled = false
    var lastAttempt: Date
    var attempts = 1
    var everRecorded = false
    var recordedDuringCall = false
    var muted = false
    var alerted = false

    init(meeting: Meeting, startedAt: Date) {
        self.meeting = meeting
        self.lastAttempt = startedAt
    }

    /// A meeting that runs over is still watched until people hang up.
    func isOver(_ world: World) -> Bool {
        world.now >= meeting.end && world.callSince == nil && (!unscheduled || world.now - lastAttempt > Self.startGrace)
    }

    mutating func check(_ world: World) -> Verdict {
        if world.granolaRecording {
            everRecorded = true
            alerted = false
            if world.callSince != nil { recordedDuringCall = true }
            return .fine
        }
        guard !muted, !alerted, world.now - lastAttempt > Self.startGrace else { return .fine }

        let onCall = world.callSince.map { world.now - $0 > Self.callGrace } ?? false
        // Granola may give up while waiting for people to join. That is only a problem once there is a call.
        guard onCall || !everRecorded else { return .fine }

        // Stopping during the call may have been deliberate, so ask instead of restarting.
        if recordedDuringCall {
            alerted = true
            return .alertStopped
        }
        if attempts < Self.maxAttempts {
            attempts += 1
            lastAttempt = world.now
            return .retry
        }
        alerted = true
        return .alertNeverStarted
    }
}

/// The catch-all: a call is happening, nothing is recording it and no meeting explains it. Asks once per call.
struct CallPrompt {
    static let settle: TimeInterval = 20
    private var asked: Date?

    mutating func shouldAsk(_ world: World, covered: Bool) -> Bool {
        guard let since = world.callSince, since != asked, !covered, !world.granolaRecording, world.now - since > Self.settle else { return false }
        asked = since
        return true
    }
}

func - (lhs: Date, rhs: Date) -> TimeInterval { lhs.timeIntervalSince(rhs) }
