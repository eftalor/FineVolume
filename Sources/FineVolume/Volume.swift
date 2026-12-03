import AudioToolbox
import CoreAudio

/// Reads and sets the default output device's volume (0...1), the same value the Sound settings slider shows.
/// FineVolume doesn't need this for stepping (macOS does the stepping); it's used for the menu and the self-test.
enum Volume {
    private static func defaultOutputDevice() -> AudioObjectID? {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let err = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return err == noErr && id != kAudioObjectUnknown ? id : nil
    }

    private static var mainVolumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)

    /// nil when the output has no software volume (some HDMI and USB devices).
    static func get() -> Float? {
        guard let dev = defaultOutputDevice(), AudioObjectHasProperty(dev, &mainVolumeAddress) else { return nil }
        var v = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(dev, &mainVolumeAddress, 0, nil, &size, &v) == noErr ? v : nil
    }

    @discardableResult
    static func set(_ value: Float) -> Bool {
        guard let dev = defaultOutputDevice() else { return false }
        var v = Float32(min(max(value, 0), 1))
        return AudioObjectSetPropertyData(dev, &mainVolumeAddress, 0, nil,
                                          UInt32(MemoryLayout<Float32>.size), &v) == noErr
    }
}
