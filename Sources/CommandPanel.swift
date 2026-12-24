import AppKit
import SwiftUI

/// What the menu bar panel shows: today's meetings, then things to do. One list, one selection.
final class CommandModel: ObservableObject {
    struct Item: Identifiable, Equatable {
        let id: String
        let start: Date
        let end: Date
        let title: String
        let isSkipped: Bool
    }

    enum Status { case needsAccess, recording, ready }

    @Published var status = Status.ready
    @Published var meetings: [Item] = []
    @Published var nextMeeting: String?
    @Published var minutesBefore = 2.0
    @Published var selection = 0

    var toggle: (String) -> Void = { _ in }
    var commands: [Command] = []

    struct Command: Identifiable {
        let id: String
        let icon: String
        let key: String?
        /// The letter pressed with Command.
        let shortcut: String?
        let run: () -> Void
    }

    var count: Int { meetings.count + commands.count }

    func move(_ step: Int) { if count > 0 { selection = (selection + step + count) % count } }

    func runSelected() { run(selection) }

    func run(_ index: Int) {
        if meetings.indices.contains(index) { toggle(meetings[index].id) } else if commands.indices.contains(index - meetings.count) { commands[index - meetings.count].run() }
    }
}

struct CommandView: View {
    @ObservedObject var model: CommandModel

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 0) {
                if model.meetings.isEmpty { empty } else { meetings }
                SectionTitle("Actions")
                ForEach(Array(model.commands.enumerated()), id: \.element.id) { index, command in
                    let position = model.meetings.count + index
                    Row(icon: command.icon, title: command.id, isSelected: model.selection == position) {
                        if let key = command.key { KeyCap(key) }
                    }
                    .onTapGesture { model.run(position) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)

            ActionBar {
                HStack(spacing: 5) { KeyCap("↑"); KeyCap("↓"); Text("to move") }
            } actions: {
                KeyButton(title: primaryTitle, key: "↵", isPrimary: true, action: model.runSelected)
            }
        }
        .frame(width: 380)
    }

    private var header: some View {
        HStack(spacing: 12) {
            if model.status == .needsAccess {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else {
                RecordDot(isLive: model.status == .recording, size: 10)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle).font(.system(size: 14, weight: .semibold))
                Text(statusDetail).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(height: 58)
        .overlay(alignment: .bottom) { Color.hairline.frame(height: 1) }
    }

    @ViewBuilder private var meetings: some View {
        SectionTitle("Next 24 hours")
        ForEach(Array(model.meetings.enumerated()), id: \.element.id) { index, meeting in
            Row(icon: meeting.isSkipped ? "circle.slash" : "checkmark.circle.fill",
                tint: meeting.isSkipped ? .secondary : .green,
                title: meeting.title, isSelected: model.selection == index) {
                Text(meeting.isSkipped ? "Skipped" : meeting.start.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .opacity(meeting.isSkipped ? 0.6 : 1)
            .onTapGesture {
                model.selection = index
                model.run(index)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
        }
    }

    private var empty: some View {
        VStack(spacing: 5) {
            Text("Nothing in the next 24 hours").font(.system(size: 13, weight: .medium))
            if let next = model.nextMeeting { Text("Next up: \(next)").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
        .padding(.bottom, 10)
    }

    private var statusTitle: String {
        switch model.status {
        case .needsAccess: "Calendar access is off"
        case .recording: "Granola is recording"
        case .ready: "Ready"
        }
    }

    private var statusDetail: String {
        let now = Date()
        switch model.status {
        case .needsAccess: return "Open Settings below to turn it on"
        case .recording: return model.meetings.first { !$0.isSkipped && $0.start - model.minutesBefore * 60 <= now && now < $0.end }?.title ?? "Notes are being taken"
        case .ready:
            guard let next = model.meetings.first(where: { !$0.isSkipped && $0.start > now }) else { return "Watching your calendar" }
            let start = (next.start - model.minutesBefore * 60).formatted(date: .omitted, time: .shortened)
            return "Notes start at \(start)"
        }
    }

    private var primaryTitle: String {
        guard model.meetings.indices.contains(model.selection) else { return "Open" }
        return model.meetings[model.selection].isSkipped ? "Take Notes" : "Skip Meeting"
    }
}

/// Shows the panel under the menu bar icon and gives it the keyboard.
final class CommandPanel {
    let model = CommandModel()
    private var window: GlassWindow?
    private var closedAt = Date.distantPast

    var isOpen: Bool { window != nil }

    func toggle(under button: NSStatusBarButton) {
        // Clicking the icon first takes focus away, which already closed the panel.
        if isOpen || Date() - closedAt < 0.3 { return close() }
        open(under: button)
    }

    func open(under button: NSStatusBarButton) {
        guard !isOpen, let item = button.window?.frame else { return }
        model.selection = 0
        let window = GlassWindow(CommandView(model: model), placement: .below(item))
        window.level = .popUpMenu
        window.isMovableByWindowBackground = false
        window.onResignKey = { [weak self] in self?.close() }
        window.onKey = { [weak self] event in self?.handle(event) ?? false }
        window.present()
        self.window = window
        button.highlight(true)
        self.button = button
    }

    private weak var button: NSStatusBarButton?

    func close() {
        guard let window else { return }
        self.window = nil
        closedAt = Date()
        button?.highlight(false)
        window.dismiss()
    }

    private func handle(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            guard let command = model.commands.first(where: { $0.shortcut != nil && $0.shortcut == event.charactersIgnoringModifiers }) else { return false }
            command.run()
            return true
        }
        switch event.keyCode {
        case Key.escape: close()
        case Key.up: model.move(-1)
        case Key.down: model.move(1)
        case Key.enter: model.runSelected()
        default: return false
        }
        return true
    }
}
