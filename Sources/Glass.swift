import AppKit
import SwiftUI

/// A borderless pane of blurred glass. Every window in the app is one of these.
final class GlassWindow: NSPanel {
    enum Placement {
        case center, topRight
        /// Hangs under a menu bar item.
        case below(NSRect)
    }

    static let radius: CGFloat = 16
    private static let margin: CGFloat = 16

    /// Return true to swallow the key.
    var onKey: ((NSEvent) -> Bool)?
    var onResignKey: (() -> Void)?
    var placement: Placement { didSet { shouldPlace = true } }

    private let takesKeyboard: Bool
    private var shouldPlace = true

    init(_ content: some View, placement: Placement, takesKeyboard: Bool = true) {
        self.placement = placement
        self.takesKeyboard = takesKeyboard
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        level = .floating
        collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]

        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.maskImage = Self.mask
        contentView = blur

        let sized = content.fixedSize().onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
            self?.fit(size, animated: true)
        }
        let host = GlassHost(rootView: AnyView(sized.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(GlassEdge()).ignoresSafeArea()))
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        blur.addSubview(host)
        fit(NSHostingController(rootView: content.fixedSize()).sizeThatFits(in: CGSize(width: 2000, height: 2000)), animated: false)
        host.frame = blur.bounds
    }

    override var canBecomeKey: Bool { takesKeyboard }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey?(event) == true { return }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }

    func present() {
        alphaValue = 0
        if takesKeyboard { makeKeyAndOrderFront(nil) } else { orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        onResignKey = nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            animator().alphaValue = 0
        } completionHandler: { self.orderOut(nil) }
    }

    /// Follows the size of the content. Stays where the user dragged it unless the placement changed.
    private func fit(_ size: CGSize, animated: Bool) {
        guard size.width > 0, size.height > 0, size != frame.size || shouldPlace else { return }
        let target = NSRect(origin: shouldPlace ? origin(for: size) : NSPoint(x: frame.midX - size.width / 2, y: frame.maxY - size.height), size: size)
        shouldPlace = false
        guard animated, isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return setFrame(target, display: true) }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.28
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            animator().setFrame(target, display: true)
        }
    }

    private func origin(for size: CGSize) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let area = (isVisible ? self.screen : screen)?.visibleFrame else { return .zero }
        switch placement {
        case .center:
            // A little above the middle, where the eye rests.
            return NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2 + area.height * 0.06)
        case .topRight:
            return NSPoint(x: area.maxX - size.width - Self.margin, y: area.maxY - size.height - Self.margin)
        case .below(let item):
            // macOS parks an icon off screen when the menu bar is full, so fall back to the corner.
            guard let edge = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: item.midX, y: item.midY)) })?.visibleFrame else {
                return NSPoint(x: area.maxX - size.width - 8, y: area.maxY - size.height - 6)
            }
            let x = min(max(item.midX - size.width / 2, edge.minX + 8), edge.maxX - size.width - 8)
            return NSPoint(x: x, y: item.minY - size.height - 6)
        }
    }

    /// The blur is cut to a rounded shape by a stretchable image, so the shadow follows it too.
    private static let mask: NSImage = {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }()
}

/// Lets a click land on a button even when another app is in front.
private final class GlassHost: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A tint for contrast and a thin bright rim, like the edge of a sheet of glass.
private struct GlassEdge: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: GlassWindow.radius, style: .circular)
        ZStack {
            shape.fill(scheme == .dark ? Color.black.opacity(0.28) : Color.white.opacity(0.55))
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.26 : 0.8), .white.opacity(scheme == .dark ? 0.08 : 0.3)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            )
        }
    }
}

// MARK: Shared pieces

extension Color {
    static let record = Color(red: 1, green: 0.36, blue: 0.32)
    static let raised = Color.primary.opacity(0.07)
    static let hairline = Color.primary.opacity(0.09)
}

struct KeyCap: View {
    let key: String
    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(minWidth: 20, minHeight: 20)
            .padding(.horizontal, key.count > 1 ? 4 : 0)
            .background(Color.raised, in: RoundedRectangle(cornerRadius: 5))
            .accessibilityHidden(true)
    }
}

/// A quiet text button with its key beside it, as found in the action bar.
struct KeyButton: View {
    let title: String
    let key: String
    var isPrimary = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: isPrimary ? .semibold : .medium))
                    .foregroundStyle(isPrimary ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                KeyCap(key)
            }
            .padding(.leading, 10)
            .padding(.trailing, 5)
            .frame(height: 30)
            .background(Color.primary.opacity(isHovered ? 0.1 : isPrimary ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

/// The strip along the bottom of a window: where you are on the left, what you can do on the right.
struct ActionBar<Leading: View, Actions: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 4) {
            leading.font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            actions
        }
        .padding(.leading, 16)
        .padding(.trailing, 7)
        .frame(height: 44)
        .background(Color.primary.opacity(0.035))
        .overlay(alignment: .top) { Color.hairline.frame(height: 1) }
    }
}

struct SectionTitle: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One line in a list: icon, title, quiet detail, and a control on the right.
struct Row<Trailing: View>: View {
    let icon: String
    var tint: Color = .secondary
    let title: String
    var detail: String?
    var isSelected = false
    @ViewBuilder var trailing: Trailing
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(tint).frame(width: 20)
            Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.tail)
            if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).layoutPriority(-1) }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 10)
        .frame(height: 38)
        .background(Color.primary.opacity(isSelected ? 0.11 : isHovered ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }
}

/// The breathing dot that means recording.
struct RecordDot: View {
    var isLive = true
    var size: CGFloat = 9
    @State private var isWide = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(isLive ? Color.record : Color.secondary.opacity(0.6))
            .frame(width: size, height: size)
            .background {
                if isLive {
                    Circle().fill(Color.record.opacity(isWide ? 0 : 0.5)).scaleEffect(isWide ? 2.6 : 1)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { isWide = true }
            }
            .accessibilityHidden(true)
    }
}
