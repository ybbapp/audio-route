import CoreAudio
import Foundation

/// Thin, allocation-light wrappers around the CoreAudio C API.
///
/// Every function here is intentionally non-throwing and returns a neutral
/// value on failure: device state changes constantly, so a vanished device
/// between two calls is normal, not an error.
public enum CoreAudio {
    public static let system = AudioObjectID(kAudioObjectSystemObject)

    public static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    public static func uint32(
        _ object: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        fallback: UInt32 = 0
    ) -> UInt32 {
        var addr = address(selector)
        var value: UInt32 = fallback
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &value)
        return status == noErr ? value : fallback
    }

    /// Reads a `CFString` property without binding a raw pointer to an
    /// optional `CFString`, which Swift 6 rejects as an unsafe cast.
    public static func string(
        _ object: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        fallback: String = "?"
    ) -> String {
        var addr = address(selector)
        let storage = UnsafeMutablePointer<CFString>.allocate(capacity: 1)
        storage.initialize(to: "" as CFString)
        defer {
            storage.deinitialize(count: 1)
            storage.deallocate()
        }

        var size = UInt32(MemoryLayout<CFString>.size)
        let status = AudioObjectGetPropertyData(object, &addr, 0, nil, &size, storage)
        return status == noErr ? (storage.pointee as String) : fallback
    }

    public static func deviceIDs() -> [AudioDeviceID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr,
              size > 0
        else {
            return []
        }

        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        let buffer = UnsafeMutablePointer<AudioDeviceID>.allocate(capacity: count)
        defer { buffer.deallocate() }
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, buffer) == noErr else {
            return []
        }
        return Array(UnsafeBufferPointer(start: buffer, count: count))
    }

    /// Returns the number of channels in an output scope, or 0 when the
    /// device has no output streams at all.
    public static func outputChannels(_ id: AudioObjectID) -> Int {
        var addr = address(kAudioDevicePropertyStreamConfiguration, scope: kAudioDevicePropertyScopeOutput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr,
              size > 0
        else {
            return 0
        }

        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, raw) == noErr else {
            return 0
        }

        let list = raw.assumingMemoryBound(to: AudioBufferList.self)
        let count = Int(list.pointee.mNumberBuffers)
        return withUnsafeMutablePointer(to: &list.pointee.mBuffers) { first in
            UnsafeMutableBufferPointer(start: first, count: count)
                .reduce(0) { $0 + Int($1.mNumberChannels) }
        }
    }

    public static func transportType(_ id: AudioObjectID) -> UInt32 {
        uint32(id, kAudioDevicePropertyTransportType)
    }

    public static func name(_ id: AudioObjectID) -> String {
        string(id, kAudioObjectPropertyName)
    }

    public static func uid(_ id: AudioObjectID) -> String {
        string(id, kAudioDevicePropertyDeviceUID)
    }

    public static func defaultOutput() -> AudioDeviceID {
        AudioDeviceID(uint32(system, kAudioHardwarePropertyDefaultOutputDevice))
    }

    public static func setDefaultOutput(_ id: AudioDeviceID) throws {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var value = id
        let status = AudioObjectSetPropertyData(
            system,
            &addr,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &value
        )
        if status != noErr {
            throw AudioRouteError.coreAudio(status)
        }
    }
}
