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
    private lazy var shelfModel = YomoShelfModel(bridge: bridge)

    /// Turn off with `defaults write com.Jackson.DynamicNotch yomoIntegrationEnabled -bool NO`.
    static let enabledKey = "yomoIntegrationEnabled"

    init(notchViewModel: NotchViewModel) {
        self.notchViewModel = notchViewModel
        UserDefaults.standard.register(defaults: [Self.enabledKey: true])
        guard UserDefaults.standard.bool(forKey: Self.enabledKey) else { return }
        YomoFocus.startTracking()

        bridge.onActivity = { [weak self] activity in
            self?.handle(activity)
        }
        bridge.onShelf = { [weak self] action, items, focusSearch in
            self?.handleShelf(action: action, items: items, focusSearch: focusSearch)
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

    private func handleShelf(action: String, items: [YomoBridge.ShelfItem], focusSearch: Bool) {
        let id = NotchContentRegistry.Yomo.shelf.id
        switch action {
        case "hide":
            notchViewModel.send(.hideLiveActivity(id: id))
        case "update":
            // Search results: refresh in place without re-presenting the shelf.
            shelfModel.items = items
            shelfModel.highlighted = 0
        default:
            shelfModel.items = items
            shelfModel.query = ""
            shelfModel.highlighted = 0
            shelfModel.close = { [weak self] in self?.notchViewModel.send(.hideLiveActivity(id: id)) }
            notchViewModel.send(.showLiveActivity(YomoShelfNotchContent(model: shelfModel)))
            shelfModel.wantsSearchFocus = focusSearch
        }
    }
}
