import AppKit
import SwiftUI

/// Floats over everything, full screen calls included, without taking the keyboard.
final class AlertPanel {
    private var window: GlassWindow?

    func show(title: String, detail: String, dismissTitle: String, onStart: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        close()
        let view = AlertView(title: title, detail: detail, dismissTitle: dismissTitle) { [weak self] in
            self?.close()
            onStart()
        } onDismiss: { [weak self] in
            self?.close()
            onDismiss()
        }
        let window = GlassWindow(view, placement: .topRight, takesKeyboard: false)
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.present()
        self.window = window
        NSSound(named: "Funk")?.play()
    }

    func close() {
        window?.dismiss()
        window = nil
    }
}

struct AlertView: View {
    let title: String, detail: String, dismissTitle: String
    let onStart: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                RecordDot(size: 11).frame(width: 28, height: 20)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(detail).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                AlertButton(title: "Start notes", isPrimary: true, action: onStart)
                AlertButton(title: dismissTitle, isPrimary: false, action: onDismiss)
            }
        }
        .frame(width: 312, alignment: .leading)
        .padding(16)
    }
}

private struct AlertButton: View {
    let title: String, isPrimary: Bool, action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isPrimary ? Color.white : Color.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(isPrimary ? Color(red: 0.86, green: 0.22, blue: 0.19).opacity(isHovered ? 0.88 : 1) : Color.primary.opacity(isHovered ? 0.16 : 0.09), in: RoundedRectangle(cornerRadius: 9))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
