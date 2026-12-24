import Foundation

let ten = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ minutes: Double) -> Date { ten + minutes * 60 }
func meeting(_ name: String, _ from: Double, _ to: Double) -> Meeting { .init(uid: name, title: name, start: at(from), end: at(to)) }
func world(_ now: Double, rec: Bool = false, call: Double? = nil, locked: Bool = false) -> World {
    .init(now: at(now), granolaRecording: rec, callSince: call.map(at), screenLocked: locked)
}
var failures = 0
func expect<T: Equatable>(_ name: String, _ got: T, _ want: T) {
    if got != want { failures += 1; print("FAIL \(name): got \(got), want \(want)") } else { print("ok   \(name)") }
}
func pick(_ all: [Meeting], _ w: World, handled: Set<String> = []) -> String? {
    Rules.meetingToStart(all, handled: handled, world: w, lead: 120)?.title
}

let a = meeting("A", 0, 60), b = meeting("B", 60, 90), overlap = meeting("O", 30, 60), twin = meeting("T", 0, 30)

expect("too early", pick([a], world(-3)), nil)
expect("two minutes before", pick([a], world(-2)), "A")
expect("only once", pick([a], world(-1), handled: [a.key]), nil)
expect("locked screen waits", pick([a], world(-1, locked: true)), nil)
expect("locked but on the call", pick([a], world(1, call: 0, locked: true)), "A")
expect("skipped meeting is not recorded late", pick([a], world(20)), nil)
expect("joined late", pick([a], world(20, call: 20)), "A")
expect("over", pick([a], world(60)), nil)

expect("back to back, first call still on", pick([a, b], world(59, rec: true, call: 0), handled: [a.key]), nil)
expect("first call runs over", pick([a, b], world(65, rec: true, call: 0), handled: [a.key]), nil)
expect("first call ended late", pick([a, b], world(66, rec: true), handled: [a.key]), "B")
expect("joined next call early", pick([a, b], world(58, rec: true, call: 57), handled: [a.key]), "B")
expect("joined first call very late", pick([a, b], world(58, rec: true, call: 52), handled: [a.key]), nil)
expect("in person, still recording", pick([a, b], world(59, rec: true), handled: [a.key]), nil)
expect("in person, next one begins", pick([a, b], world(60, rec: true), handled: [a.key]), "B")
expect("overlap does not steal a live call", pick([a, overlap], world(35, rec: true, call: 0), handled: [a.key]), nil)
expect("unrecorded call is not split early", pick([a, b], world(59, call: 0), handled: [a.key]), nil)
expect("same slot settled together", Set(Rules.settled(by: a, in: [a, twin, b])), [a.key, twin.key])

var w = Watch(meeting: a, startedAt: at(-2))
expect("grace", w.check(world(-1.9)), .fine)
expect("retry one", w.check(world(-1)), .retry)
expect("retry two", w.check(world(0)), .retry)
expect("then alert", w.check(world(1)), .alertNeverStarted)
expect("alert once", w.check(world(2)), .fine)

w = Watch(meeting: a, startedAt: at(-2))
expect("recording", w.check(world(-1, rec: true)), .fine)
expect("gave up waiting, nobody here", w.check(world(5)), .fine)
expect("people joined after it gave up", w.check(world(8, call: 7)), .retry)
expect("recording the call", w.check(world(9, rec: true, call: 7)), .fine)
expect("stopped mid call", w.check(world(20, call: 7)), .alertStopped)
expect("alert not repeated", w.check(world(21, call: 7)), .fine)
expect("resumed", w.check(world(22, rec: true, call: 7)), .fine)
expect("stopped again", w.check(world(30, call: 7)), .alertStopped)
w = Watch(meeting: a, startedAt: at(-2)); w.muted = true
expect("dismissed stays quiet", w.check(world(30, call: 7)), .fine)

func ranked(_ name: String, _ from: Double, _ rank: Int) -> Meeting { .init(uid: name, title: name, start: at(from), end: at(60), rank: rank) }
expect("double booked, accepted wins", pick([ranked("maybe", 0, 1), ranked("yes", 0, 3)], world(-2)), "yes")
expect("double booked, order does not matter", pick([ranked("yes", 0, 3), ranked("maybe", 0, 1)], world(-2)), "yes")
expect("nearly the same slot, accepted wins", pick([ranked("yes", 0, 3), ranked("maybe", 1, 1)], world(-1)), "yes")
expect("moved meeting starts again", pick([meeting("A", 30, 60)], world(28), handled: [a.key]), "A")
expect("booked at the last minute", pick([a], world(1)), "A")
expect("granola already recording, nobody on a call", pick([a], world(-1, rec: true)), nil)
expect("granola already recording, meeting begins", pick([a], world(0, rec: true)), "A")
expect("unlocked after the late window", pick([a], world(15)), nil)

w = Watch(meeting: a, startedAt: at(-2))
expect("running over is still watched", w.isOver(world(65, call: 0)), false)
_ = w.check(world(50, rec: true, call: 0))
expect("stopped while running over", w.check(world(65, call: 0)), .alertStopped)
expect("over once people hang up", w.isOver(world(66)), true)

var p = CallPrompt()
expect("call just began", p.shouldAsk(world(0.1, call: 0), covered: false), false)
expect("call nobody is recording", p.shouldAsk(world(1, call: 0), covered: false), true)
expect("asked once per call", p.shouldAsk(world(2, call: 0), covered: false), false)
expect("asks again for the next call", p.shouldAsk(world(12, call: 10), covered: false), true)
p = CallPrompt()
expect("already recording", p.shouldAsk(world(1, rec: true, call: 0), covered: false), false)
expect("skipped meeting stays quiet", p.shouldAsk(world(1, call: 0), covered: true), false)

// The link has to survive Granola's parsing: URLSearchParams, then decodeURIComponent, then JSON.parse.
let json = #"{"iCalUID":"a%b+c&d@google.com/RID=1","start":{"dateTime":"2026-12-29T19:00:00Z"}}"#
let link = Granola.url("put-document", ["event": json])!
let query = URLComponents(url: link, resolvingAgainstBaseURL: false)!.queryItems!
expect("link host", link.host, "put-document")
expect("link round trip", query.first { $0.name == "event" }?.value?.removingPercentEncoding, json)

print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
exit(failures == 0 ? 0 : 1)
