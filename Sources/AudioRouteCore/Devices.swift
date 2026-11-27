import CoreAudio
import Foundation

public enum AudioRouteError: Error, CustomStringConvertible {
    case coreAudio(OSStatus)
    case message(String)

    public var description: String {
        switch self {
        case .coreAudio(let status):
            return "CoreAudio error \(status)"
        case .message(let text):
            return text
        }
    }
}

public struct OutputDevice: Equatable {
    public let id: AudioDeviceID
    public let name: String
    public let uid: String
    public let transport: UInt32

    public var isHDMI: Bool {
        transport == kAudioDeviceTransportTypeHDMI
    }

    public var isBuiltIn: Bool {
        transport == kAudioDeviceTransportTypeBuiltIn
    }

    public var isVirtual: Bool {
        transport == kAudioDeviceTransportTypeVirtual
    }

    public var transportName: String {
        switch transport {
        case kAudioDeviceTransportTypeHDMI: return "HDMI"
        case kAudioDeviceTransportTypeBuiltIn: return "Built-in"
        case kAudioDeviceTransportTypeUSB: return "USB"
        case kAudioDeviceTransportTypeVirtual: return "Virtual"
        case kAudioDeviceTransportTypeAggregate: return "Aggregate"
        case kAudioDeviceTransportTypeAirPlay: return "AirPlay"
        case kAudioDeviceTransportTypeBluetooth: return "Bluetooth"
        case kAudioDeviceTransportTypeDisplayPort: return "DisplayPort"
        case kAudioDeviceTransportTypeThunderbolt: return "Thunderbolt"
        default: return "Other(0x\(String(transport, radix: 16)))"
        }
    }
}

/// Read-only view of the current audio graph.
public enum AudioDevices {
    public static func outputs() -> [OutputDevice] {
        CoreAudio.deviceIDs().compactMap { id in
            guard CoreAudio.outputChannels(id) > 0 else { return nil }
            return OutputDevice(
                id: id,
                name: CoreAudio.name(id),
                uid: CoreAudio.uid(id),
                transport: CoreAudio.transportType(id)
            )
        }
    }

    public static func hdmiOutput() -> OutputDevice? {
        outputs().first(where: \.isHDMI)
    }

    public static func defaultOutput() -> OutputDevice? {
        let id = CoreAudio.defaultOutput()
        return outputs().first { $0.id == id }
    }

    /// Matches by exact name or UID first, then by case-insensitive substring.
    /// UID matching keeps working when a virtual driver renames itself.
    public static func find(_ query: String, among devices: [OutputDevice]? = nil) -> OutputDevice? {
        let pool = devices ?? outputs()
        let needle = query.lowercased()
        return pool.first { $0.name.lowercased() == needle || $0.uid.lowercased() == needle }
            ?? pool.first {
                $0.name.lowercased().contains(needle) || $0.uid.lowercased().contains(needle)
            }
    }

    /// Prefers the real built-in speaker over virtual drivers such as eqMac.
    public static func builtInFallback(among devices: [OutputDevice]? = nil) -> OutputDevice? {
        let pool = devices ?? outputs()
        return pool.first { $0.isBuiltIn && $0.uid == "BuiltInSpeakerDevice" }
            ?? pool.first(where: \.isBuiltIn)
            ?? pool.first { !$0.isHDMI && !$0.isVirtual }
    }

    public static func isHDMI(_ id: AudioDeviceID) -> Bool {
        CoreAudio.transportType(id) == kAudioDeviceTransportTypeHDMI
    }
}
