import CoreAudio
import Foundation

/// The "Play feedback when volume is changed" setting (System Settings → Sound): the click on each volume key press.
/// Stored as `com.apple.sound.beep.feedback` (0/1) in the global domain; BezelServices, which handles the volume
/// keys, re-reads it on `com.apple.sound.settingsChangedNotification`.
enum Feedback {
    private static let key = "com.apple.sound.beep.feedback" as CFString
    private static let changed = Notification.Name("com.apple.sound.settingsChangedNotification")

    static var isOn: Bool {
        let v = CFPreferencesCopyValue(key, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser,
                                       kCFPreferencesAnyHost)
        return (v as? NSNumber)?.intValue == 1
    }

    static func set(_ on: Bool) {
        CFPreferencesSetValue(key, NSNumber(value: on ? 1 : 0), kCFPreferencesAnyApplication,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        DistributedNotificationCenter.default().postNotificationName(changed, object: nil, userInfo: nil,
                                                                     deliverImmediately: true)
        Log.write("feedback: \(on ? "on" : "off")")
    }

    /// True while any process is playing through the default output device (used by the self-test to hear the click).
    static func outputIsRunning() -> Bool {
        var dev = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr
        else { return false }
        var running = UInt32(0)
        size = UInt32(MemoryLayout<UInt32>.size)
        addr.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        return AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &running) == noErr && running != 0
    }
}
