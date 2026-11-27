//
//  HotspotActiveNotchView.swift
//  DynamicNotch
//
//  Created by Евгений Петрукович on 4/14/26.
//

import SwiftUI

struct HotspotActiveNotchView: View {
    @Environment(\.notchScale) var scale
    @Environment(\.isNotchlessScreen) var isNotchlessScreen
    @Environment(\.locale) var locale
    
    let style: HotspotAppearanceStyle
    @ObservedObject var wifiViewModel: WifiViewModel
    var batteryLevel: Int? = nil
    
    init(style: HotspotAppearanceStyle, wifiViewModel: WifiViewModel? = nil, batteryLevel: Int? = nil) {
        self.style = style
        self._wifiViewModel = ObservedObject(wrappedValue: wifiViewModel ?? WifiViewModel())
        self.batteryLevel = batteryLevel
    }
    
    /// The phone's battery level when known (nil: unknown — never pretend it's 100%).
    private var displayBatteryLevel: Int? {
        (wifiViewModel.hotspotBatteryLevel ?? batteryLevel).map { max(0, min(100, $0)) }
    }

    /// Instant Hotspot only reports the battery in coarse steps, so show a level icon rather than an exact percentage.
    static func batterySymbol(for level: Int) -> String {
        switch level {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
    
    private func tint(for level: Int) -> Color {
        if level < 20 { return .red }
        if level < 50 { return .yellow }
        return .green
    }
    
    var body: some View {
        HStack {
            switch style {
            case .minimal:
                minimal
                
            case .detailed:
                detailed

            case .battery:
                batteryView
            }
        }
        .font(.system(size: isNotchlessScreen ? 13 : 14))
        .padding(.leading, isNotchlessScreen ? 5.scaled(by: scale) : 14.scaled(by: scale))
        .padding(.trailing, isNotchlessScreen ? 7.scaled(by: scale) : 14.scaled(by: scale))
    }
    
    private var minimal: some View {
        HStack {
            Image(systemName: "personalhotspot")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.green)
            
            Spacer()
        }
    }
    
    private var detailed: some View {
        HStack {
            Image(systemName: "personalhotspot")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.green)
            
            Spacer()
            
            Text(locale.dn("notch.focus.on", fallback: "On."))
                .foregroundStyle(.green)
        }
    }

    private var batteryView: some View {
        HStack {
            Image(systemName: "personalhotspot")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.green)
            
            Spacer()
            
            if let level = displayBatteryLevel {
                Image(systemName: Self.batterySymbol(for: level))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint(for: level).gradient)
                    .help("Phone battery: about \(level)%")
                    .accessibilityLabel("Phone battery about \(level) percent")
            }
        }
    }
}
