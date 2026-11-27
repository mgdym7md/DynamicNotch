import XCTest
@testable import DynamicNotch

final class HotspotDeviceSelectionTests: XCTestCase {
    // What SFRemoteHotspotSession reported on a real Mac: a family member's phone listed first.
    private let family = HotspotDeviceCandidate(name: "Amona’s iPhone", batteryLevel: 75, group: 2, signalStrength: 4)
    private let own = HotspotDeviceCandidate(name: "Megzo iPhone", batteryLevel: 75, group: 1, signalStrength: 4)

    func testPrefersTheDeviceNamedLikeTheCurrentNetwork() {
        XCTAssertEqual(HotspotDeviceCandidate.select(from: [family, own], currentSSID: "Amona's iPhone"), family)
    }

    func testPrefersOwnDevicesWhenTheNetworkNameIsUnknown() {
        XCTAssertEqual(HotspotDeviceCandidate.select(from: [family, own], currentSSID: nil), own)
    }

    func testUsesTheOnlyDevice() {
        XCTAssertEqual(HotspotDeviceCandidate.select(from: [family], currentSSID: nil), family)
    }

    func testGivesUpWhenItCannotTell() {
        let other = HotspotDeviceCandidate(name: "Someone’s iPad", batteryLevel: 50, group: 2, signalStrength: 3)
        XCTAssertNil(HotspotDeviceCandidate.select(from: [family, other], currentSSID: nil))
    }

    func testIgnoresDevicesWithoutABatteryLevel() {
        let unknown = HotspotDeviceCandidate(name: "Megzo iPhone", batteryLevel: nil, group: 1, signalStrength: 4)
        XCTAssertEqual(HotspotDeviceCandidate.select(from: [unknown, family], currentSSID: nil), family)
    }

    func testBatterySymbols() {
        XCTAssertEqual(HotspotActiveNotchView.batterySymbol(for: 98), "battery.100percent")
        XCTAssertEqual(HotspotActiveNotchView.batterySymbol(for: 75), "battery.75percent")
        XCTAssertEqual(HotspotActiveNotchView.batterySymbol(for: 10), "battery.0percent")
    }
}
