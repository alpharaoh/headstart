import CoreAudio
import Foundation

/// Reports which apps are recording from the microphone. macOS exposes this without any permission.
final class Microphone {
    private static let granola = "com.granola.app"
    /// The only Apple processes that mean a call. The rest are Siri, dictation and similar.
    private static let appleCallApps = ["com.apple.FaceTime", "com.apple.avconferenced", "com.apple.WebKit.GPU"]
    /// Some call apps drop the microphone for a moment when switching device.
    private static let gapTolerance: TimeInterval = 20

    private var callSince: Date?
    private var lastSeen = Date.distantPast

    func read(now: Date, ignoring ignored: [String]) -> (granolaRecording: Bool, callSince: Date?) {
        let apps = Self.recordingApps()
        let onCall = apps.contains { app in
            !app.hasPrefix(Self.granola)
                && !ignored.contains { app.hasPrefix($0) }
                && (!app.hasPrefix("com.apple.") || Self.appleCallApps.contains(app))
        }
        if onCall {
            // After a gap (including the Mac being asleep) this is a new call.
            if callSince == nil || now - lastSeen > Self.gapTolerance { callSince = now }
            lastSeen = now
        } else if now - lastSeen > Self.gapTolerance {
            callSince = nil
        }
        return (apps.contains { $0.hasPrefix(Self.granola) }, callSince)
    }

    static func recordingApps() -> [String] {
        processes().filter { flag($0, kAudioProcessPropertyIsRunningInput) }.compactMap(bundleID)
    }

    private static func processes() -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = property(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func flag(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        var address = property(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    private static func bundleID(_ id: AudioObjectID) -> String? {
        var address = property(kAudioProcessPropertyBundleID)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func property(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}
