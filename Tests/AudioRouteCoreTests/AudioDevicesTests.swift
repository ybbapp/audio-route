import XCTest
@testable import AudioRouteCore

final class AudioDevicesTests: XCTestCase {
    func testTransportNames() {
        let hdmi = OutputDevice(id: 1, name: "TV", uid: "tv", transport: 0x68646d69)
        XCTAssertTrue(hdmi.isHDMI)
        XCTAssertEqual(hdmi.transportName, "HDMI")

        let builtIn = OutputDevice(id: 2, name: "Speaker", uid: "spk", transport: 0x626c746e)
        XCTAssertTrue(builtIn.isBuiltIn)
        XCTAssertEqual(builtIn.transportName, "Built-in")
    }

    func testFindMatchesUIDBeforeSubstring() {
        let devices = [
            OutputDevice(id: 1, name: "Speakers (Virtual)", uid: "EQMOutputCapture", transport: 0x75736220),
            OutputDevice(id: 2, name: "Speakers", uid: "BuiltInSpeakerDevice", transport: 0x626c746e),
        ]

        XCTAssertEqual(AudioDevices.find("EQMOutputCapture", among: devices)?.id, 1)
        XCTAssertEqual(AudioDevices.find("BuiltInSpeakerDevice", among: devices)?.id, 2)
        // An exact name match wins over a substring match.
        XCTAssertEqual(AudioDevices.find("Speakers", among: devices)?.id, 2)
        // Substring matching is the fallback.
        XCTAssertEqual(AudioDevices.find("Virtual", among: devices)?.id, 1)
    }

    func testBuiltInFallbackSkipsVirtualDrivers() {
        let devices = [
            OutputDevice(id: 1, name: "Speakers (Virtual)", uid: "EQMOutputCapture", transport: 0x75736220),
            OutputDevice(id: 2, name: "TV", uid: "tv", transport: 0x68646d69),
            OutputDevice(id: 3, name: "Speakers", uid: "BuiltInSpeakerDevice", transport: 0x626c746e),
        ]

        XCTAssertEqual(AudioDevices.builtInFallback(among: devices)?.id, 3)
    }
}
