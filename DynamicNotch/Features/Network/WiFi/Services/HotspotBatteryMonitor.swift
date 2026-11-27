//
//  HotspotBatteryMonitor.swift
//  DynamicNotch
//

import Foundation
import CoreWLAN
import Combine

final class HotspotBatteryMonitor: NSObject, ObservableObject {
    static let shared = HotspotBatteryMonitor()
    
    private var session: NSObject?
    private var isBrowsing = false
    @Published private(set) var currentBatteryLevel: Int?
    var onBatteryLevelChange: ((Int) -> Void)?

    override init() {
        super.init()
        print("[HotspotBatteryMonitor] Initializing HotspotBatteryMonitor...")
        setupSession()
    }

    deinit {
        stopBrowsing()
    }

    private func setupSession() {
        guard let bundle = Bundle(path: "/System/Library/PrivateFrameworks/Sharing.framework") else {
            print("[HotspotBatteryMonitor] ERROR: Could not locate Sharing.framework")
            return
        }
        bundle.load()
        guard let sessionClass = NSClassFromString("SFRemoteHotspotSession") as? NSObject.Type else {
            print("[HotspotBatteryMonitor] ERROR: Could not load SFRemoteHotspotSession class")
            return
        }
        let sess = sessionClass.init()
        sess.setValue(self, forKey: "delegate")
        self.session = sess
        print("[HotspotBatteryMonitor] SFRemoteHotspotSession created successfully.")
    }

    func startBrowsing() {
        guard let session = session else {
            print("[HotspotBatteryMonitor] Cannot startBrowsing: session is nil")
            return
        }
        guard !isBrowsing else { return }
        isBrowsing = true
        print("[HotspotBatteryMonitor] Calling startBrowsing on SFRemoteHotspotSession")
        session.perform(Selector(("startBrowsing")))
    }

    func stopBrowsing() {
        guard let session = session else { return }
        guard isBrowsing else { return }
        isBrowsing = false
        print("[HotspotBatteryMonitor] Calling stopBrowsing on SFRemoteHotspotSession")
        session.perform(Selector(("stopBrowsing")))
    }

    func resetBatteryLevel() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.currentBatteryLevel = nil
        }
    }

    @objc func session(_ session: AnyObject, updatedFoundDevices devices: [NSObject]) {
        guard isBrowsing else { return }
        print("[HotspotBatteryMonitor] updatedFoundDevices received with \(devices.count) device(s)")
        let candidates = devices.map { device in
            HotspotDeviceCandidate(
                name: device.value(forKey: "deviceName") as? String ?? "",
                batteryLevel: (device.value(forKey: "batteryLife") as? NSNumber)?.intValue,
                group: (device.value(forKey: "group") as? NSNumber)?.intValue,
                signalStrength: (device.value(forKey: "signalStrength") as? NSNumber)?.intValue ?? 0
            )
        }
        // Every nearby Instant Hotspot phone is listed (family members' too): use the one this Mac is connected to,
        // not simply the first one.
        let ssid = CWWiFiClient.shared().interface()?.ssid()
        let chosen = HotspotDeviceCandidate.select(from: candidates, currentSSID: ssid)
        print("[HotspotBatteryMonitor] chose \(chosen?.name ?? "none") (ssid known: \(ssid != nil))")
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isBrowsing else { return }
            guard let level = chosen?.batteryLevel else {
                // Can't tell which phone it is: show no level rather than another phone's.
                self.currentBatteryLevel = nil
                return
            }
            self.currentBatteryLevel = level
            self.onBatteryLevelChange?(level)
        }
    }
}

/// A phone offering Instant Hotspot, as reported by SFRemoteHotspotSession.
///
/// `batteryLevel` is coarse (it moves in steps, e.g. a phone at 98% reports 75), so show it as an approximate level.
/// `group` is 1 for devices signed in to this Mac's Apple Account and 2 for Family Sharing members' devices.
struct HotspotDeviceCandidate: Equatable {
    let name: String
    let batteryLevel: Int?
    let group: Int?
    let signalStrength: Int

    static let ownDevicesGroup = 1

    /// The phone this Mac is connected to: the one named like the current Wi-Fi network when that's known
    /// (Personal Hotspot networks are named after the phone), else the user's own phone, else the only one.
    /// Returns nil when it can't tell.
    static func select(from devices: [HotspotDeviceCandidate], currentSSID: String?) -> HotspotDeviceCandidate? {
        let usable = devices.filter { ($0.batteryLevel ?? 0) > 0 }
        if let ssid = currentSSID.map(normalized), !ssid.isEmpty,
           let match = usable.first(where: { normalized($0.name) == ssid }) {
            return match
        }
        let own = usable.filter { $0.group == ownDevicesGroup }
        if own.count == 1 { return own[0] }
        if own.count > 1 { return own.max { $0.signalStrength < $1.signalStrength } }
        return usable.count == 1 ? usable[0] : nil
    }

    /// Phone names use typographic apostrophes ("Amona’s iPhone") while SSIDs may not.
    private static func normalized(_ name: String) -> String {
        name.replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
}
