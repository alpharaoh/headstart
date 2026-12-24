import AppKit

/// Opening at login remembers where the app is, so it must not run from a disk image that will be ejected.
enum InstallLocation {
    static func check() {
        guard isTemporary(Bundle.main.bundlePath) else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Move Headstart to Applications first"
        alert.informativeText = "Drag Headstart into your Applications folder, then open it from there."
        alert.addButton(withTitle: "OK")
        alert.runModal()
        exit(0)
    }

    /// macOS also runs downloaded apps that were never moved from a hidden, random folder.
    static func isTemporary(_ path: String) -> Bool {
        path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")
    }
}
