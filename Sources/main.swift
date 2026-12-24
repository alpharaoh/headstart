import AppKit

/// The menu bar app: every few seconds, look at the calendar and the microphone, then act.
final class Headstart: NSObject, NSApplicationDelegate {
    private let calendars = Calendars()
    private let microphone = Microphone()
    private let alert = AlertPanel()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    private var config = Config.load(fallback: Config())
    /// Meetings already dealt with, and ones the user turned off in the menu. Both survive a restart.
    private var handled = Set(UserDefaults.standard.stringArray(forKey: "handled") ?? [])
    private var skipped = Set(UserDefaults.standard.stringArray(forKey: "skipped") ?? [])
    private var meetings: [Meeting] = []
    private var quiet: [Meeting] = []
    private var prompt = CallPrompt()
    private var watch: Watch?
    private var timer: Timer?
    private let window = SettingsWindow()
    private let panel = CommandPanel()
    private var recording = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        setUpPanel()
        setUpEditing()
        setIcon()

        log("started")
        LoginItem.refresh()
        // Without calendar access nothing can work, so say so instead of failing quietly.
        if !calendars.allowed || !UserDefaults.standard.bool(forKey: "welcomed") { openSettings() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            log("woke up")
            self?.calendars.refreshSoon()
        }
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        // Until setup is finished the user has not agreed to anything being recorded.
        guard UserDefaults.standard.bool(forKey: "welcomed") else { return setIcon() }
        let now = Date()
        config = Config.load(fallback: config)
        let mic = microphone.read(now: now, ignoring: config.ignoreMicrophoneApps)
        let world = World(now: now, granolaRecording: mic.granolaRecording, callSince: mic.callSince, screenLocked: Self.screenLocked())
        if recording != world.granolaRecording {
            log(world.granolaRecording ? "Granola is recording" : "Granola stopped recording")
            recording = world.granolaRecording
        }

        let found = calendars.meetings(
            from: now - 12 * 3600, to: now + 24 * 3600,
            skipping: config.skipTitlesContaining, ignoring: config.ignoreCalendars
        )
        meetings = found.meetings.filter { $0.end > now }
        quiet = found.quiet + meetings.filter { skipped.contains($0.key) }

        if let next = Rules.meetingToStart(meetings, handled: handled.union(skipped), world: world, lead: config.minutesBefore * 60) {
            if watch?.unscheduled == true, world.granolaRecording, world.callSince != nil {
                // The meeting reached the calendar after its call began. Its notes are already running, so do not split them.
                log("already taking notes for this call: \(next.title)")
                markHandled(Rules.settled(by: next, in: meetings))
            } else {
                start(next, now: now)
            }
        }
        check(world)
        askAboutCall(world)
        setIcon()
    }

    private func askAboutCall(_ world: World) {
        let inQuietEvent = quiet.contains { world.now >= $0.start - Rules.earlyJoin && world.now < $0.end }
        guard config.askOnUnscheduledCalls, prompt.shouldAsk(world, covered: watch != nil || inQuietEvent) else { return }
        log("alert: on a call with no notes")
        alert.show(title: "You are on a call", detail: "Granola is not recording it.", dismissTitle: "Not for this call") { [weak self] in
            self?.startUnscheduled()
        } onDismiss: {}
    }

    private func startUnscheduled() {
        let now = Date()
        log("starting notes: unscheduled call")
        var next = Watch(meeting: Meeting(uid: "unscheduled", title: "this call", start: now, end: now), startedAt: now)
        next.unscheduled = true
        watch = next
        Granola.startBlankNote()
    }

    private func start(_ meeting: Meeting, now: Date) {
        log("starting notes: \(meeting.title)")
        markHandled(Rules.settled(by: meeting, in: meetings))
        alert.close()
        watch = Watch(meeting: meeting, startedAt: now)
        Granola.startNotes(for: meeting)
    }

    private func check(_ world: World) {
        guard var current = watch else { return }
        // Pick up a new end time if the meeting was extended or shortened.
        if let latest = meetings.first(where: { $0.key == current.meeting.key }) {
            current.meeting = latest
        } else if !current.unscheduled, world.now < current.meeting.end, world.callSince == nil {
            // Cancelled or moved, or the calendar is between syncs. Nothing to warn about while nobody is on a call.
            return
        }
        guard !current.isOver(world) else {
            watch = nil
            alert.close()
            return
        }
        let verdict = current.check(world)
        watch = current
        if world.granolaRecording { alert.close() }

        switch verdict {
        case .fine: break
        case .retry:
            log("not recording yet, trying again: \(current.meeting.title)")
            if current.unscheduled { Granola.startBlankNote() } else { Granola.startNotes(for: current.meeting) }
        case .alertNeverStarted: warn("Granola did not start", current, hint: " Open Granola and check that you are signed in.")
        case .alertStopped: warn("Granola is not recording", current)
        }
    }

    private func warn(_ title: String, _ watch: Watch, hint: String = "") {
        let name = watch.unscheduled ? "this call" : "\"\(watch.meeting.title)\""
        log("alert: \(title): \(name)")
        alert.show(title: title, detail: "No notes are being taken for \(name).\(hint)", dismissTitle: "Not for this one") { [weak self] in
            if watch.unscheduled { self?.startUnscheduled() } else { self?.start(watch.meeting, now: Date()) }
        } onDismiss: { [weak self] in
            self?.watch?.muted = true
        }
    }

    private func markHandled(_ keys: [String]) {
        handled.formUnion(keys)
        // Drop keys once their meeting is days old. Not tied to the current list, which can be empty during a sync.
        let cutoff = Date().timeIntervalSince1970 - 3 * 86400
        let isRecent = { (key: String) in (Double(key.split(separator: "|").last ?? "") ?? 0) > cutoff }
        handled = handled.filter(isRecent)
        skipped = skipped.filter(isRecent)
        UserDefaults.standard.set(Array(handled), forKey: "handled")
        UserDefaults.standard.set(Array(skipped), forKey: "skipped")
    }

    private func setIcon() {
        if panel.isOpen { updatePanel() }
        let name = !calendars.allowed ? "exclamationmark.triangle" : recording ? "record.circle.fill" : "record.circle"
        let status = !calendars.allowed ? "Headstart needs calendar access" : recording ? "Granola is recording" : "Granola is not recording"
        item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: status)
        item.button?.toolTip = status
    }

    private static func screenLocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        // Another user being switched in counts as locked too.
        let away = session?["kCGSSessionOnConsoleKey"] as? Bool == false
        return away || session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    // MARK: Panel

    @objc private func togglePanel() {
        guard UserDefaults.standard.bool(forKey: "welcomed") else { return openSettings() }
        guard let button = item.button else { return }
        updatePanel()
        panel.model.nextMeeting = calendars.nextMeeting(skipping: config.skipTitlesContaining, ignoring: config.ignoreCalendars)
        panel.toggle(under: button)
    }

    private func setUpPanel() {
        let closing = { [weak self] (action: @escaping (Headstart) -> Void) in
            {
                guard let self else { return }
                self.panel.close()
                action(self)
            }
        }
        panel.model.toggle = { [weak self] in self?.toggleSkip($0) }
        panel.model.commands = [
            .init(id: "Start a blank note", icon: "square.and.pencil", key: "⌘N", shortcut: "n", run: closing { _ in Granola.startBlankNote() }),
            .init(id: "Settings", icon: "gearshape", key: "⌘,", shortcut: ",", run: closing { $0.openSettings() }),
            .init(id: "Show log", icon: "doc.text", key: nil, shortcut: nil, run: closing { $0.openLog() }),
            .init(id: "Quit Headstart", icon: "power", key: "⌘Q", shortcut: "q", run: { NSApp.terminate(nil) }),
        ]
    }

    /// Copy, paste and undo in text fields come from the main menu, even though this app never shows one.
    private func setUpEditing() {
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = menu
    }

    private func updatePanel() {
        let model = panel.model
        let status: CommandModel.Status = !calendars.allowed ? .needsAccess : recording ? .recording : .ready
        let items = meetings.prefix(8).map {
            CommandModel.Item(id: $0.key, start: $0.start, end: $0.end, title: $0.title, isSkipped: skipped.contains($0.key))
        }
        if model.status != status { model.status = status }
        if model.minutesBefore != config.minutesBefore { model.minutesBefore = config.minutesBefore }
        if model.meetings != items {
            // Keep the same line selected when a meeting ends or appears above it.
            let shift = items.count - model.meetings.count
            if model.selection >= model.meetings.count { model.selection += shift }
            model.meetings = items
            model.selection = min(max(model.selection, 0), max(model.count - 1, 0))
        }
    }

    private func toggleSkip(_ key: String) {
        if skipped.remove(key) != nil {
            handled.remove(key)
        } else {
            skipped.insert(key)
            if watch?.meeting.key == key {
                watch = nil
                alert.close()
            }
        }
        markHandled([])
        updatePanel()
    }

    private func openLog() { NSWorkspace.shared.open(LogFile.url) }

    private func openSettings() {
        window.show(calendars: calendars) { [weak self] in
            UserDefaults.standard.set(true, forKey: "welcomed")
            guard let self else { return }
            log("setup finished")
            tick()
            // Show where the app lives from now on.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.togglePanel() }
        }
    }

    /// Opening the app again from Finder shows its window, since it has no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }
}

let app = NSApplication.shared
InstallLocation.check()
guard SingleInstance.acquire() else {
    log("already running, so this copy is closing")
    exit(0)
}
let delegate = Headstart()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
