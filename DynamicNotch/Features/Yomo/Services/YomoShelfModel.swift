//
//  YomoShelfModel.swift
//  DynamicNotch
//
//  State for the Yomo Shelf shown in the island: items, search, keyboard highlight.
//

internal import AppKit
import Combine
import SwiftUI

@MainActor
final class YomoShelfModel: ObservableObject {
    @Published var items: [YomoBridge.ShelfItem] = []
    @Published var query = ""
    @Published var highlighted = 0
    /// Set when the Shelf was opened from the keyboard: the search field takes focus right away.
    @Published var wantsSearchFocus = false

    let bridge: YomoBridge
    var close: () -> Void = {}
    private var searchWork: DispatchWorkItem?

    init(bridge: YomoBridge) {
        self.bridge = bridge
    }

    /// Asks Yomo to search the whole history (debounced); results arrive as a shelf "update".
    func queryChanged() {
        highlighted = 0
        searchWork?.cancel()
        let query = self.query
        let work = DispatchWorkItem { [weak self] in
            self?.bridge.send("search", extra: ["query": query])
        }
        searchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    func moveHighlight(_ delta: Int) {
        guard !items.isEmpty else { return }
        highlighted = max(0, min(items.count - 1, highlighted + delta))
    }

    /// Pastes a clip into the app the user is working in.
    func paste(_ item: YomoBridge.ShelfItem) {
        close()
        YomoFocus.returnToActiveApp()
        bridge.send("paste", clipID: item.id)
    }

    func pasteHighlighted() {
        guard items.indices.contains(highlighted) else { return }
        paste(items[highlighted])
    }

    func dismiss() {
        close()
        YomoFocus.returnToActiveApp()
    }
}

/// The notch panel becomes the key window when clicked (it's a non-activating panel that can become key),
/// which takes keyboard focus away from the text field the user was typing in. Before Yomo pastes, give it back.
@MainActor
enum YomoFocus {
    static func returnToActiveApp() {
        guard let panel = NSApp.keyWindow as? OverlayPanelWindow, panel.isVisible else { return }
        // Ordering the key window out hands key status back to the active app's window; bring the panel back
        // without making it key. Happens while the shelf is closing, so there's nothing to see.
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    /// Makes the notch panel key so the Shelf's search field can take typing.
    static func focusNotchPanel() {
        let panel = NSApp.windows.first { window in
            window is OverlayPanelWindow && window.isVisible && window.level == OverlayWindowLevel.interactiveNotch
        }
        panel?.makeKey()
    }
}
