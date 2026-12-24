import SwiftUI

/// First run: allow access, connect Google Calendar, choose calendars.
struct SetupView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if model.isGuiding { ConnectGuide(model: model) } else { steps }
    }

    private var steps: some View {
        VStack(spacing: 0) {
            ZStack {
                switch model.step {
                case .access: AccessStep(model: model).transition(.step)
                case .google: GoogleStep(model: model).transition(.step)
                case .calendars: ChooseStep(model: model).transition(.step)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            ActionBar {
                HStack(spacing: 6) {
                    ForEach(SettingsModel.Step.allCases, id: \.self) { step in
                        Capsule()
                            .fill(step == model.step ? Color.record : Color.primary.opacity(0.18))
                            .frame(width: step == model.step ? 18 : 6, height: 6)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Step \(model.step.rawValue + 1) of \(SettingsModel.Step.allCases.count)")
            } actions: {
                actions
            }
        }
        .frame(width: 620, height: 540)
        .overlay(alignment: .topTrailing) { CloseButton(action: model.close).padding(12) }
        .animation(.spring(response: 0.42, dampingFraction: 0.9), value: model.step)
        .animation(.spring(response: 0.42, dampingFraction: 0.9), value: model.isConnected)
    }

    @ViewBuilder private var actions: some View {
        switch model.step {
        case .access:
            if model.access == .denied {
                KeyButton(title: "Open Mac Settings", key: "↵", isPrimary: true) { SystemSettings.calendarPrivacy.open() }
                    .keyboardShortcut(.defaultAction)
            } else {
                KeyButton(title: "Allow Calendar Access", key: "↵", isPrimary: true, action: model.allowCalendars)
                    .keyboardShortcut(.defaultAction)
            }
        case .google:
            if model.isConnected {
                KeyButton(title: "Continue", key: "↵", isPrimary: true) { model.step = .calendars }
                    .keyboardShortcut(.defaultAction)
            } else {
                KeyButton(title: "I use another calendar", key: "⌘K") { model.step = .calendars }
                    .keyboardShortcut("k")
                KeyButton(title: "Connect Google", key: "↵", isPrimary: true, action: model.startGuide)
                    .keyboardShortcut(.defaultAction)
            }
        case .calendars:
            if !model.isConnected {
                KeyButton(title: "Connect Google", key: "⌘G") { model.step = .google }.keyboardShortcut("g")
            }
            KeyButton(title: "Start Headstart", key: "↵", isPrimary: true, action: model.finish)
                .keyboardShortcut(.defaultAction)
                .disabled(model.access != .allowed)
        }
    }
}

private struct AccessStep: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 104, height: 104)
                .background { Circle().fill(Color.record.opacity(0.35)).frame(width: 130, height: 130).blur(radius: 50) }
                .accessibilityHidden(true)
            StepTitle("Never miss notes again", "Headstart starts Granola just before every meeting,\nthen checks that it is really recording.")
                .padding(.top, 14)
            Spacer()
            if model.access == .denied {
                Callout("Calendar access is off. Turn on Headstart in the Calendars list, then come back.")
            } else {
                HStack(spacing: 10) {
                    Promise("clock", "Starts early", "So nothing pops up in the middle of a call")
                    Promise("bell", "Speaks up", "If Granola is not recording, you will know")
                    Promise("lock", "Stays private", "Your calendar never leaves your Mac")
                }
            }
            Spacer().frame(height: 24)
        }
        .padding(.horizontal, 28)
    }
}

private struct GoogleStep: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack {
                Circle().fill((model.isConnected ? Color.green : Color.accentColor).opacity(0.3)).frame(width: 110, height: 110).blur(radius: 40)
                Image(systemName: model.isConnected ? "checkmark.circle.fill" : "calendar")
                    .font(.system(size: 50, weight: .medium))
                    .foregroundStyle(model.isConnected ? AnyShapeStyle(Color.green) : AnyShapeStyle(.primary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(height: 76)
            .accessibilityHidden(true)
            if model.isConnected {
                StepTitle("\(model.accounts.joined(separator: " and ")) is connected", model.nextMeeting.map { "Next up: \($0)" } ?? "Headstart can see your calendar now.")
                    .padding(.top, 14)
            } else {
                StepTitle("Connect Google Calendar", "Your Mac handles the sign in, so Headstart never sees\nyour password. It takes about a minute.")
                    .padding(.top, 14)
                HStack(spacing: 10) {
                    Promise("macwindow", "1. Mac settings open", "A small guide stays beside them")
                    Promise("person.crop.circle.badge.plus", "2. You sign in", "Add Account, then Google")
                    Promise("switch.2", "3. Calendars on", "Headstart notices and carries on")
                }
                .padding(.top, 28)
            }
            Spacer()
        }
        .padding(.horizontal, 28)
    }
}

/// Setup shrinks to this while the user is in System Settings, so the steps stay in view without covering anything.
private struct ConnectGuide: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                Text(model.isConnected ? "All connected" : "Connect Google Calendar").font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 10)

            if model.isConnected {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(.green)
                    Text("Headstart can see \(model.accounts.joined(separator: " and ")).").font(.system(size: 13))
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            } else {
                VStack(alignment: .leading, spacing: 11) {
                    Instruction(1, "Click **Add Account**, then **Google**")
                    Instruction(2, "Sign in with the account your meetings are in")
                    Instruction(3, "Turn on **Calendars**")
                }
                .padding(.horizontal, 14)
                Text("Google already in the list? Click it and turn on Calendars.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }

            ActionBar {
                if !model.isConnected {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.mini)
                        Text("Waiting")
                    }
                }
            } actions: {
                if model.isConnected {
                    KeyButton(title: "Continue", key: "↵", isPrimary: true, action: model.endGuide).keyboardShortcut(.defaultAction)
                } else {
                    KeyButton(title: "Back", key: "esc", action: model.endGuide)
                    KeyButton(title: "Open Settings", key: "↵", isPrimary: true) { SystemSettings.accounts.open() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .frame(width: 330)
        .animation(.spring(response: 0.42, dampingFraction: 0.9), value: model.isConnected)
    }
}

private struct ChooseStep: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            StepTitle("Which calendars are yours?", model.nextMeeting.map { "Next up: \($0)" } ?? "No meetings found in the next two weeks.")
                .padding(.top, 28)
                .padding(.bottom, 10)
            ScrollView {
                VStack(spacing: 0) {
                    CalendarRows(model: model)
                    SectionTitle("Notes")
                    LeadTimeRow(model: model)
                    SwitchRow("power", "Open at login", isOn: $model.openAtLogin)
                    ConsentNote()
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

// MARK: Pieces

private struct StepTitle: View {
    let title: String
    let detail: String
    init(_ title: String, _ detail: String) { (self.title, self.detail) = (title, detail) }

    var body: some View {
        VStack(spacing: 7) {
            Text(title).font(.system(size: 22, weight: .semibold))
            Text(detail).font(.system(size: 14)).foregroundStyle(.secondary).lineSpacing(2)
        }
        .multilineTextAlignment(.center)
    }
}

private struct Promise: View {
    let icon: String, title: String, detail: String
    init(_ icon: String, _ title: String, _ detail: String) { (self.icon, self.title, self.detail) = (icon, title, detail) }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary).frame(height: 18)
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
        .padding(12)
        .background(Color.raised.opacity(0.75), in: RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Color.hairline.opacity(0.7)) }
    }
}

private struct Instruction: View {
    let number: Int
    let text: LocalizedStringKey
    init(_ number: Int, _ text: LocalizedStringKey) { (self.number, self.text) = (number, text) }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 20, height: 20)
                .background(Color.primary.opacity(0.12), in: Circle())
            Text(text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct Callout: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
        .padding(10)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
    }
}

struct CloseButton: View {
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Color.primary.opacity(isHovered ? 0.14 : 0.06), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("Close")
    }
}

private extension AnyTransition {
    static var step: AnyTransition {
        .asymmetric(insertion: .offset(x: 40).combined(with: .opacity), removal: .offset(x: -40).combined(with: .opacity))
    }
}
