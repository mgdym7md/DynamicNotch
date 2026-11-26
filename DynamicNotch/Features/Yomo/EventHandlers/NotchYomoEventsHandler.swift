//
//  NotchYomoEventsHandler.swift
//  DynamicNotch
//
//  Shows Yomo activities and the Yomo Shelf in the notch.
//

import SwiftUI

@MainActor
final class NotchYomoEventsHandler {
    private let notchViewModel: NotchViewModel
    let bridge = YomoBridge()

    /// Turn off with `defaults write com.Jackson.DynamicNotch yomoIntegrationEnabled -bool NO`.
    static let enabledKey = "yomoIntegrationEnabled"

    init(notchViewModel: NotchViewModel) {
        self.notchViewModel = notchViewModel
        UserDefaults.standard.register(defaults: [Self.enabledKey: true])
        guard UserDefaults.standard.bool(forKey: Self.enabledKey) else { return }

        bridge.onActivity = { [weak self] activity in
            self?.handle(activity)
        }
        bridge.onShelf = { [weak self] action, items in
            self?.handleShelf(action: action, items: items)
        }
        bridge.start()
    }

    private func handle(_ activity: YomoBridge.Activity) {
        switch activity.action {
        case "hide":
            notchViewModel.send(.hideLiveActivity(id: activity.id))
        case "live":
            let id = activity.id
            let content = YomoActivityNotchContent(activity: activity, bridge: bridge) { [weak self] in
                self?.notchViewModel.send(.hideLiveActivity(id: id))
            }
            notchViewModel.send(.showLiveActivity(content))
        default:
            let content = YomoActivityNotchContent(activity: activity, bridge: bridge) { [weak self] in
                self?.notchViewModel.hideTemporaryNotification()
            }
            notchViewModel.send(.showTemporaryNotification(content, duration: max(1, activity.duration)))
        }
    }

    private func handleShelf(action: String, items: [YomoBridge.ShelfItem]) {
        let id = NotchContentRegistry.Yomo.shelf.id
        guard action != "hide" else {
            notchViewModel.send(.hideLiveActivity(id: id))
            return
        }
        let content = YomoShelfNotchContent(items: items, bridge: bridge) { [weak self] in
            self?.notchViewModel.send(.hideLiveActivity(id: id))
        }
        notchViewModel.send(.showLiveActivity(content))
    }
}
