import AudioToolbox
import CoreAudio
import Foundation

public final class AudioController: @unchecked Sendable {
    public init() {}

    public func defaultOutputDeviceID() -> AudioObjectID? {
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )

        guard status == noErr, deviceID != kAudioObjectUnknown else {
            return nil
        }
        return deviceID
    }

    public func getVolume() -> Float? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }

        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        if AudioObjectHasProperty(deviceID, &virtualAddress),
           AudioObjectGetPropertyData(deviceID, &virtualAddress, 0, nil, &size, &volume) == noErr {
            return max(0, min(1, volume))
        }

        // Fallback to channel 1
        var channelAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        if AudioObjectHasProperty(deviceID, &channelAddress),
           AudioObjectGetPropertyData(deviceID, &channelAddress, 0, nil, &size, &volume) == noErr {
            return max(0, min(1, volume))
        }

        return nil
    }

    @discardableResult
    public func setVolume(_ newValue: Float) -> Float? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }

        let clamped = max(0, min(1, newValue))
        var volume = clamped
        let size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        if AudioObjectHasProperty(deviceID, &virtualAddress) {
            var isSettable: DarwinBoolean = false
            AudioObjectIsPropertySettable(deviceID, &virtualAddress, &isSettable)
            if isSettable.boolValue {
                let status = AudioObjectSetPropertyData(deviceID, &virtualAddress, 0, nil, size, &volume)
                if status == noErr {
                    // Unmute automatically when raising volume above zero
                    if clamped > 0.001, isMuted() == true {
                        setMuted(false)
                    }
                    return clamped
                }
            }
        }

        // Fallback: set channels 1 and 2
        var succeeded = false
        for channel: UInt32 in [1, 2] {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: channel
            )
            if AudioObjectHasProperty(deviceID, &addr) {
                var isSettable: DarwinBoolean = false
                AudioObjectIsPropertySettable(deviceID, &addr, &isSettable)
                if isSettable.boolValue,
                   AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &volume) == noErr {
                    succeeded = true
                }
            }
        }
        return succeeded ? clamped : nil
    }

    public func isMuted() -> Bool? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }

        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        guard AudioObjectHasProperty(deviceID, &address),
              AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted) == noErr else {
            return nil
        }
        return muted != 0
    }

    @discardableResult
    public func setMuted(_ muted: Bool) -> Bool {
        guard let deviceID = defaultOutputDeviceID() else { return false }

        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        return AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value) == noErr
    }

    @discardableResult
    public func toggleMute() -> Bool {
        let next = !(isMuted() ?? false)
        setMuted(next)
        return next
    }
}
