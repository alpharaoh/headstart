import AppKit
import SwiftUI

/// Everything setup and settings show. Changes are saved as they are made, and the app picks them up within seconds.
final class SettingsModel: ObservableObject {
    @Published var config: Config { didSet { if config != oldValue { config.save() } } }
    @Published var skipText: String { didSet { config.skipTitlesContaining = Self.words(skipText) } }
    @Published var openAtLogin: Bool { didSet { if !isSetup { LoginItem.set(openAtLogin) } } }
    @Published var access = Access.unasked
    @Published var calendars: [CalendarChoice] = []
    @Published var granolaInstalled = true
    @Published var accounts: [String] = []
    @Published var nextMeeting: String?
    @Published var step = Step.access
    /// The user is in System Settings and the window is a small guide in the corner.
    @Published var isGuiding = false

    enum Access { case unasked, allowed, denied }
    enum Step: Int, CaseIterable { case access, google, calendars }

    let isSetup: Bool
    var allowCalendars: () -> Void = {}
    var finish: () -> Void = {}
    var close: () -> Void = {}
    var onGuide: (Bool) -> Void = { _ in }

    init(config: Config, isSetup: Bool, openAtLogin: Bool) {
        self.config = config
        self.isSetup = isSetup
        self.skipText = config.skipTitlesContaining.joined(separator: ", ")
        self.openAtLogin = openAtLogin
    }

    var isConnected: Bool { !accounts.isEmpty }

    func startGuide() {
        onGuide(true)
        isGuiding = true
        SystemSettings.accounts.open()
    }

    func endGuide() {
        onGuide(false)
        isGuiding = false
        if isConnected { step = .calendars }
    }

    /// Calendars named after an email address, when one account has several. All but one belong to other people.
    var maybeSomeoneElses: [CalendarChoice] {
        Dictionary(grouping: calendars.filter { $0.name.contains("@") }, by: \.account).values.filter { $0.count > 1 }.flatMap { $0 }
    }

    var mayUseSomeoneElses: Bool { maybeSomeoneElses.filter { isUsed($0).wrappedValue }.count > 1 }

    func isUsed(_ calendar: CalendarChoice) -> Binding<Bool> {
        Binding { !self.config.ignoreCalendars.contains(calendar.id) } set: { used in
            self.config.ignoreCalendars.removeAll { $0 == calendar.id }
            if !used { self.config.ignoreCalendars.append(calendar.id) }
        }
    }

    static func words(_ text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 28, height: 28).accessibilityHidden(true)
                Text("Settings").font(.system(size: 15, weight: .semibold))
                Spacer()
                CloseButton(action: model.close)
            }
            .padding(.horizontal, 16)
            .frame(height: 54)
            .overlay(alignment: .bottom) { Color.hairline.frame(height: 1) }

            ScrollView {
                VStack(spacing: 0) {
                    CalendarRows(model: model)
                    SectionTitle("Notes")
                    LeadTimeRow(model: model)
                    Row(icon: "text.badge.minus", title: "Skip titles containing") {
                        TextField("Lunch, Focus time", text: $model.skipText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .padding(.horizontal, 9)
                            .frame(width: 210, height: 26)
                            .background(Color.raised, in: RoundedRectangle(cornerRadius: 7))
                    }
                    SwitchRow("phone", "Ask about calls not on the calendar", isOn: $model.config.askOnUnscheduledCalls)
                    SectionTitle("App")
                    SwitchRow("power", "Open at login", isOn: $model.openAtLogin)
                    ConsentNote()
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 600)

            ActionBar {
                Text("Changes save by themselves")
            } actions: {
                KeyButton(title: "Done", key: "esc", isPrimary: true, action: model.close)
            }
        }
        .frame(width: 560)
    }
}

struct CalendarRows: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if !model.granolaInstalled {
            Row(icon: "exclamationmark.triangle.fill", tint: .orange, title: "Granola is not installed on this Mac") {
                PillButton("Get Granola") { NSWorkspace.shared.open(URL(string: "https://www.granola.ai")!) }
            }
            .padding(.top, 8)
        }
        SectionTitle("Calendars")
        switch model.access {
        case .unasked:
            Row(icon: "calendar", title: "Headstart needs to see your meetings") { PillButton("Allow access", action: model.allowCalendars) }
        case .denied:
            Row(icon: "calendar", tint: .orange, title: "Calendar access is off") { PillButton("Open Mac settings") { SystemSettings.calendarPrivacy.open() } }
        case .allowed:
            ForEach(model.calendars) { calendar in
                SwitchRow("calendar", calendar.name, detail: calendar.account, isOn: model.isUsed(calendar))
            }
            Row(icon: "plus", title: "Missing your work calendar?") { PillButton("Add an account") { SystemSettings.accounts.open() } }
            if model.mayUseSomeoneElses {
                Callout("Some of these may belong to someone else. Turn off any that are not yours, or their meetings will start notes too.")
                    .padding(.top, 6)
            }
        }
    }
}

struct LeadTimeRow: View {
    @ObservedObject var model: SettingsModel
    private static let choices: [Double] = [0, 1, 2, 5, 10]

    var body: some View {
        Row(icon: "clock", title: "Start before the meeting") {
            HStack(spacing: 2) {
                ForEach(options, id: \.self) { value in
                    let isOn = model.config.minutesBefore == value
                    Button { model.config.minutesBefore = value } label: {
                        Text(value == 0 ? "0" : "\(value.formatted()) min")
                            .font(.system(size: 12, weight: isOn ? .semibold : .regular))
                            .foregroundStyle(isOn ? .primary : .secondary)
                            .padding(.horizontal, 9)
                            .frame(height: 22)
                            .background(Color.primary.opacity(isOn ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityLabel("\(value.formatted()) minutes before")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(2)
            .background(Color.raised, in: RoundedRectangle(cornerRadius: 8))
            .animation(.easeOut(duration: 0.15), value: model.config.minutesBefore)
        }
    }

    /// Keeps a value typed into the settings file visible.
    private var options: [Double] { Set(Self.choices + [model.config.minutesBefore]).sorted() }
}

struct SwitchRow: View {
    let icon: String, title: String, detail: String?
    @Binding var isOn: Bool
    init(_ icon: String, _ title: String, detail: String? = nil, isOn: Binding<Bool>) {
        (self.icon, self.title, self.detail) = (icon, title, detail)
        _isOn = isOn
    }

    var body: some View {
        Row(icon: icon, title: title, detail: detail) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(.green)
        }
        .onTapGesture { isOn.toggle() }
    }
}

struct PillButton: View {
    let title: String
    let action: () -> Void
    @State private var isHovered = false
    init(_ title: String, action: @escaping () -> Void) { (self.title, self.action) = (title, action) }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Color.primary.opacity(isHovered ? 0.16 : 0.09), in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

struct ConsentNote: View {
    var body: some View {
        Text("Headstart starts recording by itself. Tell the people you meet with, and get their agreement where the law asks for it.")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.top, 10)
    }
}

enum SystemSettings: String {
    case calendarPrivacy = "com.apple.preference.security?Privacy_Calendars"
    case accounts = "com.apple.Internet-Accounts-Settings.extension"

    func open() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(rawValue)")!) }
}

/// Shows setup the first time and plain settings after that.
final class SettingsWindow {
    private var window: GlassWindow?
    private var timer: Timer?

    func show(calendars: Calendars, onFinish: @escaping () -> Void) {
        if window?.isVisible != true { build(calendars, onFinish) }
        NSApp.activate(ignoringOtherApps: true)
        window?.isVisible == true ? window?.makeKeyAndOrderFront(nil) : window?.present()
    }

    private func build(_ calendars: Calendars, _ onFinish: @escaping () -> Void) {
        let isSetup = !UserDefaults.standard.bool(forKey: "welcomed")
        let model = SettingsModel(config: Config.load(fallback: Config()), isSetup: isSetup, openAtLogin: isSetup || LoginItem.isOn)
        let refresh = { [weak self, weak model] in
            guard let model else { return }
            let access: SettingsModel.Access = calendars.allowed ? .allowed : calendars.undecided ? .unasked : .denied
            let accounts = calendars.connectedAccounts
            if model.access != access {
                model.access = access
                if access == .allowed, model.step == .access { model.step = accounts.isEmpty ? .google : .calendars }
            }
            if model.accounts != accounts {
                model.accounts = accounts
                // Bring the guide forward so Return carries on from here.
                if model.isGuiding, model.isConnected { self?.window?.makeKeyAndOrderFront(nil) }
            }
            if model.calendars != calendars.choices { model.calendars = calendars.choices }
            let next = calendars.nextMeeting(skipping: model.config.skipTitlesContaining, ignoring: model.config.ignoreCalendars)
            if model.nextMeeting != next { model.nextMeeting = next }
            if model.granolaInstalled != Granola.isInstalled { model.granolaInstalled = Granola.isInstalled }
        }
        model.allowCalendars = { calendars.requestAccess { _ in refresh() } }
        model.close = { [weak self] in self?.close() }
        model.onGuide = { [weak self] guiding in self?.window?.placement = guiding ? .topRight : .center }
        model.finish = { [weak self] in
            LoginItem.set(model.openAtLogin)
            model.config.save()
            self?.close()
            onFinish()
        }
        refresh()

        // Accounts and permissions change in System Settings, so keep up with them while the window is open.
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            if self?.window?.isVisible == true { refresh() } else { timer.invalidate() }
        }

        let window = isSetup ? GlassWindow(SetupView(model: model), placement: .center) : GlassWindow(SettingsView(model: model), placement: .center)
        window.title = isSetup ? "Welcome to Headstart" : "Headstart Settings"
        // Setup sends people to System Settings, and the guide has to stay in view there.
        window.level = isSetup ? .floating : .normal
        window.onKey = { event in
            guard event.keyCode == Key.escape else { return false }
            if model.isGuiding { model.endGuide() } else if !isSetup { model.close() }
            return true
        }
        self.window = window
    }

    private func close() {
        window?.dismiss()
        window = nil
    }
}

enum Key {
    static let escape: UInt16 = 53, enter: UInt16 = 36, up: UInt16 = 126, down: UInt16 = 125
}
