//
//  YomoNotchContent.swift
//  DynamicNotch
//
//  Notch content for Yomo activities and the Yomo Shelf.
//

import SwiftUI

extension NotchContentRegistry {
    enum Yomo {
        static let copied = NotchContentDescriptor(id: "yomo.copied")
        static let multiClip = NotchContentDescriptor(id: "yomo.multiclip", priority: NotchContentPriority.default + 5)
        static let shelf = NotchContentDescriptor(id: "yomo.shelf", priority: NotchContentPriority.dragAndDrop)
    }
}

/// How a Yomo activity is drawn.
enum YomoActivityStyle {
    /// Small wings either side of the notch: "copied" pills and live counters.
    case wings
    /// A card below the notch with a title and subtitle.
    case card
    /// A card with action buttons (reminders).
    case actions

    init(_ activity: YomoBridge.Activity) {
        if !activity.buttons.isEmpty && activity.action != "live" {
            self = .actions
        } else if activity.id == NotchContentRegistry.Yomo.copied.id || activity.action == "live" {
            self = .wings
        } else {
            self = .card
        }
    }
}

struct YomoActivityNotchContent: NotchContentProtocol, DynamicIslandCustomizable {
    let activity: YomoBridge.Activity
    let bridge: YomoBridge
    let dismiss: @MainActor () -> Void

    private var style: YomoActivityStyle { YomoActivityStyle(activity) }

    var id: String { activity.id }
    var priority: Int {
        activity.id == NotchContentRegistry.Yomo.multiClip.id
            ? NotchContentRegistry.Yomo.multiClip.priority
            : NotchContentPriority.default
    }
    var strokeColor: Color { activity.tint.opacity(0.55) }
    var isExpandable: Bool { activity.action == "live" && !activity.buttons.isEmpty }
    var windowLink: (@MainActor () -> Void)? {
        let bridge = bridge
        let clipID = activity.clipID
        return { bridge.send("open", clipID: clipID) }
    }

    func compactSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        switch style {
        case .wings: .init(width: baseWidth + 96, height: baseHeight)
        case .card: .init(width: baseWidth + 170, height: baseHeight + 56)
        case .actions: .init(width: baseWidth + 230, height: baseHeight + 96)
        }
    }

    func compactCornerRadius(baseRadius: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
        switch style {
        case .wings: (top: baseRadius - 4, bottom: baseRadius)
        case .card: (top: 20, bottom: 36)
        case .actions: (top: 22, bottom: 38)
        }
    }

    func expandedSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        .init(width: baseWidth + 220, height: baseHeight + 86)
    }

    func expandedCornerRadius(baseRadius: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
        (top: 22, bottom: 38)
    }

    func dynamicIslandSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        let size = compactSize(baseWidth: baseWidth, baseHeight: baseHeight)
        return .init(width: size.width + 60, height: size.height)
    }

    @MainActor
    func compactView() -> AnyView {
        // Explicit returns: the protocol requirement is a @ViewBuilder.
        switch style {
        case .wings:
            return AnyView(YomoWingsView(activity: activity))
        case .card:
            return AnyView(YomoCardView(activity: activity, bridge: nil, dismiss: dismiss))
        case .actions:
            return AnyView(YomoCardView(activity: activity, bridge: bridge, dismiss: dismiss))
        }
    }

    @MainActor
    func expandedView() -> AnyView {
        AnyView(YomoCardView(activity: activity, bridge: bridge, dismiss: dismiss))
    }
}

struct YomoShelfNotchContent: NotchContentProtocol, DynamicIslandCustomizable {
    let items: [YomoBridge.ShelfItem]
    let bridge: YomoBridge
    let close: @MainActor () -> Void

    var id: String { NotchContentRegistry.Yomo.shelf.id }
    var priority: Int { NotchContentRegistry.Yomo.shelf.priority }
    var strokeColor: Color { Color(yomoHex: "#FF6B4A")?.opacity(0.6) ?? .white.opacity(0.2) }
    var isRestorable: Bool { false }
    var allowsPressScaleEffect: Bool { false }

    func compactSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        // Room for one full row of clips plus a peek at the next, so it's clear the list scrolls.
        .init(width: baseWidth + 430, height: baseHeight + 196)
    }

    func compactCornerRadius(baseRadius: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
        (top: 24, bottom: 40)
    }

    func dynamicIslandCornerRadius(baseHeight: CGFloat) -> CGFloat {
        baseHeight * 0.22
    }

    @MainActor
    func compactView() -> AnyView {
        AnyView(YomoShelfView(items: items, bridge: bridge, close: close))
    }
}
